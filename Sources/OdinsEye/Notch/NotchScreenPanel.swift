import AppKit
import Combine
import SwiftUI

/// The panel as it stands on the notched display: the window, the view, hover
/// tracking, and the open/close mechanics. The tab and the services live in
/// the shared `NotchViewModel`; what the pointer decides lives in `PanelState`.
@MainActor
final class NotchScreenPanel {
    let geometry: NotchGeometry
    let state: PanelState

    private let vm: NotchViewModel
    private let pointer = PointerWatcher()
    private var panel: NotchPanel?
    private var rootView: NotchRootView?
    private var cancellables = Set<AnyCancellable>()
    private var closeActiveRectWork: DispatchWorkItem?
    /// Monotonic stamp for the deferred half of closing: any newer open or
    /// close outdates the one still in flight.
    private var openGeneration = 0
    /// Свайп вниз двумя пальцами над островом раскрывает панель.
    private var scrollMonitor: Any?
    private var swipeAccumulated: CGFloat = 0

    init(geometry: NotchGeometry, vm: NotchViewModel) {
        self.geometry = geometry
        self.vm = vm
        self.state = PanelState(geometry: geometry, vm: vm)
        build()
    }

    func teardown() {
        if let scrollMonitor { NSEvent.removeMonitor(scrollMonitor) }
        scrollMonitor = nil
        pointer.stop()
        closeActiveRectWork?.cancel()
        cancellables.removeAll()
        panel?.acceptsKeyboard = false
        panel?.orderOut(nil)
        panel?.contentView = nil
        panel = nil
        rootView = nil
    }

    /// Открыть так, как это сделало бы событие (E2E и предпросмотр).
    func open(by event: NotchEvent) {
        setOpen(true, by: event)
        pointer.setInside(true)
    }

    /// Для E2E: настоящий клик по окну чёлки.
    var window: NSWindow? { panel }

    func close() {
        setOpen(false, by: .leave)
        pointer.setInside(false)
    }

    func expandIsland() { expand() }

    /// E2E и предпросмотр: настоящий курсор где-то в стороне и закрыл бы чёлку.
    func stopPointerForPreview() {
        pointer.stop()
        previewHold = true
    }

    /// Предпросмотр и E2E: чёлку держит сценарий, а не настоящий курсор. Без
    /// этого потеря фокуса (человек кликнул в другое окно, пока идёт E2E)
    /// сворачивала её по настоящему положению мыши посреди проверки.
    private var previewHold = false

    func toggle() {
        setOpen(!state.isOpen)
        pointer.setInside(state.isOpen)
    }

    /// Same display, same notch, moved: keep the panel and everything on it.
    func setFrame(_ frame: CGRect) {
        panel?.setFrame(frame, display: false)
    }

    /// The panel belongs to the desktop it was opened on. ⌘-Tab to another one
    /// leaves the pointer wherever it happened to be — which is not a decision
    /// to keep the panel expanded over a screen the user has just arrived at.
    /// Collapsing also puts hover tracking back in step: nothing moved the
    /// mouse, so nothing else would have.
    func activeSpaceChanged() {
        // В E2E чёлку держит сценарий: человек мог переключить стол.
        guard state.isOpen, !previewHold else { return }
        // What was typed is kept — only the panel closes.
        setOpen(false)
        pointer.setInside(false)
    }

    /// A dark display has no hover to watch, so the one timer that never
    /// otherwise stops — the pointer sampler — stops with it. The panel closes
    /// too, so waking always starts from the same, folded state.
    func screensSlept() {
        setOpen(false)
        pointer.setInside(false)
        pointer.stop()
    }

    func screensWoke() {
        pointer.start()
        timerChanged()
    }

    private var showedTimerDone = false

    private func timerChanged() {
        guard vm.timer.isDone else {
            // Нажали OK на острове: он закрывается, панель остаётся как была.
            if showedTimerDone, state.isOpen, !state.expanded, !vm.isPinned { setOpen(false) }
            showedTimerDone = false
            return
        }
        guard !vm.agents.hasPending else { return }
        showedTimerDone = true
        if state.isOpen {
            if state.expanded {
                vm.tab = .timer
            } else {
                // Остров с плеером уступает место и меняет размер.
                state.objectWillChange.send()
                refreshOpenRects()
            }
            return
        }
        pointer.setInside(true)
        setOpen(true, by: .timerDone)
    }

    // MARK: - Construction

    private func build() {
        let panel = NotchPanel(contentRect: geometry.windowFrame)
        let root = NotchRootView(frame: CGRect(origin: .zero, size: geometry.windowSize))
        root.autoresizingMask = [.width, .height]

        let hosting = NSHostingView(rootView: NotchContentView(vm: vm, panel: state, ears: vm.ears, timer: vm.timer))
        hosting.frame = root.bounds
        hosting.autoresizingMask = [.width, .height]
        if #available(macOS 14.0, *) {
            hosting.sizingOptions = []
        }
        root.addSubview(hosting)

        root.onDragEntered = { [weak self] in
            // A shelf that is switched off is not a drop target: the panel
            // does not open for a file it has nowhere to show.
            guard let self, vm.isVisible(.shelf) else { return }
            state.select(.shelf)
            state.isDropTargeted = true
            setOpen(true, by: .drop)
        }
        root.onDragExited = { [weak self] in
            guard let self else { return }
            state.isDropTargeted = false
            // The pointer usually is not over the panel after a drag leaves.
            scheduleCollapseIfPointerAway()
        }
        root.onDrop = { [weak self] urls in
            guard let self else { return false }
            state.isDropTargeted = false
            let accepted = vm.accept(urls: urls)
            pointer.setInside(true)
            setOpen(true, by: .drop)
            scheduleCollapseIfPointerAway()
            return accepted
        }

        // Clicking away drops the keyboard but leaves the tab where it was, so
        // a click back into the panel has to be able to ask for it again.
        panel.onPress = { [weak self] in
            guard let self, vm.clickTakesKeyboard else { return }
            state.wantsKeyboard = true
        }
        // Esc unpins before it reaches any field: the first press lets the
        // panel go, the next ones clear fields as they always did.
        panel.onEscape = { [weak self] in
            guard let self, vm.isPinned else { return false }
            vm.isPinned = false
            return true
        }

        panel.contentView = root
        panel.ignoresMouseEvents = true
        panel.setFrame(geometry.windowFrame, display: false)
        panel.orderFrontRegardless()

        self.panel = panel
        self.rootView = root

        applyActiveRect(open: false)

        pointer.openRect = geometry.hoverRect
        pointer.warmZone = geometry.warmZone
        pointer.closeRect = geometry.hoverRect(for: state.openBodySize)
        // Nothing under the hole means opening the moment the pointer arrives
        // costs nothing.
        pointer.openDelay = ConfigStore.shared.openDelay
        ConfigStore.shared.objectWillChange
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                MainActor.assumeIsolated { self?.pointer.openDelay = ConfigStore.shared.openDelay }
            }
            .store(in: &cancellables)
        // «Уши» острова наводят на панель после паузы, и Peeky здоровается.
        pointer.onEarHover = { [weak self] entered in
            guard entered else { return }
            self?.vm.avatar.greet()
        }
        // Ушки у выреза: зарядка и таймер (52 pt), музыка (36 pt) или Peeky (48 pt). Постоявший на
        // них курсор раскрывает чёлку.
        Publishers.CombineLatest(vm.avatar.$isPresent, vm.ears.$content)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _, _ in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    if let width = self.vm.ears.content?.width {
                        self.pointer.earRect = self.geometry.earRect(earWidth: width)
                    } else if self.vm.avatar.isPresent {
                        self.pointer.earRect = self.geometry.earRect(earWidth: AvatarPanel.Layout.earWidth)
                    } else {
                        self.pointer.earRect = .zero
                    }
                }
            }
            .store(in: &cancellables)
        pointer.isDragging = { [weak root] in root?.isReceivingDrag ?? false }
        pointer.isPanelOpen = { [weak state] in state?.isOpen ?? false }
        pointer.onChange = { [weak self] inside in
            guard let self else { return }
            // The one place the pointer does not decide — see `holdsOpen`.
            // Guarded here rather than inside `setOpen` so that the reasons
            // that are not the pointer, like the screen going to sleep, still
            // close a pinned panel.
            if !inside, holdsOpen { return }
            // Поверх фильма или игры во весь экран панель наведением не
            // раскрывается (по переключателю). Меню, перетаскивание файла и
            // запрос разрешения от агента по-прежнему открывают её.
            if inside, !state.isOpen, ConfigStore.shared.hideInFullscreen,
               FullscreenProbe.isFullscreenAppOn(geometry.screen) {
                pointer.setInside(false)
                return
            }
            setOpen(inside, by: inside ? .hover : .leave)
        }
        // Everything outside the visible panel must reach the app underneath:
        // a `nil` from hitTest only discards the event, it does not forward it.
        pointer.onInteractiveChange = { [weak self] interactive in
            self?.panel?.ignoresMouseEvents = !interactive
        }
        pointer.start()

        state.onExpand = { [weak self] in self?.expand() }
        scrollMonitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
            MainActor.assumeIsolated { self?.handleScroll(event) }
            return event
        }

        vm.$tab
            .removeDuplicates()
            .sink { [weak self] tab in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    // Leaving the tab that types gives the keyboard back —
                    // unless the panel is pinned, where the keyboard is what
                    // lets Esc reach it.
                    if !tab.needsKeyboard, !self.vm.isPinned { self.state.wantsKeyboard = false }
                    guard self.state.isOpen else { return }
                    // A pass later: `openBodySize` reads `tab`, and this fires
                    // while the property is still being set.
                    DispatchQueue.main.async { self.refreshOpenRects() }
                }
            }
            .store(in: &cancellables)

        // Запрос разрешения раскрывает панель сам и держит её, пока он не
        // решён. Клавиатуру не берёт: человек может печатать в терминале, и
        // чужая вставка в эту секунду не должна уйти в панель.
        vm.agents.$pending
            .map { !$0.isEmpty }
            .removeDuplicates()
            .dropFirst()
            .sink { [weak self] has in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    if has {
                        if self.vm.isVisible(.agents) { self.vm.tab = .agents }
                        self.pointer.setInside(true)
                        self.setOpen(true, by: .agentRequest)
                        PeekySounds.shared.play(.ask)
                    } else {
                        self.scheduleCollapseIfPointerAway()
                    }
                }
            }
            .store(in: &cancellables)

        // Таймер вышел: открытая панель переходит на его вкладку, закрытая
        // чёлка раскрывается островом с OK. Запрос агента важнее: после него
        // «Время вышло» показывается снова.
        // Первое значение тоже нужно: пересобранная панель (крышка, другой
        // экран) должна снова показать «Время вышло».
        Publishers.CombineLatest(vm.timer.$phase, vm.agents.$pending.map { !$0.isEmpty }.removeDuplicates())
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _, _ in MainActor.assumeIsolated { self?.timerChanged() } }
            .store(in: &cancellables)

        // Кнопку отпустили мимо панели: решение снова за курсором.
        vm.$isMovingButton
            .removeDuplicates()
            .dropFirst()
            .filter { !$0 }
            .sink { [weak self] _ in MainActor.assumeIsolated { self?.scheduleCollapseIfPointerAway() } }
            .store(in: &cancellables)

        // Pinning takes the keyboard, so Esc can let the panel go; unpinning
        // gives it back where no field needs it and hands the decision back to
        // the pointer. The value comes from the publisher: it fires before the
        // property changes.
        vm.$isPinned
            .removeDuplicates()
            .dropFirst()
            .sink { [weak self] pinned in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    if pinned {
                        self.state.wantsKeyboard = true
                    } else {
                        if !self.vm.tab.needsKeyboard { self.state.wantsKeyboard = false }
                        self.scheduleCollapseIfPointerAway()
                    }
                }
            }
            .store(in: &cancellables)

        // Driven by the deliberate request, not by which tab is showing: a
        // hover can land on the typing tab now, and that alone must not take
        // the keyboard away from the window underneath.
        state.$wantsKeyboard
            .removeDuplicates()
            .sink { [weak self] wants in
                MainActor.assumeIsolated { self?.setKeyboard(wants) }
            }
            .store(in: &cancellables)

        // Clicking into another app drops the keyboard: there is no
        // click-outside to catch, but losing key status says the same. The tab
        // stays as it was — only the claim on the keyboard is dropped. This is
        // also what hands the keyboard between screens: the panel that takes it
        // makes itself key, and the one that had it hears about it here.
        NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification, object: panel)
            .sink { [weak self] _ in
                MainActor.assumeIsolated { self?.state.wantsKeyboard = false }
            }
            .store(in: &cancellables)

        // A fresh panel starts closed. If the pointer is already sitting on
        // it — a display just woke, or was plugged in under the cursor —
        // reopen at once instead of waiting for a trip back to the notch.
        if geometry.hoverRect(for: state.openBodySize).contains(NSEvent.mouseLocation) {
            pointer.setInside(true)
            setOpen(true, by: .hover)
        }
    }

    // MARK: - Open / close

    /// Whether the pin is holding the panel open.
    /// Закреплена вручную или ждёт ответа на запрос разрешения: пока он висит,
    /// Claude Code стоит, и панель не должна уйти из-под курсора.
    private var holdsOpen: Bool { vm.isPinned || vm.agents.hasPending || vm.timer.isDone || vm.isMovingButton }

    /// Hands the keyboard to the panel, or gives it back.
    private func setKeyboard(_ wants: Bool) {
        if wants {
            setOpen(true, by: .keyboard)
            pointer.setInside(true)
        }
        panel?.acceptsKeyboard = wants
        // What was typed stays: clicking away to look something up should not
        // be the same as throwing the text out. Esc and the ✕ do that.
        if !wants {
            // An open panel hands the keyboard back in `collapse`, a pass after
            // the fold has started — see `NotchPanel.releaseKey`. Closed, there
            // is no animation to protect, so it goes at once.
            if !state.isOpen {
                DispatchQueue.main.async { [weak self] in self?.panel?.releaseKey() }
            }
            scheduleCollapseIfPointerAway()
        }
    }

    /// The pointer decides, almost always. A field with something in it does
    /// not hold the panel open: it is opened by hovering, and anything that
    /// survives the pointer leaving has to be dismissed some other way, which
    /// is a second rule to learn for a panel that has exactly one. What was
    /// typed is kept, so coming back finds it where it was left.
    ///
    /// The pin is the single exception, and it is enforced where the pointer
    /// is read, not here. Everything else that closes the panel still closes
    /// it — the menu bar, the screen sleeping, the space changing — and takes
    /// the pin with it: a pin surviving any of those would be a panel stuck
    /// open on a screen nobody is looking at.
    private func setOpen(_ open: Bool, by event: NotchEvent = .menuToggle) {
        // Уже открыт остров, а просят панель (файл, запрос агента, клавиатура).
        if open, state.isOpen {
            if !state.expanded,
               IslandPolicy.next(from: .island, event: event, hasTrack: vm.media.track != nil, pinned: vm.isPinned) == .panel {
                expand()
            }
            return
        }
        guard state.isOpen != open else { return }
        // E2E и предпросмотр: кто закрыл чёлку посреди сценария (редкая
        // нестабильность проверки острова, 12.12, не воспроизвелась).
        if previewHold, !open { NSLog("OdinsEye e2e: notch closed by \(event): \(Thread.callStackSymbols.dropFirst().prefix(3).joined(separator: " | "))") }
        if open {
            let level = IslandPolicy.next(
                from: .closed, event: event, hasTrack: vm.media.track != nil, pinned: vm.isPinned)
            // Пока не нажали OK, наведение показывает «Время вышло».
            state.expanded = level != .island && !(vm.timer.isDone && event == .hover)
            if vm.timer.isDone, event == .menuToggle { vm.tab = .timer }
        }
        if !open, vm.isPinned { vm.isPinned = false }
        openGeneration += 1
        closeActiveRectWork?.cancel()

        if open {
            // Grow the interactive area first so the pointer never falls
            // through a region the animation has not covered yet.
            applyActiveRect(open: true)
            pointer.closeRect = geometry.hoverRect(for: state.openBodySize)
            Haptics.tick()
            withAnimation(Theme.openAnimation) { state.isOpen = true }
        } else {
            // The keyboard goes first and the fold goes second — one run-loop
            // pass apart, never together. Dropped in the same pass, resigning
            // the field's first responder and structurally removing that field
            // land in one transaction, and SwiftUI applies the state but loses
            // the repaint: the panel stands on screen fully expanded with
            // `isOpen` already false, wedged until the next hover repaints it.
            // That was the translate tab "hanging open" — type, move the
            // pointer away, and the picture stayed while the state closed.
            state.wantsKeyboard = false
            let generation = openGeneration
            DispatchQueue.main.async { [weak self] in
                guard let self, openGeneration == generation else { return }
                collapse()
            }
        }
    }

    /// Остров перетекает в панель: одна пружина формы, содержимое сменяется
    /// размытием (`glassContent`). Площадь под мышью растёт сразу, до движения.
    private func expand() {
        guard state.isOpen, !state.expanded else { return }
        // Пока не нажали OK, раскрытая панель показывает таймер.
        if vm.timer.isDone { vm.tab = .timer }
        Haptics.tick()
        withAnimation(Theme.openAnimation) { state.expanded = true }
        refreshOpenRects()
    }

    /// Пальцы вниз над островом: копим дельту одного жеста и раскрываем по порогу.
    private func handleScroll(_ event: NSEvent) {
        guard event.window === panel, state.isOpen, !state.expanded, event.hasPreciseScrollingDeltas else {
            swipeAccumulated = 0
            return
        }
        if event.phase == .began { swipeAccumulated = 0 }
        swipeAccumulated += event.scrollingDeltaY
        if IslandPolicy.isSwipeDown(accumulated: swipeAccumulated, naturalScrolling: event.isDirectionInvertedFromDevice) {
            swipeAccumulated = 0
            expand()
        }
        if event.phase == .ended || event.phase == .cancelled { swipeAccumulated = 0 }
    }

    /// The visual half of closing, one pass after the keyboard was let go.
    private func collapse() {
        guard state.isOpen else { return }
        withAnimation(Theme.closeAnimation) { state.isOpen = false }

        // The keyboard goes back only now, a pass after the fold has started:
        // `acceptsKeyboard` no longer does it on its own, precisely because the
        // window's round trip landed mid-fold and took the repaint with it.
        //
        // The repaint is then asked for outright. Even if some future order of
        // events loses it again, the picture must not be left disagreeing with
        // the state: that disagreement is what made the panel unclosable and its
        // buttons dead, since clicks land by state and the drawing said other.
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            panel?.releaseKey()
            state.objectWillChange.send()
            rootView?.needsDisplay = true
            panel?.displayIfNeeded()
        }

        // Shrink only once the panel has finished collapsing. Doing it
        // while it is still visibly there would leave a window in which
        // clicks land on whatever is behind the panel.
        let work = DispatchWorkItem { [weak self] in self?.applyActiveRect(open: false) }
        closeActiveRectWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45, execute: work)
    }

    private func scheduleCollapseIfPointerAway() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in
            guard let self, !previewHold else { return }
            // Resync either way. A pointer that is still on the panel has to be
            // recorded as inside, or hover tracking stays convinced it left and
            // the panel hangs open until the notch is touched again.
            let away = !geometry.hoverRect(for: state.openBodySize).contains(NSEvent.mouseLocation)
            pointer.setInside(!away)
            if away, !holdsOpen { setOpen(false) }
        }
    }

    /// Re-cuts both rects for the body currently on screen.
    private func refreshOpenRects() {
        guard state.isOpen else { return }
        applyActiveRect(open: true)
        pointer.closeRect = geometry.hoverRect(for: state.openBodySize)
    }

    private func applyActiveRect(open: Bool) {
        guard let rootView else { return }
        // Collapsed, the panel claims only the notch itself.
        let size = open ? state.openBodySize : geometry.collapsedSize
        var rect = geometry.contentRect(for: size)
        if open {
            // Slack so the concave shoulders stay grabbable. Never while
            // collapsed: that would swallow clicks on menu bar items next to
            // the notch.
            rect = rect.insetBy(dx: -Theme.openTopRadius, dy: 0)
        }
        rootView.activeRect = rect
        pointer.interactiveRect = geometry
            .contentScreenRect(for: size)
            .insetBy(dx: open ? -Theme.openTopRadius : 0, dy: 0)
    }
}

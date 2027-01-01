import SwiftUI

struct NotchContentView: View {
    @ObservedObject var vm: NotchViewModel
    /// This screen's share of the panel. Everything the pointer decides is
    /// here; everything shown is in `vm`, the same on every display.
    @ObservedObject var panel: PanelState
    /// Ушки при музыке: свёрнутая чёлка зависит от них.
    @ObservedObject var ears: MusicEars
    /// Отсчёт в ушках и «Время вышло» в острове.
    @ObservedObject var timer: CountdownTimer
    /// Вид «Стекло»: тексту нужна мягкая тень.
    @ObservedObject private var config = ConfigStore.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var isOpen: Bool { panel.isActive }
    /// Открыт остров-плеер, а не панель с вкладками.
    private var isIsland: Bool { panel.level == .island }
    private var size: CGSize { panel.bodySize }
    private var topRadius: CGFloat { isOpen ? Theme.openTopRadius : Theme.collapsedTopRadius }

    /// Whether the shape is painted at all.
    ///
    /// Folded over the notch there is nothing to paint: the notch is a hole,
    /// and a hole is already black. The filled shape on top of it would be
    /// invisible — but only while what is behind it stays black. The window is
    /// `.stationary` and joins every space, so in Mission Control and
    /// mid-swipe between spaces the desktop shrinks away and a painted "notch"
    /// is left hanging in the air as a second, squarer notch.
    ///
    /// Asked of the body rather than of `isOpen`: folded, `bodySize` is the
    /// notch itself, so any future state that grows the folded strip paints
    /// itself without anyone remembering to come back here.
    private var paintsShape: Bool {
        size != panel.geometry.notchSize
    }

    var body: some View {
        // The shape is wider than the body by `topRadius` on each side: that
        // slack is where the concave shoulders live, so it must not be clipped.
        ZStack(alignment: .top) {
            PanelBackground(
                topRadius: topRadius,
                bottomRadius: isOpen ? Theme.openBottomRadius : Theme.collapsedBottomRadius,
                paints: paintsShape,
                glass: isOpen,
                tintsWithSong: vm.tab == .media || isIsland,
                media: vm.media
            )
            .frame(width: size.width + 2 * topRadius, height: size.height)

            VStack(spacing: 0) {
                header
                if isIsland, timer.isDone {
                    TimerDoneView(timer: timer)
                        .transition(.glassContent(reduceMotion: reduceMotion))
                } else if isIsland {
                    IslandView(media: vm.media) { panel.expand() }
                        .transition(.glassContent(reduceMotion: reduceMotion))
                } else if isOpen {
                    content
                        .transition(.glassContent(reduceMotion: reduceMotion))
                }
            }
            .frame(width: size.width, height: size.height, alignment: .top)
            .glassLegible(isOpen && config.glass && GlassSupport.available)
            .clipped()
        }
        .frame(width: size.width + 2 * topRadius, height: size.height, alignment: .top)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .animation(isOpen ? Theme.openAnimation : Theme.closeAnimation, value: isOpen)
        // Остров перетекает в панель той же пружиной открытия.
        .animation(Theme.openAnimation, value: panel.expanded)
        .animation(Theme.ears, value: ears.content)
        .animation(Theme.openAnimation, value: timer.isDone)
        .animation(Theme.paneAnimation, value: vm.tab)
    }

    // MARK: - Header
    //
    // This strip sits directly on top of the menu bar. Menu bar utilities such
    // as Ice watch for clicks there with a global event monitor — a passive
    // observer that sees the click no matter which window consumes it — so
    // clicking here toggles them as a side effect. Nothing interactive goes in
    // this row; the tab switcher lives in the rail below.

    private var header: some View {
        // Названия вкладки здесь нет: оно повторяло выбранный значок в колонке.
        HStack(spacing: 0) {
            if !isOpen, let shown = ears.content {
                leftEar(shown)
                    .frame(width: shown.width)
                    .transition(.glassContent(reduceMotion: reduceMotion))
            }
            Spacer(minLength: 0)
            Color.clear.frame(width: panel.geometry.notchSize.width, height: 1)
            Spacer(minLength: 0)
            if !isOpen, let shown = ears.content {
                rightEar(shown)
                    .frame(width: shown.width)
                    .transition(.glassContent(reduceMotion: reduceMotion))
            }
            if isOpen, !isIsland {
                trailing
                    .padding(.trailing, 16)
                    .transition(.glassContent(reduceMotion: reduceMotion))
            }
        }
        .frame(height: panel.geometry.notchSize.height)
    }

    @ViewBuilder
    private func leftEar(_ shown: EarContent) -> some View {
        switch shown {
        case .charge(let event): ChargeIcon(event: event)
        case .timer(let cover): if cover { EarCover(media: vm.media) } else { TimerEarRing(timer: timer) }
        case .music: EarCover(media: vm.media)
        }
    }

    @ViewBuilder
    private func rightEar(_ shown: EarContent) -> some View {
        switch shown {
        case .charge(let event): ChargePercent(event: event)
        case .timer: TimerEarLabel(timer: timer)
        case .music: EarWave(media: vm.media)
        }
    }

    @ViewBuilder
    private var trailing: some View {
        switch vm.tab {
        case .media:
            HStack(spacing: 6) {
                if vm.media.track != nil {
                    EqualizerBars(isAnimating: vm.media.isPlaying)
                }
                Text(vm.media.sourceName ?? "")
                    .font(.panelCaptionMedium)
                    .foregroundStyle(Theme.tertiary)
            }
        case .agents:
            counter(vm.agents.sessions.count)
        case .shelf:
            counter(vm.shelf.items.count)
        case .clipboard:
            counter(vm.clipboard.items.count)
        case .snippets:
            counter(vm.snippets.items.count)
        case .currency:
            CurrencyRateDate(currencies: vm.currencies)
        case .timer:
            EmptyView()
        }
    }

    @ViewBuilder
    private func counter(_ value: Int) -> some View {
        if value > 0 {
            Text("\(value)")
                .font(.panelCaptionMedium.monospacedDigit())
                .foregroundStyle(Theme.tertiary)
                .contentTransition(.numericText())
        }
    }

    // MARK: - Body

    private var content: some View {
        HStack(spacing: 14) {
            Rail(vm: vm, panel: panel, tabs: vm.rail)
            panes
            PanelControls(vm: vm, panel: panel)
        }
        .padding(.horizontal, 14)
        // The body's height is measured from this same number, so the two
        // cannot drift apart into a rail that does not fit.
        .padding(.bottom, NotchGeometry.bodyBottomPadding)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var panes: some View {
        // Content is replaced in place — no travel. The rail is vertical and
        // the panes are unrelated, so a direction would only be decoration.
        ZStack {
            pane
                .id(vm.tab)
                .transition(paneTransition)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipped()
    }

    /// With Reduce Motion on, panes cross-fade and nothing scales.
    private var paneTransition: AnyTransition {
        if reduceMotion {
            return .opacity.animation(Theme.paneIn)
        }
        return .asymmetric(
            insertion: .opacity
                .combined(with: .scale(scale: 0.98))
                .animation(Theme.paneIn),
            removal: .opacity
                .combined(with: .scale(scale: 1.01))
                .animation(Theme.paneOut)
        )
    }

    @ViewBuilder
    private var pane: some View {
        switch vm.tab {
        case .media:
            MediaPane(media: vm.media, lyrics: vm.lyrics)
        case .agents:
            AgentsPane(agents: vm.agents, avatar: vm.avatar)
        case .shelf:
            ShelfPane(shelf: vm.shelf, isTargeted: panel.isDropTargeted)
        case .clipboard:
            ClipboardPane(clipboard: vm.clipboard, privacy: vm.privacy)
        case .snippets:
            SnippetsPane(snippets: vm.snippets, privacy: vm.privacy, wantsKeyboard: $panel.wantsKeyboard)
        case .currency:
            CurrencyPane(currencies: vm.currencies, wantsKeyboard: $panel.wantsKeyboard)
        case .timer:
            TimerPane(timer: timer)
        }
    }
}

/// Затемнение поверх стекла чёлки: у выреза чёрное, книзу сходит в чистое
/// стекло (вариант A, выбран 12.12 по кадру Canopy).
enum PanelGlassFade {
    static let stops: [(location: CGFloat, opacity: Double)] = [(0, 1), (0.22, 0.85), (0.62, 0.25), (1, 0)]

    static func gradient(_ color: Color) -> LinearGradient {
        LinearGradient(
            stops: stops.map { Gradient.Stop(color: color.opacity($0.opacity), location: $0.location) },
            startPoint: .top, endPoint: .bottom)
    }
}

/// Фон панели: чёрный, как чёлка. По переключателям в настройках на вкладке
/// «Музыка» подмешивается цвет обложки, а сам фон может стать стеклом.
/// Наблюдает за плеером сам, чтобы смена обложки не перерисовывала всю панель.
private struct PanelBackground: View {
    let topRadius: CGFloat
    let bottomRadius: CGFloat
    let paints: Bool
    /// Стекло только у открытой чёлки; ушки у выреза чёрные, как сам вырез.
    var glass = true
    let tintsWithSong: Bool
    @ObservedObject var media: MediaController
    @ObservedObject private var config = ConfigStore.shared

    private var songColor: Color? {
        guard config.matchSongColor, tintsWithSong, let accent = media.accent else { return nil }
        return Color(nsColor: accent)
    }

    var body: some View {
        let shape = NotchShape(topRadius: topRadius, bottomRadius: bottomRadius)
        let base = Color.black.mix(with: songColor ?? .black, by: songColor == nil ? 0 : config.songColorStrength)
        Group {
            if paints, glass, config.glass {
                // Общее стекло с тёмным оттенком: текст панели белый и должен
                // читаться на любых обоях, а кромка и размытие те же, что везде.
                // Затемнение всегда чёрное, чтобы верх сливался с вырезом;
                // цвет обложки живёт в слое под ним.
                GlassSurface(shape: shape, color: base, tint: config.glassTint)
                    .overlay(shape.fill(PanelGlassFade.gradient(.black)).allowsHitTesting(false))
            } else {
                shape.fill(paints ? base : Color.clear)
            }
        }
        // Тень только у чёрного: прозрачное стекло видело бы её сквозь себя
        // и мутнело.
        .shadow(color: .black.opacity(paints && !(glass && config.glass) ? 0.5 : 0), radius: 18, y: 8)
        .animation(Theme.artworkAnimation, value: songColor)
    }
}

/// Маленькая обложка в левом ушке: 20 pt, радиус 5.
private struct EarCover: View {
    @ObservedObject var media: MediaController

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 5, style: .continuous)
        ZStack {
            if let image = media.artwork {
                Image(nsImage: image).resizable().aspectRatio(contentMode: .fill)
            } else {
                Theme.surface
            }
        }
        .frame(width: 20, height: 20)
        .clipShape(shape)
        .animation(Theme.artworkAnimation, value: media.artwork)
    }
}

/// Волна в правом ушке, в цвете обложки. На паузе опадает.
private struct EarWave: View {
    @ObservedObject var media: MediaController

    var body: some View {
        IslandWave(isPlaying: media.isPlaying, color: media.accent.map { Color(nsColor: $0) } ?? Theme.primary)
    }
}

/// Observes the store on its own: rate fetches must not redraw the whole panel
/// on every keystroke in the amount fields, so the date badge observes the
/// store on its own.
private struct CurrencyRateDate: View {
    @ObservedObject var currencies: CurrencyStore

    var body: some View {
        if let date = currencies.rateDate {
            Text(date)
                .font(.panelCaptionMedium.monospacedDigit())
                .foregroundStyle(Theme.tertiary)
        }
    }
}

/// Tab switcher.
///
/// Hovering switches tabs, but only after the pointer has stopped: a pointer
/// crossing the rail on its way somewhere else is gone in a few dozen
/// milliseconds, while one that came to choose stays put. The same dwell
/// threshold is what separates "the mouse was flung across the top of the
/// screen" from "the mouse came to the notch" in `PointerWatcher`.
private struct Rail: View {
    @ObservedObject var vm: NotchViewModel
    @ObservedObject var panel: PanelState
    let tabs: [NotchViewModel.Tab]

    @State private var hovered: NotchViewModel.Tab?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Подсветка выбранной вкладки одна на всю колонку и переезжает между значками.
    @Namespace private var lens
    @State private var lensStretched = false

    /// Long enough to swallow a pass-through, short enough that a deliberate
    /// hover still feels like it answered instantly.
    private let dwell = Duration.milliseconds(150)

    var body: some View {
        VStack(spacing: NotchGeometry.railSpacing) {
            ForEach(tabs) { tab in
                Button {
                    panel.select(tab)
                } label: {
                    Image(systemName: tab.symbol)
                        .font(.system(size: 12, weight: .medium))
                        .frame(width: 30, height: panel.geometry.railIconHeight)
                        .background {
                            if vm.tab == tab {
                                LiquidLens(stretched: lensStretched)
                                    .matchedGeometryEffect(id: "selection", in: lens)
                            } else if hovered == tab {
                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    .fill(Theme.surface)
                            }
                        }
                        .foregroundStyle(vm.tab == tab ? Color.white : (hovered == tab ? Theme.secondary : Theme.tertiary))
                        .overlay(alignment: .topTrailing) { badge(for: tab) }
                        .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                }
                // Highlight, not growth: macOS marks the item under the pointer
                // with its background, and icons that swell on hover read as a
                // web page.
                .buttonStyle(.pressable)
                .help(tab.title)
                .onHover { inside in
                    if inside {
                        hovered = tab
                    } else if hovered == tab {
                        hovered = nil
                    }
                }
            }
        }
        .frame(width: 30)
        .frame(height: panel.geometry.standardContentHeight, alignment: .center)
        .animation(Theme.contentAnimation, value: hovered)
        .onChange(of: vm.tab) {
            guard !reduceMotion else { return }
            withAnimation(.spring(response: 0.18, dampingFraction: 0.9)) { lensStretched = true }
            withAnimation(.spring(response: 0.39, dampingFraction: 0.5).delay(0.16)) { lensStretched = false }
        }
        // С «Уменьшить движение» подсветка переставляется сразу.
        .animation(reduceMotion ? nil : Theme.openAnimation, value: vm.tab)
        // Moving to another icon cancels the pending switch along with the
        // task, so only the icon actually rested on ever wins.
        .task(id: hovered) {
            guard let hovered, hovered != vm.tab else { return }
            try? await Task.sleep(for: dwell)
            guard !Task.isCancelled else { return }
            panel.select(hovered)
        }
    }

    /// Точка на значке «Сессий»: оранжевая, если кто-то ждёт, синяя, если
    /// кто-то работает. Свободные и закончившие точки не получают.
    @ViewBuilder
    private func badge(for tab: NotchViewModel.Tab) -> some View {
        if tab == .agents, let worst = vm.agents.worst, worst >= .thinking {
            Circle().fill(worst.color).frame(width: 6, height: 6).offset(x: -3, y: 3)
        }
    }
}

/// The panel's own switches, in the column the notes used to open: the pin
/// and "Не спать". Same size and look as a rail icon, but toggles rather than
/// tabs — lit while on.
private struct PanelControls: View {
    @ObservedObject var vm: NotchViewModel
    @ObservedObject var panel: PanelState
    @State private var hovered: String?

    var body: some View {
        VStack(spacing: NotchGeometry.railSpacing) {
            control(
                id: "pin",
                symbol: vm.isPinned ? "pin.fill" : "pin",
                isOn: vm.isPinned,
                help: vm.isPinned ? localized("Unpin Panel (Esc)") : localized("Pin Panel")
            ) {
                vm.isPinned.toggle()
            }

            Spacer(minLength: 0)
        }
        .frame(width: 30)
        .frame(height: panel.geometry.standardContentHeight, alignment: .top)
        .animation(Theme.contentAnimation, value: vm.isPinned)
    }

    /// `id` rather than the symbol for hover: the symbol changes on click, and
    /// the highlight must not drop off the button still under the pointer.
    private func control(id: String, symbol: String, isOn: Bool, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 12, weight: .medium))
                .frame(width: 30, height: panel.geometry.railIconHeight)
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(isOn ? Theme.surfaceHover : (hovered == id ? Theme.surface : .clear))
                )
                .foregroundStyle(isOn ? Color.white : (hovered == id ? Theme.secondary : Theme.tertiary))
                .contentTransition(.symbolEffect(.replace))
                .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
        }
        .buttonStyle(.pressable)
        .onHover { inside in
            if inside { hovered = id } else if hovered == id { hovered = nil }
        }
        .help(help)
    }
}

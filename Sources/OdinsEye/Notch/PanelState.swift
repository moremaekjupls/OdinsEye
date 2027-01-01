import AppKit

/// One screen's share of the panel: whether the notch on *this* display is
/// open, and the geometry it is cut from.
///
/// The split is the pointer's. It is on exactly one display at a time, so
/// everything it drives — open, drop-targeted, holding the keyboard — belongs
/// to a screen, while the tab, the stores and the running services are the
/// same everywhere and stay in `NotchViewModel`.
@MainActor
final class PanelState: ObservableObject {
    @Published var isOpen = false { didSet { notify(isOpen != oldValue) } }
    @Published var isDropTargeted = false { didSet { notify(isDropTargeted != oldValue) } }
    /// Whether this screen's panel holds the keyboard. Per screen because only
    /// one window can be key, and it is this one the user clicked into.
    @Published var wantsKeyboard = false { didSet { notify(wantsKeyboard != oldValue) } }
    /// Открыта панель с вкладками, а не остров-плеер. Решается при каждом
    /// открытии (`IslandPolicy`): наведение при музыке даёт остров.
    @Published var expanded = true

    /// Раскрыть остров до панели: клик по острову, шеврон, свайп. Ставит владелец окна.
    var onExpand: (() -> Void)?
    func expand() { onExpand?() }

    /// Уровень на экране сейчас.
    var level: NotchLevel { isActive ? (expanded || isDropTargeted ? .panel : .island) : .closed }

    let geometry: NotchGeometry
    private let vm: NotchViewModel

    /// Raised when any of the three above moves, so whoever owns every screen
    /// can recompute what the shared model needs to know about the panels.
    var onChange: (() -> Void)?

    init(geometry: NotchGeometry, vm: NotchViewModel) {
        self.geometry = geometry
        self.vm = vm
    }

    /// Whether this screen is showing anything beyond the bare notch.
    var isActive: Bool { isOpen || isDropTargeted }

    /// Body this screen takes when open — asked whether it is open yet or not.
    ///
    /// Separate from `bodySize` because the rects are cut one step before the
    /// panel is marked open: `setOpen` grows the interactive area first, so
    /// the pointer never falls through a region the animation has not covered.
    /// Reading a size that returns the notch until `isOpen` flips would hand
    /// that step the collapsed size and leave the whole body drawn but deaf to
    /// the pointer.
    var openBodySize: CGSize {
        if expanded || isDropTargeted { return geometry.expandedSize }
        return vm.timer.isDone ? IslandPolicy.timerDoneSize : IslandPolicy.islandSize
    }

    /// Size of the visible body for the current state.
    /// Свёрнутая чёлка шире выреза, пока у неё ушки: зарядка, таймер или музыка.
    var bodySize: CGSize {
        isActive ? openBodySize : ChargePolicy.collapsedSize(
            notch: geometry.collapsedSize,
            earWidth: vm.ears.content?.width)
    }

    /// Hover and click both land here. A tab that types takes the keyboard
    /// either way: showing a field one cannot type into is worse than briefly
    /// dimming the caret of the window underneath, and the dwell threshold on
    /// the rail already keeps a passing pointer from arriving here at all.
    ///
    /// The tab is shared and the keyboard is not: choosing on one screen
    /// changes what every screen shows, but only this one starts listening.
    func select(_ tab: NotchViewModel.Tab) {
        if vm.tab != tab { Haptics.tick() }
        vm.tab = tab
        if tab.needsKeyboard { wantsKeyboard = true }
    }

    private func notify(_ changed: Bool) {
        guard changed else { return }
        onChange?()
    }
}

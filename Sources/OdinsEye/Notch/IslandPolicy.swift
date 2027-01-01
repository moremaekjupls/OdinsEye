import CoreGraphics

/// Насколько открыта чёлка. Остров (Figma 4a, вариант B) лежит между свёрнутой
/// чёлкой и панелью с вкладками.
enum NotchLevel: Equatable, Sendable {
    case closed
    /// Плеер 320×170: наведение, пока есть трек.
    case island
    /// Панель 620×208 с вкладками.
    case panel
}

/// Что случилось с чёлкой.
enum NotchEvent: Equatable, Sendable {
    case hover, click, chevron, swipeDown
    case drop, agentRequest, keyboard, menuToggle, timerDone
    case leave, escape, sleep
}

/// Какой уровень открыть по какому событию и какого он размера. Чистые правила.
enum IslandPolicy {
    static let islandSize = CGSize(width: 320, height: 170)
    /// Остров «Время вышло».
    static let timerDoneSize = CGSize(width: 320, height: 96)
    static let panelSize = CGSize(width: 620, height: 208)
    /// Сколько прокрутки двумя пальцами вниз считается жестом, а не случайностью.
    static let swipeThreshold: CGFloat = 24

    static func next(from level: NotchLevel, event: NotchEvent, hasTrack: Bool, pinned: Bool) -> NotchLevel {
        switch event {
        case .hover:
            return level == .closed ? (hasTrack ? .island : .panel) : level
        case .click, .chevron, .swipeDown:
            return level == .closed ? .closed : .panel
        case .timerDone:
            return level == .closed ? .island : level
        case .drop, .agentRequest, .keyboard, .menuToggle:
            return .panel
        case .leave, .escape:
            return pinned && level == .panel ? .panel : .closed
        case .sleep:
            return .closed
        }
    }

    static func bodySize(for level: NotchLevel, notch: CGSize) -> CGSize {
        switch level {
        case .closed: notch
        case .island: islandSize
        case .panel: panelSize
        }
    }

    /// Пальцы движутся вниз. С естественной прокруткой (по умолчанию в macOS)
    /// это положительная дельта, без неё отрицательная.
    static func isSwipeDown(accumulated: CGFloat, naturalScrolling: Bool) -> Bool {
        let fingers = naturalScrolling ? accumulated : -accumulated
        return fingers >= swipeThreshold
    }
}

import Foundation

/// Аварийный выход для окна на экране блокировки: метка-«мёртвая рука».
///
/// Перед показом окна метка пишется на диск, после снятия окна при разблокировке
/// удаляется. Если Mac завис и его пришлось перезагрузить (или приложение упало),
/// метка остаётся. Следующий запуск видит её, выключает функцию сам и говорит об
/// этом в настройках. Включить её снова можно только вручную.
struct LockScreenGuard {
    let url: URL

    init(url: URL = Support.file("lockscreen.armed")) {
        self.url = url
    }

    var isArmed: Bool { FileManager.default.fileExists(atPath: url.path) }

    func arm() {
        try? Data("armed \(Date())\n".utf8).write(to: url, options: .atomic)
    }

    func disarm() {
        try? FileManager.default.removeItem(at: url)
    }
}

/// Когда окно показывается и где стоит. Чистые правила.
enum LockScreenPolicy {
    static func shows(enabled: Bool, available: Bool, locked: Bool, hasTrack: Bool) -> Bool {
        enabled && available && locked && hasTrack
    }

    /// Верх свёрнутого плеера: под системными часами и датой.
    static let topFraction: CGFloat = 0.32
    /// Низ экрана принадлежит системе: поле пароля и Touch ID.
    static let reservedBottomFraction: CGFloat = 0.26
    /// Раскрытая обложка поднимается выше плеера. Низ у неё тот же: зона пароля.
    static let expandedTopFraction: CGFloat = 0.23
    /// Плеер: высота таблетки, зазор до обложки, ширина колонки, предел обложки.
    static let playerHeight: CGFloat = 128
    static let gap: CGFloat = 14
    static let columnWidth: CGFloat = 360
    /// Раскрытая таблетка шире свёрнутой (вариант B, Figma 7b).
    static let expandedColumnWidth: CGFloat = 380
    /// Обложка 260 pt, радиус 18: размер из макета, а не вся свободная высота.
    static let maxCover: CGFloat = 260
    static let coverRadius: CGFloat = 18
    /// Фон раскрытой обложки: затемнение и размытие (в pt экрана) из макета.
    static let backdropDim: Double = 0.28
    static let backdropBlur: CGFloat = 80
    /// Сторона картинки, которую размывают для фона.
    static let backdropThumb: CGFloat = 200

    /// Размытие в пикселях уменьшенной картинки. Картинку растягивают на
    /// ширину экрана, и вместе с ней растёт размытие; гауссова сигма около
    /// половины радиуса размытия в Figma.
    static func backdropSigma(screenWidth: CGFloat) -> CGFloat {
        backdropBlur / 2 * backdropThumb / max(screenWidth, backdropThumb)
    }
    /// Поля вокруг большой обложки, чтобы окно не обрезало тень.
    static let coverMargin: CGFloat = 24
    /// Обложка меньше этого не показывается: на низком экране остаётся один плеер.
    static let minCover: CGFloat = 110

    /// Что где стоит: окно с раскрытой обложкой, сторона обложки (0, если не
    /// помещается), плеер и весь экран для фона.
    struct Layout: Equatable {
        var frame: CGRect
        var coverSide: CGFloat
        var playerHeight: CGFloat
        var playerWidth: CGFloat
        /// Ширина таблетки, пока обложка раскрыта.
        var expandedPlayerWidth: CGFloat
        /// Насколько верх свёрнутого плеера ниже верха раскрытого окна.
        var topInset: CGFloat
        var screen: CGRect

        func playerWidth(expanded: Bool) -> CGFloat {
            expanded && coverSide > 0 ? expandedPlayerWidth : playerWidth
        }

        /// Маленькая обложка в таблетке: только пока большая не раскрыта. Если
        /// большая не помещается, маленькая стоит всегда.
        func showsThumbnail(expanded: Bool) -> Bool {
            coverSide == 0 || !expanded
        }

        /// Окно, пока обложка скрыта: один плеер под часами.
        var collapsedFrame: CGRect {
            CGRect(
                x: frame.midX - playerWidth / 2, y: frame.maxY - topInset - playerHeight,
                width: playerWidth, height: playerHeight)
        }
    }

    /// Раскладка в координатах экрана, колонка по центру. Свёрнутый плеер стоит
    /// под часами выше нижней зоны; раскрытая обложка поднимается выше и берёт
    /// всю высоту между часами и паролем, но не больше `maxCover`.
    static func layout(on screen: CGRect) -> Layout {
        let collapsedTop = screen.maxY - screen.height * topFraction
        let collapsedFloor = screen.minY + screen.height * reservedBottomFraction
        let playerWidth = min(columnWidth, screen.width * 0.9)
        let expandedWidth = min(expandedColumnWidth, screen.width * 0.9)
        let player = min(playerHeight, max(collapsedTop - collapsedFloor, 0))
        let top = screen.maxY - screen.height * expandedTopFraction
        var cover = min(maxCover, screen.width * 0.9 - 2 * coverMargin, max(top - collapsedFloor, 0) - player - gap - coverMargin)
        if cover < minCover { cover = 0 }
        guard cover > 0 else {
            let frame = CGRect(x: screen.midX - playerWidth / 2, y: collapsedTop - player, width: playerWidth, height: player)
            return Layout(
                frame: frame, coverSide: 0, playerHeight: player, playerWidth: playerWidth,
                expandedPlayerWidth: playerWidth, topInset: 0, screen: screen)
        }
        let width = max(expandedWidth, cover + 2 * coverMargin)
        let height = coverMargin + cover + gap + player
        let frame = CGRect(x: screen.midX - width / 2, y: top - height, width: width, height: height)
        return Layout(
            frame: frame, coverSide: cover, playerHeight: player, playerWidth: playerWidth,
            expandedPlayerWidth: expandedWidth, topInset: top - collapsedTop, screen: screen)
    }
}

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
    static let coverMargin: CGFloat = 56
    /// Обложка меньше этого не показывается: на низком экране остаётся один плеер.
    static let minCover: CGFloat = 110

    // MARK: Раскрытый вид, Figma 7b (11:443, холст 900×680)

    /// Высота холста кадра: вертикальные отступы кадра растягиваются под экран.
    static let frameHeight: CGFloat = 680
    static let frameWidth: CGFloat = 900
    /// Кадр целиком в масштабе экрана, как картинка: низ холста на низу экрана.
    static func frameScale(on screen: CGRect) -> CGFloat {
        min(screen.height / frameHeight, screen.width / frameWidth)
    }
    /// Верх холста кадра в координатах экрана.
    private static func canvasTop(on screen: CGRect) -> CGFloat {
        screen.minY + frameHeight * frameScale(on: screen)
    }
    /// Полоса пароля внизу (кадр: 66 из 680): единственное, что видно от системы.
    static func passwordStrip(on screen: CGRect) -> CGFloat { 66 * frameScale(on: screen) }
    /// Раскрытая таблетка 380×140.
    static let expandedPlayerHeight: CGFloat = 140
    /// Часы 84 pt: высота строки в кадре 102, зазор до обложки 18.
    static let clockHeight: CGFloat = 102
    /// Поле под тенью таблетки (тень кадра 15 / y10).
    static let shadowMargin: CGFloat = 26
    static let minFrameScale: CGFloat = 0.6

    /// Верх значка замка, даты и часов от верха экрана (кадр: 22, 58, 80).
    struct Clock: Equatable {
        var lockTop: CGFloat
        var dateTop: CGFloat
        var timeTop: CGFloat
        /// Масштаб кадра: размеры шрифтов и значка умножаются на него.
        var scale: CGFloat
    }

    static func clock(on screen: CGRect) -> Clock {
        let k = frameScale(on: screen)
        let top = screen.maxY - canvasTop(on: screen)
        return Clock(lockTop: top + 22 * k, dateTop: top + 58 * k, timeTop: top + 80 * k, scale: k)
    }

    /// «Суббота, 12 декабря»: день недели с заглавной, число, месяц.
    static func dateText(_ date: Date, locale: Locale = .current, timeZone: TimeZone = .current) -> String {
        let f = DateFormatter()
        f.locale = locale
        f.timeZone = timeZone
        f.setLocalizedDateFormatFromTemplate("EEEEdMMMM")
        let text = f.string(from: date)
        return text.prefix(1).uppercased() + text.dropFirst()
    }

    /// «17:00» по часам системы (12- или 24-часовой вид из локали).
    /// Всегда 24 часа, как в кадре: «6:45 PM» на английской системе
    /// расползалось вширь и было не похоже на макет.
    static func timeText(_ date: Date, locale: Locale = .current, timeZone: TimeZone = .current) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = timeZone
        f.dateFormat = "HH:mm"
        return f.string(from: date)
    }

    /// Дата на языке, на котором приложение показывает себя, а не системы.
    static func clockLocale(appLanguages: [String] = Bundle.main.preferredLocalizations) -> Locale {
        Locale(identifier: appLanguages.first ?? "en")
    }

    /// Непрозрачность фона по высоте (0 сверху, 1 снизу): кадр 7b закрыт
    /// фоном целиком, полосы с системной заставкой внизу нет.
    static func backdropOpacity(atFraction y: CGFloat, on screen: CGRect) -> CGFloat { 1 }

    /// Своя подпись внизу на месте системного поля пароля.
    static let passwordHintKey = "Touch ID or password"
    /// Подпись по кадру: по центру, 12 pt, низ холста минус 36.
    static func passwordHintBottom(on screen: CGRect) -> CGFloat { 30 * frameScale(on: screen) }

    /// Что где стоит. Окно одно на оба вида: вмещает свёрнутую таблетку под
    /// системными часами и раскрытую стопку на полосе пароля.
    struct Layout: Equatable {
        var frame: CGRect
        var coverSide: CGFloat
        var playerHeight: CGFloat
        var playerWidth: CGFloat
        /// Раскрытая таблетка: ширина, высота и её верх в координатах экрана.
        var expandedPlayerWidth: CGFloat
        var expandedPlayerHeight: CGFloat
        var expandedPlayerTop: CGFloat
        /// Верх большой обложки в координатах экрана.
        var coverTop: CGFloat
        /// Насколько верх свёрнутой таблетки ниже верха окна.
        var topInset: CGFloat
        /// Насколько верх обложки ниже верха окна.
        var coverInset: CGFloat
        var screen: CGRect

        func playerWidth(expanded: Bool) -> CGFloat {
            expanded && coverSide > 0 ? expandedPlayerWidth : playerWidth
        }

        func playerHeight(expanded: Bool) -> CGFloat {
            expanded && coverSide > 0 ? expandedPlayerHeight : playerHeight
        }

        /// Маленькая обложка в таблетке: только пока большая не раскрыта. Если
        /// большая не помещается, маленькая стоит всегда.
        func showsThumbnail(expanded: Bool) -> Bool {
            coverSide == 0 || !expanded
        }

        /// Окно, пока обложка скрыта: одна таблетка под часами.
        var collapsedFrame: CGRect {
            CGRect(
                x: frame.midX - playerWidth / 2, y: frame.maxY - topInset - playerHeight,
                width: playerWidth, height: playerHeight)
        }
    }

    /// Раскладка в координатах экрана, всё по центру.
    static func layout(on screen: CGRect) -> Layout {
        let collapsedTop = screen.maxY - screen.height * topFraction
        let collapsedFloor = screen.minY + screen.height * reservedBottomFraction
        let playerWidth = min(columnWidth, screen.width * 0.9)
        let player = min(playerHeight, max(collapsedTop - collapsedFloor, 0))
        let collapsed = CGRect(x: screen.midX - playerWidth / 2, y: collapsedTop - player, width: playerWidth, height: player)

        // Раскрытый вид: кадр 7b в масштабе экрана.
        let k = frameScale(on: screen)
        let canvas = canvasTop(on: screen)
        let pillTop = canvas - 474 * k
        let pillBottom = pillTop - expandedPlayerHeight * k
        // Кадр мельче 60 % уже не читается (часы меньше 50 pt): только таблетка.
        let cover = k < minFrameScale ? 0 : maxCover * k
        guard cover > 0 else {
            return Layout(
                frame: collapsed, coverSide: 0, playerHeight: player, playerWidth: playerWidth,
                expandedPlayerWidth: playerWidth, expandedPlayerHeight: player, expandedPlayerTop: collapsed.maxY,
                coverTop: collapsed.maxY, topInset: 0, coverInset: 0, screen: screen)
        }
        let coverTop = canvas - 200 * k
        let pillWidth = expandedColumnWidth * k
        let top = max(coverTop + coverMargin, collapsed.maxY)
        let bottom = min(pillBottom - shadowMargin, collapsed.minY)
        let width = max(pillWidth, cover) + 2 * coverMargin
        let frame = CGRect(x: screen.midX - width / 2, y: bottom, width: width, height: top - bottom)
        return Layout(
            frame: frame, coverSide: cover, playerHeight: player, playerWidth: playerWidth,
            expandedPlayerWidth: pillWidth, expandedPlayerHeight: expandedPlayerHeight * k, expandedPlayerTop: pillTop,
            coverTop: coverTop, topInset: top - collapsed.maxY, coverInset: top - coverTop, screen: screen)
    }
}

import CoreGraphics
import Foundation
import Testing
@testable import OdinsEye

@Suite struct LockScreenTests {
    @Test func markLifecycle() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("lockmark-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let mark = LockScreenGuard(url: dir.appendingPathComponent("lockscreen.armed"))
        #expect(!mark.isArmed)
        mark.arm()
        #expect(mark.isArmed)
        mark.disarm()
        #expect(!mark.isArmed)
        mark.disarm() // повторно: без ошибки
    }

    @Test func showsOnlyWhenEverythingIsTrue() {
        #expect(LockScreenPolicy.shows(enabled: true, available: true, locked: true, hasTrack: true))
        #expect(!LockScreenPolicy.shows(enabled: false, available: true, locked: true, hasTrack: true))
        #expect(!LockScreenPolicy.shows(enabled: true, available: false, locked: true, hasTrack: true))
        #expect(!LockScreenPolicy.shows(enabled: true, available: true, locked: false, hasTrack: true))
        #expect(!LockScreenPolicy.shows(enabled: true, available: true, locked: true, hasTrack: false))
    }

    private static let screens = [
        CGRect(x: 0, y: 0, width: 1470, height: 956), CGRect(x: 0, y: 0, width: 1512, height: 982),
        CGRect(x: -1920, y: 0, width: 1920, height: 1080), CGRect(x: 0, y: 0, width: 1280, height: 600),
        CGRect(x: 0, y: 0, width: 900, height: 680),
    ]

    /// Свёрнутая таблетка не меняется (7b трогает только раскрытый вид): 360×128
    /// под системными часами, выше зоны пароля, по центру.
    @Test func collapsedPlayerIsUnchanged() {
        for screen in Self.screens {
            let c = LockScreenPolicy.layout(on: screen).collapsedFrame
            #expect(c.width == min(360, screen.width * 0.9))
            #expect(c.height == 128)
            #expect(abs(c.maxY - (screen.maxY - screen.height * 0.32)) < 0.5)
            #expect(abs(c.midX - screen.midX) < 0.5)
        }
    }

    /// Кадр 7b (Figma 11:443, 900×680) один в один: значок замка сверху 22,
    /// дата 58, часы 80; обложка 260 сверху на 200; таблетка 380×140 сверху
    /// на 474, низ 614; ниже только полоса пароля 66.
    @Test func frame7bOnItsOwnCanvas() {
        let screen = CGRect(x: 0, y: 0, width: 900, height: 680)
        let l = LockScreenPolicy.layout(on: screen)
        let fromTop = { (y: CGFloat) in screen.maxY - y }
        #expect(l.coverSide == 260)
        #expect(abs(fromTop(l.coverTop) - 200) < 0.5)
        #expect(abs(fromTop(l.expandedPlayerTop) - 474) < 0.5)
        #expect(l.expandedPlayerHeight == 140)
        #expect(l.playerWidth(expanded: true) == 380)
        #expect(abs(fromTop(l.expandedPlayerTop - 140) - 614) < 0.5)
        let clock = LockScreenPolicy.clock(on: screen)
        #expect(abs(clock.lockTop - 22) < 0.5 && abs(clock.dateTop - 58) < 0.5 && abs(clock.timeTop - 80) < 0.5)
        #expect(abs(LockScreenPolicy.passwordStrip(on: screen) - 66) < 0.5)
    }

    /// Кадр 7b целиком в масштабе экрана, как картинка из Figma: масштаб
    /// min(высота / 680, ширина / 900), низ холста на низу экрана. Обложка,
    /// таблетка, часы и полоса пароля растут вместе, промежутки те же.
    @Test func wholeFrameScalesWithTheScreen() {
        for screen in Self.screens {
            let l = LockScreenPolicy.layout(on: screen)
            guard l.coverSide > 0 else { continue }
            let k = LockScreenPolicy.frameScale(on: screen)
            #expect(abs(k - min(screen.height / 680, screen.width / 900)) < 0.001)
            #expect(abs(l.coverSide - 260 * k) < 0.5)
            #expect(abs(l.playerWidth(expanded: true) - 380 * k) < 0.5)
            #expect(abs(l.expandedPlayerHeight - 140 * k) < 0.5)
            #expect(abs(LockScreenPolicy.passwordStrip(on: screen) - 66 * k) < 0.5)
            let canvasTop = screen.minY + 680 * k
            #expect(abs(canvasTop - l.coverTop - 200 * k) < 0.5)
            #expect(abs(canvasTop - l.expandedPlayerTop - 474 * k) < 0.5)
            let clock = LockScreenPolicy.clock(on: screen)
            #expect(abs(clock.timeTop - (screen.maxY - canvasTop + 80 * k)) < 0.5)
            #expect(abs(clock.scale - k) < 0.001)
        }
    }

    /// На любом экране, где обложка помещается: стопка стоит на полосе пароля,
    /// обложка не залезает на часы, окно вмещает и свёрнутую таблетку, и
    /// раскрытую стопку с полями для тени.
    @Test func expandedStackSitsOnThePasswordStrip() {
        for screen in Self.screens {
            let l = LockScreenPolicy.layout(on: screen)
            guard l.coverSide > 0 else { continue }
            let strip = LockScreenPolicy.passwordStrip(on: screen)
            let bottom = l.expandedPlayerTop - l.expandedPlayerHeight
            #expect(abs(bottom - (screen.minY + strip)) < 0.5)
            #expect(abs(l.coverTop - l.coverSide - LockScreenPolicy.gap * LockScreenPolicy.frameScale(on: screen) - l.expandedPlayerTop) < 0.5)
            let clock = LockScreenPolicy.clock(on: screen)
            #expect(l.coverTop <= screen.maxY - clock.timeTop - (LockScreenPolicy.clockHeight + 18) * clock.scale + 0.5)
            #expect(l.frame.contains(l.collapsedFrame))
            #expect(l.frame.maxY >= l.coverTop + LockScreenPolicy.coverMargin - 0.5)
            #expect(l.frame.minY <= bottom - LockScreenPolicy.shadowMargin + 0.5)
            #expect(l.frame.width >= l.playerWidth(expanded: true) + 2 * LockScreenPolicy.coverMargin)
            #expect(abs(l.coverInset - (l.frame.maxY - l.coverTop)) < 0.5)
            #expect(abs(l.frame.maxY - l.collapsedFrame.maxY - l.topInset) < 0.5)
        }
    }

    @Test func lowScreenKeepsOnlyThePlayer() {
        let layout = LockScreenPolicy.layout(on: CGRect(x: 0, y: 0, width: 800, height: 300))
        #expect(layout.coverSide == 0)
        #expect(layout.frame == layout.collapsedFrame)
    }

    @Test func thumbnailOnlyWhileCollapsed() {
        let regular = LockScreenPolicy.layout(on: CGRect(x: 0, y: 0, width: 1470, height: 956))
        #expect(regular.showsThumbnail(expanded: false))
        #expect(!regular.showsThumbnail(expanded: true))
        let low = LockScreenPolicy.layout(on: CGRect(x: 0, y: 0, width: 800, height: 300))
        #expect(low.showsThumbnail(expanded: true))
    }

    /// Дата и часы как в кадре: «Суббота, 12 декабря», «17:00».
    @Test func clockTextFollowsTheFrame() {
        var parts = DateComponents()
        parts.year = 2026; parts.month = 12; parts.day = 12; parts.hour = 17; parts.minute = 0
        let ru = Locale(identifier: "ru_RU")
        var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "UTC")!
        let date = cal.date(from: parts)!
        #expect(LockScreenPolicy.dateText(date, locale: ru, timeZone: cal.timeZone) == "Суббота, 12 декабря")
        #expect(LockScreenPolicy.timeText(date, locale: ru, timeZone: cal.timeZone) == "17:00")
    }

    /// Фото живой блокировки 12.12: на английской системе вышло «6:45 PM».
    /// Часы кадра всегда 24-часовые, без AM/PM, при любой локали.
    @Test func clockIs24HourOnAnEnglishSystem() {
        var parts = DateComponents()
        parts.year = 2026; parts.month = 12; parts.day = 12; parts.hour = 18; parts.minute = 45
        var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "UTC")!
        let date = cal.date(from: parts)!
        for id in ["en_US", "ru_RU", "en_GB", "uz_Latn_UZ"] {
            #expect(LockScreenPolicy.timeText(date, locale: Locale(identifier: id), timeZone: cal.timeZone) == "18:45")
        }
    }

    /// Дата на языке приложения, а не системы: приложение по-русски даёт
    /// «Суббота, 12 декабря» и на английской системе.
    @Test func dateFollowsTheAppLanguage() {
        #expect(LockScreenPolicy.clockLocale(appLanguages: ["ru"]).language.languageCode?.identifier == "ru")
        #expect(LockScreenPolicy.clockLocale(appLanguages: ["en"]).language.languageCode?.identifier == "en")
    }

    /// Фото живой блокировки 12.12: внизу фон сходил на нет, и в полосе
    /// была видна системная заставка. Как в кадре: фон непрозрачен до низа.
    @Test func backdropReachesTheBottom() {
        for screen in Self.screens {
            for y in stride(from: 0.0, through: 1.0, by: 0.05) {
                #expect(LockScreenPolicy.backdropOpacity(atFraction: y, on: screen) == 1)
            }
        }
    }

    /// Своя подпись внизу вместо системного поля, переведена.
    @Test func passwordHintIsLocalized() throws {
        #expect(LockScreenPolicy.passwordHintKey == "Touch ID or password")
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let ru = try String(contentsOf: root.appendingPathComponent("Resources/ru.lproj/Localizable.strings"), encoding: .utf8)
        #expect(ru.contains("\"Touch ID or password\" = \"Touch ID или пароль\";"))
    }

    /// Фон раскрытой обложки: затемнение 28 %, размытие пересчитано из 80 pt
    /// экрана в пиксели уменьшенной до 200 px картинки.
    @Test func backdropDimAndBlur() {
        #expect(LockScreenPolicy.backdropDim == 0.28)
        let sigma = LockScreenPolicy.backdropSigma(screenWidth: 1470)
        #expect(abs(sigma - 40 * 200 / 1470) < 0.01)
        #expect(LockScreenPolicy.backdropSigma(screenWidth: 0) > 0)
    }
}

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

    @Test func layoutStaysAboveThePasswordZone() {
        for screen in [CGRect(x: 0, y: 0, width: 1470, height: 956), CGRect(x: 0, y: 0, width: 1280, height: 600),
                       CGRect(x: -1920, y: 0, width: 1920, height: 1080), CGRect(x: 0, y: 0, width: 1512, height: 982),
                       CGRect(x: 0, y: 0, width: 360, height: 700), CGRect(x: 0, y: 0, width: 800, height: 300)] {
            let layout = LockScreenPolicy.layout(on: screen)
            // Свёрнутый плеер: под часами и выше нижней зоны.
            let collapsed = layout.collapsedFrame
            #expect(collapsed.minY >= screen.minY + screen.height * LockScreenPolicy.reservedBottomFraction - 0.5)
            #expect(collapsed.maxY <= screen.maxY - screen.height * 0.31)
            // Раскрытая обложка выше и крупнее, но не заходит на часы и пароль.
            #expect(layout.frame.minY >= screen.minY + screen.height * LockScreenPolicy.reservedBottomFraction - 0.5)
            #expect(layout.frame.maxY <= screen.maxY - screen.height * 0.22)
            #expect(abs(layout.frame.midX - screen.midX) < 0.5)
            #expect(abs(collapsed.midX - screen.midX) < 0.5)
            #expect(layout.frame.width <= screen.width * 0.9 + 0.5)
            #expect(layout.coverSide <= layout.frame.width + 0.5)
            #expect(layout.screen == screen)
        }
    }

    /// На обычном экране видны и обложка, и плеер, и вместе они дают окно.
    /// Вариант B (Figma 7b, утверждён 12.12): обложка 260 pt, не больше, даже
    /// если места хватает на крупнее.
    @Test func regularScreenShowsCoverAndPlayer() {
        let layout = LockScreenPolicy.layout(on: CGRect(x: 0, y: 0, width: 1470, height: 956))
        #expect(layout.coverSide == 260)
        #expect(layout.playerHeight == LockScreenPolicy.playerHeight)
        #expect(abs(layout.frame.height - (LockScreenPolicy.coverMargin + layout.coverSide + LockScreenPolicy.gap + layout.playerHeight)) < 0.5)
    }

    /// Свёрнутое окно это один плеер под часами, внутри раскрытого со сдвигом `topInset`.
    @Test func collapsedFrameIsThePlayerBelowTheClock() {
        let layout = LockScreenPolicy.layout(on: CGRect(x: 0, y: 0, width: 1470, height: 956))
        #expect(layout.collapsedFrame.height == layout.playerHeight)
        #expect(layout.collapsedFrame.width == LockScreenPolicy.columnWidth)
        #expect(abs(layout.frame.maxY - layout.collapsedFrame.maxY - layout.topInset) < 0.5)
        #expect(layout.topInset > 0)
        #expect(layout.frame.contains(layout.collapsedFrame))
    }

    /// На низком экране обложка уходит, плеер остаётся.
    @Test func lowScreenKeepsOnlyThePlayer() {
        let layout = LockScreenPolicy.layout(on: CGRect(x: 0, y: 0, width: 800, height: 300))
        #expect(layout.coverSide == 0)
        #expect(layout.frame.height == layout.playerHeight)
    }

    /// Вариант B: раскрытая таблетка 380 pt, свёрнутая 360, высота одна и та же
    /// (128), чтобы таблетка не прыгала по высоте.
    @Test func expandedPillIsWiderThanCollapsed() {
        let layout = LockScreenPolicy.layout(on: CGRect(x: 0, y: 0, width: 1470, height: 956))
        #expect(layout.playerWidth(expanded: false) == 360)
        #expect(layout.playerWidth(expanded: true) == 380)
        #expect(layout.playerHeight == 128)
        #expect(layout.frame.width >= layout.playerWidth(expanded: true))
        // Узкий экран: таблетка не шире 90 % экрана ни в каком виде.
        let narrow = LockScreenPolicy.layout(on: CGRect(x: 0, y: 0, width: 360, height: 700))
        #expect(narrow.playerWidth(expanded: true) <= 360 * 0.9 + 0.5)
        #expect(narrow.playerWidth(expanded: false) <= 360 * 0.9 + 0.5)
    }

    /// Маленькая обложка в таблетке есть только в свёрнутом виде: раскрытая
    /// стоит сверху и заменяет её. Если большая не помещается, маленькая
    /// остаётся всегда.
    @Test func thumbnailOnlyWhileCollapsed() {
        let regular = LockScreenPolicy.layout(on: CGRect(x: 0, y: 0, width: 1470, height: 956))
        #expect(regular.showsThumbnail(expanded: false))
        #expect(!regular.showsThumbnail(expanded: true))
        let low = LockScreenPolicy.layout(on: CGRect(x: 0, y: 0, width: 800, height: 300))
        #expect(low.showsThumbnail(expanded: false))
        #expect(low.showsThumbnail(expanded: true))
    }

    /// Стопка «обложка, зазор, таблетка» стоит под часами и целиком выше зоны
    /// пароля на любых экранах, где обложка помещается, и центрирована.
    @Test func expandedStackSitsBetweenClockAndPassword() {
        for screen in [CGRect(x: 0, y: 0, width: 1470, height: 956), CGRect(x: 0, y: 0, width: 1512, height: 982),
                       CGRect(x: -1920, y: 0, width: 1920, height: 1080), CGRect(x: 0, y: 0, width: 1280, height: 600)] {
            let layout = LockScreenPolicy.layout(on: screen)
            guard layout.coverSide > 0 else { continue }
            let floor = screen.minY + screen.height * LockScreenPolicy.reservedBottomFraction
            #expect(layout.frame.minY >= floor - 0.5)
            #expect(layout.frame.maxY <= screen.maxY - screen.height * 0.22)
            #expect(layout.coverSide <= 260)
            #expect(abs(layout.frame.height - (LockScreenPolicy.coverMargin + layout.coverSide + LockScreenPolicy.gap + layout.playerHeight)) < 0.5)
        }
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

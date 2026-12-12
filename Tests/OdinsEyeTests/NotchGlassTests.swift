import AppKit
import Testing
@testable import OdinsEye

/// Стекло чёлки (12.12, вариант A по кадру Canopy). Панель не бывает ключевым
/// окном, а в неактивном окне macOS рисует вместо стекла серую заглушку.
@MainActor
@Suite struct NotchGlassTests {
    @Test func notchPanelAlwaysLooksActive() {
        let panel = NotchPanel(contentRect: NSRect(x: 0, y: 0, width: 320, height: 170))
        #expect(panel.value(forKey: "_hasActiveAppearance") as? Bool == true)
    }

    /// Сверху чёрное от выреза, книзу чистое стекло.
    @Test func fadeRunsFromOpaqueToClear() {
        let stops = PanelGlassFade.stops
        #expect(stops.first?.opacity == 1 && stops.first?.location == 0)
        #expect(stops.last?.opacity == 0 && stops.last?.location == 1)
        #expect(zip(stops, stops.dropFirst()).allSatisfy { $0.location < $1.location && $0.opacity > $1.opacity })
    }

    /// Окно плеера на блокировке тоже не бывает ключевым (12.12, «так же»).
    @Test func lockWindowAlwaysLooksActive() {
        let window = LockWindow(contentRect: NSRect(x: 0, y: 0, width: 380, height: 142), interactive: false)
        #expect(window.value(forKey: "_hasActiveAppearance") as? Bool == true)
        #expect(!window.canBecomeKey)
    }

    /// Метод закрытый. Если macOS его уберёт, тест скажет об этом раньше глаз.
    @Test func systemStillHasThePrivateMethod() {
        #expect(NSWindow.instancesRespond(to: Selector(("_hasActiveAppearance"))))
    }
}

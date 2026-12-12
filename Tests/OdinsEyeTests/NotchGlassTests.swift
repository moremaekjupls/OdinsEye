import AppKit
import Testing
@testable import OdinsEye

/// Стекло чёлки (12.12, вариант A по кадру Canopy). Панель не бывает ключевым
/// окном, а в неактивном окне macOS рисует вместо стекла серую заглушку.
@MainActor
@Suite struct NotchGlassTests {
    @Test func notchPanelAlwaysLooksActive() {
        let panel = NotchPanel(contentRect: NSRect(x: 0, y: 0, width: 320, height: 170))
        for key in ["_hasActiveAppearance", "_hasKeyAppearance", "_hasMainAppearance"] {
            #expect(panel.value(forKey: key) as? Bool == true, "\(key)")
        }
    }

    /// Сверху чёрное от выреза, книзу чистое стекло.
    @Test func fadeRunsFromOpaqueToClear() {
        let stops = PanelGlassFade.stops
        #expect(stops.first?.opacity == 1 && stops.first?.location == 0)
        #expect(stops.last?.opacity == 0 && stops.last?.location == 1)
        #expect(zip(stops, stops.dropFirst()).allSatisfy { $0.location < $1.location && $0.opacity > $1.opacity })
    }
}

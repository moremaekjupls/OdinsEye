import AppKit
import Testing
@testable import OdinsEye

/// Значок строки меню (утверждён Дамиром 12.12): одноцветный робот-шаблон
/// 18×18 pt вместо цветной иконки приложения.
@MainActor @Suite struct MenuBarIconTests {
    private func alpha(_ image: NSImage, x: CGFloat, y: CGFloat) -> CGFloat {
        // 36×36 px: одна точка сетки — один пиксель, y сверху вниз.
        let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: 36, pixelsHigh: 36, bitsPerSample: 8, samplesPerPixel: 4,
            hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        image.draw(in: CGRect(x: 0, y: 0, width: 36, height: 36))
        NSGraphicsContext.restoreGraphicsState()
        return rep.colorAt(x: Int(x), y: Int(y))?.alphaComponent ?? 0
    }

    @Test func isATemplateOf18Points() {
        let icon = MenuBarIcon.robot()
        #expect(icon.isTemplate)
        #expect(icon.size == CGSize(width: 18, height: 18))
    }

    /// Тело залито, визор вырезан, глаза в визоре залиты, вокруг пусто.
    @Test func bodyVisorEyesByTheGrid() {
        let icon = MenuBarIcon.robot()
        #expect(alpha(icon, x: 18, y: 28) > 0.9)       // тело под визором
        #expect(alpha(icon, x: 11, y: 16) < 0.1)       // визор слева от глаз
        #expect(alpha(icon, x: 14.6, y: 16) > 0.9)     // левый глаз
        #expect(alpha(icon, x: 21.4, y: 16) > 0.9)     // правый глаз
        #expect(alpha(icon, x: 5, y: 21) > 0.9)        // левая ручка
        #expect(alpha(icon, x: 1, y: 1) < 0.1)         // угол пуст
    }
}

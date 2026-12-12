import AppKit
import SwiftUI

/// Одна поверхность-стекло для всего приложения: панель в чёлке, карточка на
/// экране блокировки. Общая, чтобы стекло везде выглядело одинаково.
///
/// Вид «Стекло» (выбран 12.12, как у Canopy): системное прозрачное
/// `glassEffect(.clear)`. Обои под ним видны чётко, кромку и преломление даёт
/// система. Поверх по ползунку тёмный слой 0–30 %, по умолчанию 0. Белый текст
/// на светлых обоях держит мягкая тень (`glassLegible`).
///
/// Где стекла нет (SDK или система старше macOS 26) и при «Уменьшить
/// прозрачность» поверхность сплошная, как вид «Чёрный».
struct GlassSurface<S: Shape>: View {
    let shape: S
    /// Основа: чёрная или подмешанный цвет обложки.
    var color: Color = .black
    /// Тёмный слой поверх стекла, от 0 до 0,3.
    var tint: Double = ConfigStore.glassTintDefault
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        if reduceTransparency || !GlassSupport.available {
            shape.fill(color)
        } else {
            glass
        }
    }

    /// `glassEffect` есть только в SDK macOS 26 (Swift 6.2 и новее). `#available`
    /// решает при запуске, но не спасает от ошибки компиляции на старом SDK,
    /// поэтому вызов закрыт ещё и проверкой компилятора.
    @ViewBuilder
    private var glass: some View {
        #if compiler(>=6.2)
        if #available(macOS 26.0, *) {
            Color.clear.glassEffect(.clear, in: shape)
                .overlay(shape.fill(color.opacity(tint)).allowsHitTesting(false))
        } else {
            shape.fill(color)
        }
        #else
        shape.fill(color)
        #endif
    }
}

enum GlassSupport {
    /// Есть ли системное стекло в этой сборке и на этой системе.
    static var available: Bool {
        #if compiler(>=6.2)
        if #available(macOS 26.0, *) { return true }
        #endif
        return false
    }
}

extension View {
    /// Белый текст и значки на прозрачном стекле: мягкая тень, чтобы читались
    /// и на светлых обоях. На чёрном не нужна.
    func glassLegible(_ on: Bool) -> some View {
        shadow(color: .black.opacity(on ? 0.45 : 0), radius: on ? 3 : 0, y: on ? 1 : 0)
    }
}

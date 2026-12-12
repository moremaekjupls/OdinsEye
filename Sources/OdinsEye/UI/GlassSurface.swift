import AppKit
import SwiftUI

/// Одна поверхность-стекло для всего приложения: панель в чёлке, карточка на
/// экране блокировки. Общая, чтобы стекло везде выглядело одинаково.
///
/// Стекло A (Figma 7:382, выбрано 12.12): системное `glassEffect(.regular)` и
/// поверх тонкий тёмный слой, чтобы белый текст читался на светлых обоях
/// (панель 16 %, таблетка 12 % по умолчанию, ползунок в настройках). Кромку,
/// блик и преломление даёт само системное стекло, нарисованных поверх нет.
///
/// Где системного стекла нет (SDK старше macOS 26, система старше 26), материал
/// с той же тонировкой и нарисованной волосяной рамкой: без неё материал
/// выглядит дырой в окне. «Уменьшить прозрачность»: плотная поверхность с рамкой.
struct GlassSurface<S: Shape>: View {
    let shape: S
    /// Основа оттенка: чёрная или подмешанный цвет обложки.
    var color: Color = .black
    /// Насколько оттенок закрывает стекло, от 0 до 1.
    var tint: Double = ConfigStore.glassATint
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        if reduceTransparency {
            shape.fill(Color(white: 0.11)).overlay(rim)
        } else {
            glass
        }
    }

    /// Нарисованная рамка с яркой верхней кромкой: только там, где её не даёт система.
    private var rim: some View {
        shape.stroke(
            LinearGradient(
                colors: [Color.white.opacity(0.42), Color.white.opacity(0.08), Color.white.opacity(0.14)],
                startPoint: .top, endPoint: .bottom),
            lineWidth: 1)
    }

    private var fallback: some View {
        ZStack {
            shape.fill(.ultraThinMaterial)
            shape.fill(color.opacity(tint))
            rim
        }
    }

    /// `glassEffect` есть только в SDK macOS 26 (Swift 6.2 и новее). `#available`
    /// решает, что делать при запуске, но не спасает от ошибки компиляции на
    /// старом SDK, поэтому сам вызов закрыт ещё и проверкой компилятора. Раннер
    /// CI собирает старым Xcode и получает материал.
    @ViewBuilder
    private var glass: some View {
        #if compiler(>=6.2)
        if #available(macOS 26.0, *) {
            // Чёрный слой поверх стекла, как в макете: ровное затемнение.
            // Тонировка самого стекла (`.tint`) красит его сильнее заданного.
            Color.clear.glassEffect(.regular, in: shape)
                .overlay(shape.fill(color.opacity(tint)).allowsHitTesting(false))
        } else {
            fallback
        }
        #else
        fallback
        #endif
    }
}

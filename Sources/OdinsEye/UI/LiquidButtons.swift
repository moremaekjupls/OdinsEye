import SwiftUI

/// Жидкая капля под кнопкой (вариант B по библиотеке liquid glass): под
/// курсором раздувается и покачивается, при нажатии растёт сильнее, за мышью
/// тянется с резинкой. С «Уменьшить движение» остаётся только подсветка.
enum LiquidDrop {
    /// Дальше этого кнопка за курсором не уходит.
    static let reach: CGFloat = 18

    /// На сколько капля больше (или меньше) самой кнопки.
    static func growth(hover: Bool, down: Bool, prominent: Bool) -> CGFloat {
        if down { return 14 }
        if hover { return 6 }
        return prominent ? 0 : -10
    }

    static func band(_ x: CGFloat) -> CGFloat {
        (1 - 1 / (abs(x) * 0.55 / 48 + 1)) * reach * (x < 0 ? -1 : 1)
    }

    /// Отпустили достаточно близко, чтобы это считалось нажатием. Дрожание
    /// трекпада нажатие не съедает.
    /// `point` в координатах самой кнопки: считается от её центра, а не от
    /// точки нажатия.
    static func releases(at point: CGPoint, size: CGFloat) -> Bool {
        hypot(point.x - size / 2, point.y - size / 2) <= size / 2 + 8
    }

    /// Вытягивается вдоль тяги и худеет поперёк.
    static func stretch(_ pull: CGSize) -> CGSize {
        let kx = min(abs(pull.width) / 60, 0.2), ky = min(abs(pull.height) / 60, 0.2)
        return CGSize(width: (1 + kx) / (1 + ky).squareRoot(), height: (1 + ky) / (1 + kx).squareRoot())
    }
}

/// `PrimitiveButtonStyle`: нажатие и тягу ведёт один жест. Отдельный
/// `DragGesture` поверх обычной кнопки отменял нажатие уже от сдвига в 3 pt.
struct LiquidButtonStyle: PrimitiveButtonStyle {
    var size: CGFloat = 40
    var prominent = false

    func makeBody(configuration: Configuration) -> some View {
        LiquidButton(configuration: configuration, size: size, prominent: prominent)
    }

    private struct LiquidButton: View {
        let configuration: PrimitiveButtonStyleConfiguration
        let size: CGFloat
        let prominent: Bool
        @Environment(\.isEnabled) private var isEnabled
        @Environment(\.accessibilityReduceMotion) private var reduceMotion
        @State private var hovering = false
        /// `GestureState`, а не `State`: отменённый жест (окно ушло, панель
        /// перестала ловить мышь) иначе оставил бы кнопку оттянутой.
        @GestureState(resetTransaction: Transaction(animation: .spring(response: 0.5, dampingFraction: 0.58)))
        private var drag: CGSize?

        var body: some View {
            let down = drag != nil && isEnabled
            let pull =
                reduceMotion || !isEnabled
                ? .zero
                : CGSize(width: LiquidDrop.band(drag?.width ?? 0), height: LiquidDrop.band(drag?.height ?? 0))
            let hover = hovering && isEnabled
            let growth = reduceMotion ? 0 : LiquidDrop.growth(hover: hover, down: down, prominent: prominent)
            let stretch = LiquidDrop.stretch(pull)
            let lit: Double = down ? 0.30 : hover ? 0.18 : prominent ? 0.14 : 0
            let rim: Double = down || hover ? 1 : 0

            ZStack {
                // Ширина и высота на разных свободных пружинах, поэтому капля
                // покачивается.
                Capsule()
                    .fill(.white.opacity(lit))
                    .overlay(
                        Capsule().strokeBorder(
                            LinearGradient(
                                colors: [.white.opacity(0.75), .white.opacity(0.1), .white.opacity(0.45)],
                                startPoint: .topLeading, endPoint: .bottomTrailing),
                            lineWidth: 1
                        )
                        .opacity(rim))
                    .frame(width: size + growth)
                    .animation(.spring(response: 0.37, dampingFraction: 0.42), value: growth)
                    .frame(height: size + growth)
                    .animation(.spring(response: 0.52, dampingFraction: 0.34), value: growth)
                configuration.label
                    .scaleEffect(down && !reduceMotion ? 1.12 : 1)
                    .animation(.spring(response: 0.39, dampingFraction: 0.6), value: down)
            }
            .frame(width: size, height: size)
            .scaleEffect(x: stretch.width, y: stretch.height)
            .offset(pull)
            // Неподвижная рамка: жест и зона нажатия не ездят вместе с каплей.
            .frame(width: size, height: size)
            .contentShape(Circle())
            .onHover { hovering = $0 }
            .animation(Theme.contentAnimation, value: lit)
            .onDisappear { hovering = false }
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { configuration.trigger() }
            .gesture(
                DragGesture(minimumDistance: 0)
                    .updating($drag) { value, drag, transaction in
                        transaction.animation = .spring(response: 0.18, dampingFraction: 1)
                        drag = value.translation
                    }
                    .onEnded { value in
                        if isEnabled, LiquidDrop.releases(at: value.location, size: size) { configuration.trigger() }
                    })
        }
    }
}

/// Линза выбранной вкладки: переезжает и по дороге вытягивается по ходу.
/// Вытяжкой управляет колонка вкладок: только при смене вкладки, не при
/// каждом открытии панели.
struct LiquidLens: View {
    var stretched: Bool

    var body: some View {
        Capsule()
            .fill(Theme.surfaceHover)
            .overlay(Capsule().strokeBorder(.white.opacity(0.35), lineWidth: 1))
            .scaleEffect(x: stretched ? 0.88 : 1, y: stretched ? 1.2 : 1)
    }
}

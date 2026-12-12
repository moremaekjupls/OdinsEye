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

    /// Вытягивается вдоль тяги и худеет поперёк.
    static func stretch(_ pull: CGSize) -> CGSize {
        let kx = min(abs(pull.width) / 60, 0.2), ky = min(abs(pull.height) / 60, 0.2)
        return CGSize(width: (1 + kx) / (1 + ky).squareRoot(), height: (1 + ky) / (1 + kx).squareRoot())
    }
}

struct LiquidButtonStyle: ButtonStyle {
    var size: CGFloat = 40
    var prominent = false

    func makeBody(configuration: Configuration) -> some View {
        LiquidButton(configuration: configuration, size: size, prominent: prominent)
    }

    private struct LiquidButton: View {
        let configuration: ButtonStyleConfiguration
        let size: CGFloat
        let prominent: Bool
        @Environment(\.isEnabled) private var isEnabled
        @Environment(\.accessibilityReduceMotion) private var reduceMotion
        @State private var hovering = false
        @State private var pull = CGSize.zero

        var body: some View {
            let down = configuration.isPressed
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
            .contentShape(Circle())
            .onHover { hovering = $0 }
            .animation(Theme.contentAnimation, value: lit)
            .simultaneousGesture(
                DragGesture(minimumDistance: 2)
                    .onChanged { drag in
                        guard isEnabled, !reduceMotion else { return }
                        withAnimation(.spring(response: 0.18, dampingFraction: 1)) {
                            pull = CGSize(
                                width: LiquidDrop.band(drag.translation.width),
                                height: LiquidDrop.band(drag.translation.height))
                        }
                    }
                    .onEnded { _ in
                        withAnimation(.spring(response: 0.5, dampingFraction: 0.58)) { pull = .zero }
                    })
        }
    }
}

/// Линза выбранной вкладки: переезжает и по дороге вытягивается по ходу.
struct LiquidLens: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var stretched = false

    var body: some View {
        Capsule()
            .fill(Theme.surfaceHover)
            .overlay(Capsule().strokeBorder(.white.opacity(0.35), lineWidth: 1))
            .scaleEffect(x: stretched ? 0.82 : 1, y: stretched ? 1.35 : 1)
            // Линза в новом месте появляется заново: тянется и отпускает.
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(.spring(response: 0.18, dampingFraction: 0.9)) { stretched = true }
                withAnimation(.spring(response: 0.39, dampingFraction: 0.5).delay(0.16)) { stretched = false }
            }
    }
}

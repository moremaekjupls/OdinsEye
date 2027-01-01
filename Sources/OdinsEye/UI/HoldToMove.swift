import SwiftUI

/// Кнопка колонки: короткое нажатие жмёт, удержание поднимает её, и она едет за
/// курсором. Всё ведёт один жест: отдельный `DragGesture` поверх кнопки терял
/// нажатия уже от сдвига в 3 pt.
struct HoldToMoveStyle: PrimitiveButtonStyle {
    static let space = "rails"

    var onLift: (CGPoint) -> Void
    var onMove: (CGPoint) -> Void
    /// `nil`, когда жест отменён.
    var onDrop: (CGPoint?) -> Void

    func makeBody(configuration: Configuration) -> some View {
        HoldButton(configuration: configuration, style: self)
    }

    private struct HoldButton: View {
        let configuration: PrimitiveButtonStyleConfiguration
        let style: HoldToMoveStyle
        @Environment(\.accessibilityReduceMotion) private var reduceMotion
        @GestureState private var pressing = false
        @State private var lifted = false
        @State private var location = CGPoint.zero
        @State private var hold: Task<Void, Never>?

        var body: some View {
            configuration.label
                .scaleEffect(pressing && !lifted && !reduceMotion ? 0.92 : 1)
                .opacity(lifted ? 0.25 : 1)
                .animation(Theme.press, value: pressing)
                .accessibilityAddTraits(.isButton)
                .accessibilityAction { configuration.trigger() }
                .gesture(
                    DragGesture(minimumDistance: 0, coordinateSpace: .named(HoldToMoveStyle.space))
                        .updating($pressing) { _, pressing, _ in pressing = true }
                        .onChanged { value in
                            location = value.location
                            if lifted {
                                style.onMove(value.location)
                            } else if hold == nil {
                                hold = Task {
                                    try? await Task.sleep(for: RailLayout.liftAfter)
                                    guard !Task.isCancelled else { return }
                                    lifted = true
                                    Haptics.tick()
                                    style.onLift(location)
                                }
                            }
                        }
                        .onEnded { value in
                            hold?.cancel()
                            hold = nil
                            if lifted {
                                lifted = false
                                style.onDrop(value.location)
                            } else if abs(value.translation.width) < 20, abs(value.translation.height) < 20 {
                                configuration.trigger()
                            }
                        })
                // Жест отменён (панель ушла): `onEnded` не придёт.
                .onChange(of: pressing) { _, now in
                    guard !now else { return }
                    DispatchQueue.main.async {
                        hold?.cancel()
                        hold = nil
                        if lifted {
                            lifted = false
                            style.onDrop(nil)
                        }
                    }
                }
        }
    }
}

import AppKit
import CoreImage
import SwiftUI

/// Фон раскрытой обложки на весь экран: та же обложка, сильно размытая.
///
/// Картинка размывается один раз на смену обложки и дальше стоит неподвижно:
/// живого размытия и своей анимации на блокировке нет. Сверху и снизу фон
/// полупрозрачный, чтобы системные часы и поле пароля оставались видны.
struct LockBackdropView: View {
    @ObservedObject var media: MediaController
    @State private var blurred: NSImage?
    /// Меняется с каждой новой картинкой: старая и новая сменяются кроссфейдом.
    @State private var generation = 0
    @State private var screenWidth: CGFloat = 1470

    var body: some View {
        Color(white: 0.08)
            .overlay {
                ZStack {
                    if let blurred {
                        // Чуть крупнее экрана, как в макете: края размытия не видны.
                        Image(nsImage: blurred).resizable().aspectRatio(contentMode: .fill)
                            .scaleEffect(1.3)
                            .id(generation)
                            .transition(.opacity)
                    }
                }
                .animation(Theme.lockBackdropSwap, value: generation)
            }
            .overlay(Color.black.opacity(LockScreenPolicy.backdropDim))
            .clipped()
            .mask(
                LinearGradient(
                    stops: [
                        // Над часами и паролем фон слабый, между ними плотный.
                        .init(color: .black.opacity(0.4), location: 0),
                        .init(color: .black.opacity(0.4), location: 0.19),
                        .init(color: .black, location: 0.32),
                        .init(color: .black, location: 0.74),
                        .init(color: .black.opacity(0.4), location: 0.88),
                    ],
                    startPoint: .top, endPoint: .bottom))
            .ignoresSafeArea()
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { screenWidth = $0 }
            .onAppear { update(media.artwork) }
            .onChange(of: media.artwork) { _, image in update(image) }
    }

    private func update(_ image: NSImage?) {
        blurred = Self.blur(image, sigma: LockScreenPolicy.backdropSigma(screenWidth: screenWidth))
        generation += 1
    }

    /// Уменьшить до 200 pt и размыть: растянутой на экран картинке больше не нужно.
    static func blur(_ image: NSImage?, sigma: CGFloat) -> NSImage? {
        guard let source = image?.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
        var input = CIImage(cgImage: source)
        let scale = LockScreenPolicy.backdropThumb / max(input.extent.width, input.extent.height)
        input = input.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        let output = input.clampedToExtent()
            .applyingGaussianBlur(sigma: Double(sigma))
            .cropped(to: input.extent)
        guard let result = CIContext().createCGImage(output, from: input.extent) else { return nil }
        return NSImage(cgImage: result, size: input.extent.size)
    }
}

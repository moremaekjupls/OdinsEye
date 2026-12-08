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

    var body: some View {
        Color(white: 0.08)
            .overlay {
                if let blurred {
                    Image(nsImage: blurred).resizable().aspectRatio(contentMode: .fill)
                }
            }
            .overlay(Color.black.opacity(0.25))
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
            .onAppear { blurred = Self.blur(media.artwork) }
            .onChange(of: media.artwork) { _, image in blurred = Self.blur(image) }
    }

    /// Уменьшить до 200 pt и размыть: растянутой на экран картинке больше не нужно.
    static func blur(_ image: NSImage?) -> NSImage? {
        guard let source = image?.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
        var input = CIImage(cgImage: source)
        let scale = 200 / max(input.extent.width, input.extent.height)
        input = input.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        let output = input.clampedToExtent()
            .applyingGaussianBlur(sigma: 14)
            .cropped(to: input.extent)
        guard let result = CIContext().createCGImage(output, from: input.extent) else { return nil }
        return NSImage(cgImage: result, size: input.extent.size)
    }
}

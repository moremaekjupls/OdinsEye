import AppKit
import CoreImage
import SwiftUI

/// Фон раскрытой обложки на весь экран: та же обложка, сильно размытая.
///
/// Картинка размывается один раз на смену обложки и дальше стоит неподвижно:
/// живого размытия и своей анимации на блокировке нет. Фон закрывает экран
/// целиком со своими часами; видна только полоса пароля внизу (Figma 7b).
struct LockBackdropView: View {
    @ObservedObject var media: MediaController
    /// Касание фона мимо обложки сворачивает её и возвращает системный экран.
    var onTap: () -> Void = {}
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
            // Свои замок, дата и часы на месте системных (кадр 7b): фон закрывает
            // весь экран, кроме полосы пароля внизу.
            .overlay { LockClockView() }
            // Фон до самого низа (кадр 7b), внизу своя подпись вместо
            // системного поля пароля.
            .overlay(alignment: .bottom) {
                GeometryReader { geo in
                    let screen = CGRect(origin: .zero, size: geo.size)
                    let k = LockScreenPolicy.frameScale(on: screen)
                    Text(LocalizedStringKey(LockScreenPolicy.passwordHintKey))
                        .font(.system(size: 12 * k, weight: .regular))
                        .foregroundStyle(.white.opacity(0.6))
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                        .padding(.bottom, LockScreenPolicy.passwordHintBottom(on: screen))
                }
            }
            .contentShape(Rectangle())
            .onTapGesture { onTap() }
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

/// Значок замка, дата и часы кадра 7b: замок 18 pt сверху на 22, дата 18
/// medium 85 %, часы 84 semibold 90 % (отступы по высоте экрана).
private struct LockClockView: View {
    var body: some View {
        GeometryReader { geo in
            let clock = LockScreenPolicy.clock(on: CGRect(origin: .zero, size: geo.size))
            TimelineView(.everyMinute) { context in
                ZStack(alignment: .top) {
                    Image(systemName: "lock.fill")
                        .font(.system(size: 13 * clock.scale, weight: .semibold))
                        .frame(width: 18 * clock.scale, height: 18 * clock.scale)
                        .foregroundStyle(.white.opacity(0.85))
                        .offset(y: clock.lockTop)
                    Text(LockScreenPolicy.dateText(context.date, locale: LockScreenPolicy.clockLocale()))
                        .font(.system(size: 18 * clock.scale, weight: .regular))
                        .foregroundStyle(.white.opacity(0.85))
                        .offset(y: clock.dateTop)
                    Text(LockScreenPolicy.timeText(context.date))
                        .font(.system(size: 84 * clock.scale, weight: .semibold))
                        .tracking(-1.68 * clock.scale)
                        .monospacedDigit()
                        .foregroundStyle(.white.opacity(0.92))
                        .offset(y: clock.timeTop)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            }
        }
        .allowsHitTesting(false)
    }
}

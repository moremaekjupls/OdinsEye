import os
import SwiftUI

private let tapLog = Logger(subsystem: "com.moremaekjupls.odinseye", category: "lockscreen")

/// Карточка «сейчас играет» для экрана блокировки в стиле системного плеера
/// Apple: обложка слева, название и исполнитель, значок звука справа, ход
/// песни с временем по краям, крупные кнопки. Единственное окно на блокировке,
/// и оно принимает только нажатия на кнопки.
/// Раскрыта ли обложка. Живёт в `LockScreenPlayer`: окно меняет размер вместе с ней.
@MainActor
final class LockCoverState: ObservableObject {
    @Published var expanded = false
    /// Окно уже выросло под обложку (до анимации и после неё): свёрнутый плеер
    /// внутри такого окна стоит со сдвигом и на экране не прыгает.
    @Published var roomy = false
    /// Просит владельца окна увеличить его сейчас, до начала движения.
    var makeRoom: (() -> Void)?
}

/// Экран блокировки как у плеера на iPhone: компактная стеклянная таблетка с
/// маленькой обложкой слева. Нажатие на неё выдвигает большую обложку сверху,
/// таблетка при этом уходит вниз; ещё одно нажатие убирает обложку.
/// Единственное окно на блокировке, и оно принимает только нажатия на кнопки.
struct LockControlsView: View {
    @ObservedObject var cover: LockCoverState
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ObservedObject var media: MediaController
    @ObservedObject var lyrics: LyricsStore
    @ObservedObject private var config = ConfigStore.shared
    let layout: LockScreenPolicy.Layout

    /// Маленькая и большая обложка один предмет: большая растёт из места маленькой.
    @Namespace private var coverSpace

    private var pill: RoundedRectangle { RoundedRectangle(cornerRadius: 28, style: .continuous) }
    private var coverShape: RoundedRectangle {
        RoundedRectangle(cornerRadius: LockScreenPolicy.coverRadius, style: .continuous)
    }

    /// Пружина без отскока: обложка и таблетка движутся одним жестом и могут
    /// быть перехвачены на середине. Без анимации движения: короткое затухание.
    private var motion: Animation {
        reduceMotion ? .easeOut(duration: 0.18) : Theme.lockCover
    }

    private var showsThumbnail: Bool { layout.showsThumbnail(expanded: cover.expanded) }

    private func toggleCover() {
        guard layout.coverSide > 0 else { return }
        tapLog.notice("tap: cover expanded=\(!cover.expanded, privacy: .public)")
        guard !cover.expanded else {
            withAnimation(motion) { cover.expanded = false }
            return
        }
        cover.roomy = true
        cover.makeRoom?()
        // Два кадра, чтобы выросшее окно нарисовалось в исходном положении.
        let state = cover
        let animation = motion
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.033) {
            MainActor.assumeIsolated { withAnimation(animation) { state.expanded = true } }
        }
    }

    var body: some View {
        VStack(spacing: LockScreenPolicy.gap) {
            if cover.expanded, layout.coverSide > 0 { bigCover }
            player.frame(width: layout.playerWidth(expanded: cover.expanded))
        }
        .padding(.top, topPadding)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    /// В выросшем окне: свёрнутый плеер стоит на своём месте под часами, а над
    /// раскрытой обложкой остаётся поле для её тени.
    private var topPadding: CGFloat {
        guard cover.roomy, layout.coverSide > 0 else { return 0 }
        return cover.expanded ? LockScreenPolicy.coverMargin : layout.topInset
    }

    // MARK: - Обложка

    private var bigCover: some View {
        Button(action: toggleCover) { coverImage }
            .buttonStyle(PressScaleStyle(scale: 0.985))
            // Растёт из маленькой обложки в таблетке. С «Уменьшить движение»
            // общей геометрии нет: обложка просто проявляется.
            .modifier(SharedCover(id: "cover", space: coverSpace, enabled: !reduceMotion))
            .transition(reduceMotion ? .opacity : .identity)
            .accessibilityLabel(localized("Close cover"))
    }

    private var coverImage: some View {
        artworkImage
            .frame(width: layout.coverSide, height: layout.coverSide)
            .clipShape(coverShape)
            .overlay(coverShape.strokeBorder(Color.white.opacity(0.2), lineWidth: 1))
            .shadow(color: .black.opacity(0.4), radius: 18, y: 10)
    }

    @ViewBuilder private var artworkImage: some View {
        if let image = media.artwork {
            Image(nsImage: image).resizable().aspectRatio(contentMode: .fill)
        } else {
            ZStack {
                Color.white.opacity(0.1)
                Image(systemName: "music.note").font(.system(size: 44)).foregroundStyle(.white.opacity(0.4))
            }
        }
    }

    /// Вид из настроек: чёрная таблетка или прозрачное стекло.
    @ViewBuilder private func lockSurface<S: Shape>(_ shape: S) -> some View {
        if config.glass {
            GlassSurface(shape: shape, tint: config.lockGlassTint)
        } else {
            shape.fill(Color.black)
        }
    }

    // MARK: - Плеер

    private var player: some View {
        // Позиция читается по таймеру из «живых» часов плеера: у приложения без
        // окон тики самого плеера опаздывают.
        TimelineView(.periodic(from: .now, by: 0.5)) { _ in
            let position = media.livePosition()
            VStack(spacing: 8) {
                header(position)
                progress(position)
                buttons
            }
            .padding(.horizontal, 20)
            .padding(.top, 14)
            .padding(.bottom, 8)
            .frame(maxWidth: .infinity)
            .frame(height: layout.playerHeight)
            .glassLegible(config.glass && GlassSupport.available)
            .background(lockSurface(pill))
            .foregroundStyle(.white)
            // Без тени: окно таблетки ровно по её ширине, и тень обрезалась
            // его краем в бледную прямоугольную кайму, заметную на светлых
            // обоях. Край таблетке даёт системное стекло.
        }
    }

    private func header(_ position: TimeInterval) -> some View {
        HStack(alignment: .center, spacing: 12) {
            // В раскрытом виде маленькой обложки нет: она стала большой сверху.
            if showsThumbnail { thumbnail }
            ZStack(alignment: .leading) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(media.track?.title ?? "")
                        .font(.system(size: 15, weight: .semibold))
                        .tracking(-0.1)
                        .lineLimit(1)
                    // Исполнитель, а когда у песни есть текст, поверх него строка текста:
                    // она занимает то же место, так что таблетка не прыгает.
                    Text(subtitle(position))
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.white.opacity(0.55))
                        .lineLimit(1)
                }
                .id(media.track?.key)
                .transition(.glassContent(reduceMotion: reduceMotion))
            }
            // Только смена песни: тики часов раз в полсекунды анимацию не трогают.
            .animation(Theme.artworkAnimation, value: media.track?.key)
            Spacer(minLength: 0)
            Image(systemName: "waveform")
                .font(.system(size: 16, weight: .regular))
                .foregroundStyle(.white.opacity(media.isPlaying ? 0.5 : 0.25))
                .symbolEffect(.variableColor.iterative, isActive: media.isPlaying)
        }
    }

    private var thumbnail: some View {
        Button(action: toggleCover) {
            artworkImage
                .frame(width: 46, height: 46)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.white.opacity(0.14), lineWidth: 0.5))
        }
        .buttonStyle(PressScaleStyle(scale: 0.94))
        .modifier(SharedCover(id: "cover", space: coverSpace, enabled: !reduceMotion))
        .transition(reduceMotion ? .opacity : .identity)
        .accessibilityLabel(localized("Show full cover"))
    }

    private func subtitle(_ position: TimeInterval) -> String {
        if let line = lyrics.visible(at: position).current, !line.isEmpty { return line }
        return media.track?.artist ?? ""
    }

    // MARK: - Ход: время по краям, полоса между ними

    private func progress(_ position: TimeInterval) -> some View {
        let fraction = media.duration > 0 ? min(max(position / media.duration, 0), 1) : 0
        return HStack(spacing: 10) {
            Text(formatTime(position)).frame(width: 36, alignment: .leading)
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(.white.opacity(0.2))
                    Capsule().fill(.white.opacity(0.62)).frame(width: geo.size.width * fraction)
                }
            }
            .frame(height: 4)
            Text("-" + formatTime(max(media.duration - position, 0))).frame(width: 40, alignment: .trailing)
        }
        .font(.system(size: 11, weight: .medium).monospacedDigit())
        .foregroundStyle(.white.opacity(0.5))
    }

    // MARK: - Кнопки

    private var buttons: some View {
        HStack(spacing: 0) {
            // Левая и правая ячейки одной ширины: воспроизведение всегда по центру.
            Color.clear.frame(maxWidth: .infinity)
            HStack(spacing: 34) {
                Button { tapLog.notice("tap: previous"); media.previous() } label: {
                    Image(systemName: "backward.fill").font(.system(size: 21))
                }
                .disabled(!media.canSkip)
                .opacity(media.canSkip ? 1 : 0.35)
                Button { tapLog.notice("tap: playpause"); media.togglePlayPause() } label: {
                    Image(systemName: media.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 28))
                        .contentTransition(.symbolEffect(.replace.downUp, options: .speed(2)))
                }
                Button { tapLog.notice("tap: next"); media.next() } label: {
                    Image(systemName: "forward.fill").font(.system(size: 21))
                }
                .disabled(!media.canSkip)
                .opacity(media.canSkip ? 1 : 0.35)
            }
            ZStack(alignment: .trailing) {
                Color.clear
                // Сердце есть только у Apple Music; без него ячейка пуста.
                if media.canFavorite {
                    Button { tapLog.notice("tap: heart"); media.toggleFavorite() } label: {
                        Image(systemName: media.isFavorite ? "heart.fill" : "heart")
                            .font(.system(size: 17))
                            .foregroundStyle(media.isFavorite ? Color.pink : Color.white.opacity(0.55))
                    }
                }
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(LockButtonStyle())
        .frame(height: 36)
    }
}

/// Общая геометрия маленькой и большой обложки. Выключается с «Уменьшить движение».
private struct SharedCover: ViewModifier {
    let id: String
    let space: Namespace.ID
    let enabled: Bool
    func body(content: Content) -> some View {
        if enabled {
            content.matchedGeometryEffect(id: id, in: space)
        } else {
            content
        }
    }
}

/// Нажатие отвечает сразу, на касании: лёгкое сжатие и затемнение. Подсветки
/// по наведению нет: на блокировке курсор ничего не обещает.
private struct LockButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .frame(minWidth: 40, minHeight: 40)
            .contentShape(Rectangle())
            .scaleEffect(configuration.isPressed ? 0.9 : 1)
            .opacity(configuration.isPressed ? 0.6 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

/// Сжатие на касании, сразу: отклик не ждёт отпускания.
private struct PressScaleStyle: ButtonStyle {
    let scale: CGFloat
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .contentShape(Rectangle())
            .scaleEffect(configuration.isPressed ? scale : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

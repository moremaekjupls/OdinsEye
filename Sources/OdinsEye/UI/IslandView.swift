import AVKit
import CoreAudio
import SwiftUI

/// Остров-плеер, первый уровень открытой чёлки (Figma 4a, вариант B, 320×170).
/// Три яруса под вырезом: обложка с названием и волной; ход песни со временем;
/// кнопки по центру и вывод звука справа. Нажатие по острову мимо кнопок
/// раскрывает панель с вкладками.
struct IslandView: View {
    @ObservedObject var media: MediaController
    /// Раскрыть до панели: клик по острову, шеврон.
    let expand: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var scrubbing: Double?
    @State private var scrubHover = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
                .padding(.top, 4)
            scrubber
                .padding(.top, 12)
            transport
                .padding(.top, 8)
        }
        .padding(.horizontal, 16)
        .frame(width: IslandPolicy.islandSize.width, alignment: .topLeading)
        .frame(maxHeight: .infinity, alignment: .top)
        // Нажатие мимо кнопок: кнопки и полоса хода забирают свои нажатия сами.
        .contentShape(Rectangle())
        .onTapGesture { expand() }
        .accessibilityAction(named: Text("Expand")) { expand() }
    }

    // MARK: - Обложка, название, волна

    private var header: some View {
        HStack(alignment: .top, spacing: 12) {
            cover
            VStack(alignment: .leading, spacing: 2) {
                Text(media.track?.title ?? "")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Theme.primary)
                Text(subtitle)
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.secondary)
            }
            .lineLimit(1)
            .padding(.top, 8)
            .id(media.track?.key)
            .transition(.glassContent(reduceMotion: reduceMotion))
            Spacer(minLength: 8)
            IslandWave(isPlaying: media.isPlaying)
                .padding(.top, 16)
        }
        .animation(Theme.artworkAnimation, value: media.track?.key)
    }

    private var subtitle: String {
        guard let track = media.track else { return "" }
        return track.album.isEmpty ? track.artist : "\(track.artist) — \(track.album)"
    }

    private var cover: some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        return ZStack {
            if let image = media.artwork {
                Image(nsImage: image).resizable().aspectRatio(contentMode: .fill)
            } else {
                Theme.surface
                Image(systemName: "music.note").font(.system(size: 18)).foregroundStyle(Theme.tertiary)
            }
        }
        .frame(width: 52, height: 52)
        .clipShape(shape)
        .overlay(shape.strokeBorder(Theme.hairline, lineWidth: 0.5))
    }

    // MARK: - Ход песни

    private var progress: Double {
        if let scrubbing { return scrubbing }
        guard media.duration > 0 else { return 0 }
        return min(max(media.position / media.duration, 0), 1)
    }

    private var scrubber: some View {
        HStack(spacing: 10) {
            Text(formatTime(progress * media.duration))
                .frame(width: 30, alignment: .leading)
            GeometryReader { geo in
                let width = geo.size.width
                let height: CGFloat = scrubHover || scrubbing != nil ? 6 : 3
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.surfaceHover).frame(height: height)
                    Capsule().fill(Color.white.opacity(0.9)).frame(width: width * progress, height: height)
                }
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
                .onHover { scrubHover = $0 }
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            guard width > 0 else { return }
                            scrubbing = min(max(value.location.x / width, 0), 1)
                        }
                        .onEnded { value in
                            guard width > 0 else { return }
                            media.seek(to: media.duration * min(max(value.location.x / width, 0), 1))
                            scrubbing = nil
                        })
                .animation(Theme.contentAnimation, value: height)
            }
            .frame(height: 14)
            Text("-" + formatTime(max(media.duration - progress * media.duration, 0)))
                .frame(width: 36, alignment: .trailing)
        }
        .font(.panelMini.monospacedDigit())
        .foregroundStyle(Theme.tertiary)
    }

    // MARK: - Кнопки

    private var transport: some View {
        ZStack {
            HStack(spacing: 24) {
                Button { media.previous() } label: { Image(systemName: "backward.fill") }
                    .buttonStyle(NotchButtonStyle(size: 30))
                    .disabled(!media.canSkip)
                    .opacity(media.canSkip ? 1 : 0.35)
                    // Выключенная кнопка не должна пропускать клик в остров.
                    .contentShape(Circle())
                    .onTapGesture {}
                Button { media.togglePlayPause() } label: {
                    Image(systemName: media.isPlaying ? "pause.fill" : "play.fill")
                        .contentTransition(.symbolEffect(.replace))
                }
                .buttonStyle(NotchButtonStyle(size: 40, prominent: true))
                Button { media.next() } label: { Image(systemName: "forward.fill") }
                    .buttonStyle(NotchButtonStyle(size: 30))
                    .disabled(!media.canSkip)
                    .opacity(media.canSkip ? 1 : 0.35)
                    // Выключенная кнопка не должна пропускать клик в остров.
                    .contentShape(Circle())
                    .onTapGesture {}
            }
            HStack {
                // Шеврон слева, зеркально выводу звука справа: подсказка, что
                // остров раскрывается. Главный путь всё равно клик по острову.
                ChevronButton(action: expand)
                Spacer()
                OutputRouteButton()
            }
        }
        .frame(height: 40)
    }
}

/// Раскрыть остров до панели: значок 12 pt в зоне нажатия 28 pt, как у вывода звука.
private struct ChevronButton: View {
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: "chevron.down")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(hovering ? Theme.secondary : Theme.tertiary)
                .frame(width: 28, height: 28)
                .contentShape(Rectangle())
        }
        .buttonStyle(LiquidButtonStyle(size: 28))
        .onHover { hovering = $0 }
        .help(localized("Expand"))
        .accessibilityLabel(localized("Expand"))
    }
}

/// Волна справа от названия. Пока не живой уровень звука: столбики ходят, пока
/// играет, и опадают на паузе. С «Уменьшить движение» стоят.
struct IslandWave: View {
    var isPlaying: Bool
    var color: Color = Theme.primary
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var up = false

    private let low: [CGFloat] = [5, 9, 6, 11, 4]
    private let high: [CGFloat] = [12, 6, 16, 8, 13]
    private var moving: Bool { isPlaying && !reduceMotion }

    var body: some View {
        HStack(alignment: .center, spacing: 2) {
            ForEach(0..<5, id: \.self) { i in
                Capsule()
                    .fill(color.opacity(isPlaying ? 1 : 0.5))
                    .frame(width: 2, height: isPlaying ? (up ? high[i] : low[i]) : 3)
                    .animation(
                        moving
                            ? .easeInOut(duration: 0.38 + Double(i % 3) * 0.07).repeatForever(autoreverses: true)
                                .delay(Double(i) * 0.06)
                            : .easeOut(duration: 0.2),
                        value: up)
                    .animation(.easeOut(duration: 0.2), value: isPlaying)
            }
        }
        .frame(width: 20, height: 16)
        .onAppear { up = moving }
        .onChange(of: moving) { _, value in up = value }
        .accessibilityHidden(true)
    }
}

/// Вывод звука: значок текущего устройства (ноутбук, наушники, AirPlay), по
/// нажатию системное меню выбора (`AVRoutePickerView`, публичный API).
/// Само меню рисует система; значок наш, поверх него прозрачный выбор.
struct OutputRouteButton: View {
    @State private var symbol = OutputDevice.currentSymbol()
    @State private var hovering = false

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(hovering ? Theme.secondary : Theme.tertiary)
            .frame(width: 28, height: 28)
            .overlay(RoutePicker().opacity(0.02))
            .onHover { hovering = $0 }
            .onReceive(Timer.publish(every: 2, on: .main, in: .common).autoconnect()) { _ in
                symbol = OutputDevice.currentSymbol()
            }
            .help(OutputDevice.currentName() ?? "")
    }
}

private struct RoutePicker: NSViewRepresentable {
    func makeNSView(context: Context) -> AVRoutePickerView {
        let view = AVRoutePickerView()
        view.isRoutePickerButtonBordered = false
        return view
    }
    func updateNSView(_ nsView: AVRoutePickerView, context: Context) {}
}

/// Текущее устройство вывода из Core Audio: имя и значок по способу подключения.
enum OutputDevice {
    private static func defaultDevice() -> AudioDeviceID? {
        var id = AudioDeviceID(0)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        let status = AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &id)
        return status == noErr && id != 0 ? id : nil
    }

    static func currentName() -> String? {
        guard let id = defaultDevice() else { return nil }
        var name: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioObjectPropertyName, mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain)
        guard AudioObjectGetPropertyData(id, &address, 0, nil, &size, &name) == noErr, let name else { return nil }
        return name.takeRetainedValue() as String
    }

    static func currentSymbol() -> String {
        guard let id = defaultDevice() else { return "speaker.wave.2" }
        var transport = UInt32(0)
        var size = UInt32(MemoryLayout<UInt32>.size)
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyTransportType, mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain)
        AudioObjectGetPropertyData(id, &address, 0, nil, &size, &transport)
        switch transport {
        case kAudioDeviceTransportTypeBuiltIn: return "laptopcomputer"
        case kAudioDeviceTransportTypeBluetooth, kAudioDeviceTransportTypeBluetoothLE: return "headphones"
        case kAudioDeviceTransportTypeAirPlay: return "airplayaudio"
        case kAudioDeviceTransportTypeDisplayPort, kAudioDeviceTransportTypeHDMI: return "tv"
        default: return "hifispeaker"
        }
    }
}

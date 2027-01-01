import Combine
import CoreGraphics
import Foundation

/// Ушки у выреза при музыке (Figma кадр 2, вариант 1А): слева обложка 20 pt,
/// справа волна, по 36 pt с каждой стороны. Чистые правила.
enum MusicEarsPolicy {
    static let earWidth: CGFloat = 36
    /// Сколько ушки держатся после паузы.
    static let foldAfter: TimeInterval = 4

    static func shows(hasTrack: Bool, isPlaying: Bool, pausedFor: TimeInterval, agentWaiting: Bool) -> Bool {
        guard hasTrack, !agentWaiting else { return false }
        return isPlaying || pausedFor < foldAfter
    }

    static func collapsedSize(notch: CGSize, ears: Bool) -> CGSize {
        ears ? CGSize(width: notch.width + 2 * earWidth, height: notch.height) : notch
    }
}

/// Что стоит в ушках. Зарядка важнее таймера, таймер важнее музыки и берёт
/// её обложку.
enum EarContent: Equatable {
    case charge(ChargeEvent)
    case timer(cover: Bool)
    case music

    static func resolve(charge: ChargeEvent?, timer: Bool, music: Bool) -> EarContent? {
        if let charge { return .charge(charge) }
        if timer { return .timer(cover: music) }
        return music ? .music : nil
    }

    var width: CGFloat { self == .music ? MusicEarsPolicy.earWidth : ChargePolicy.earWidth }
}

/// Следит за плеером и агентами и решает, стоят ли ушки. Пока стоят, Peeky
/// уступает им место.
@MainActor
final class MusicEars: ObservableObject {
    /// Стоят ли музыкальные ушки.
    @Published private(set) var isShown = false
    /// Что в ушках на самом деле: по нему ширина, вид и место наведения.
    @Published private(set) var content: EarContent?

    private let media: MediaController
    private let agents: AgentSessionStore
    private let avatar: AvatarModel
    /// Пока в ушках зарядка, Peeky тоже уступает.
    private let charge: ChargeEars
    private let timer: CountdownTimer
    private var pausedAt: Date?
    private var foldTask: Task<Void, Never>?
    private var cancellables = Set<AnyCancellable>()

    init(media: MediaController, agents: AgentSessionStore, avatar: AvatarModel, charge: ChargeEars, timer: CountdownTimer) {
        self.timer = timer
        self.charge = charge
        self.media = media
        self.agents = agents
        self.avatar = avatar
        // `@Published` сообщает до записи: пересчёт на следующем обороте.
        Publishers.Merge5(
            timer.$phase.map { _ in () },
            charge.$current.map { _ in () },
            media.$isPlaying.map { _ in () },
            media.$track.map { _ in () },
            agents.$pending.map { _ in () }
        )
        .receive(on: DispatchQueue.main)
        .sink { [weak self] in MainActor.assumeIsolated { self?.refresh() } }
        .store(in: &cancellables)
    }

    private func refresh() {
        if media.isPlaying {
            pausedAt = nil
        } else if pausedAt == nil {
            pausedAt = isShown ? Date() : .distantPast
        }
        let pausedFor = pausedAt.map { Date().timeIntervalSince($0) } ?? 0
        let next = MusicEarsPolicy.shows(
            hasTrack: media.track != nil, isPlaying: media.isPlaying, pausedFor: pausedFor,
            agentWaiting: agents.hasPending)
        if next != isShown { isShown = next }
        let shown = EarContent.resolve(
            charge: charge.current, timer: timer.isRunning && !agents.hasPending, music: next)
        if shown != content { content = shown }
        avatar.setYielding(shown != nil)

        foldTask?.cancel()
        if next, !media.isPlaying {
            let wait = max(MusicEarsPolicy.foldAfter - pausedFor, 0)
            foldTask = Task { [weak self] in
                try? await Task.sleep(for: .seconds(wait))
                guard !Task.isCancelled else { return }
                self?.refresh()
            }
        }
    }
}

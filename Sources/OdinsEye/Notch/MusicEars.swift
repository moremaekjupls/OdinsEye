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

/// Следит за плеером и агентами и решает, стоят ли ушки. Пока стоят, Peeky
/// уступает им место.
@MainActor
final class MusicEars: ObservableObject {
    @Published private(set) var isShown = false

    private let media: MediaController
    private let agents: AgentSessionStore
    private let avatar: AvatarModel
    private var pausedAt: Date?
    private var foldTask: Task<Void, Never>?
    private var cancellables = Set<AnyCancellable>()

    init(media: MediaController, agents: AgentSessionStore, avatar: AvatarModel) {
        self.media = media
        self.agents = agents
        self.avatar = avatar
        // `@Published` сообщает до записи: пересчёт на следующем обороте.
        Publishers.Merge3(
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
        avatar.setYielding(next)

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

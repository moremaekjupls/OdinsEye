import Foundation

/// Когда поставить музыку на паузу: играл Spotify или Apple Music, а системный
/// «сейчас играет» перешёл к другому приложению и там зазвучало. Сама музыка не
/// продолжается. Чистое правило.
struct PauseForOtherSources {
    /// Плеер, который играл по последнему отчёту о нём.
    private var playing: PlayerApp?
    private var pausedAt: Date?

    /// Отчёты бывают вразнобой: не чаще этого.
    static let gap: TimeInterval = 2

    mutating func playerToPause(bundle: String?, pid: Int?, playing isPlaying: Bool, now: Date) -> PlayerApp? {
        guard bundle != nil || pid != nil else { return nil }
        if let player = PlayerApp.allCases.first(where: { $0.bundleID == bundle }) {
            playing = isPlaying ? player : nil
            return nil
        }
        // Чужой источник, который ещё не играет (видео грузится), ничего не меняет.
        guard isPlaying, let player = playing else { return nil }
        if let pausedAt, now.timeIntervalSince(pausedAt) < Self.gap { return nil }
        playing = nil
        pausedAt = now
        return player
    }
}

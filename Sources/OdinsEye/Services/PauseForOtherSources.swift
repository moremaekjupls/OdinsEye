import Foundation

/// Когда поставить музыку на паузу: играл Spotify или Apple Music, а системный
/// «сейчас играет» перешёл к другому приложению и там зазвучало. Сама музыка не
/// продолжается. Чистое правило.
struct PauseForOtherSources {
    /// Плеер, который играл по последнему отчёту о нём.
    private var playing: PlayerApp?
    private var pausedAt: Date?
    /// Чужой источник, который зазвучал и ждёт второго отчёта.
    private var candidate: (source: String, since: Date)?
    var awaitsConfirmation: Bool { candidate != nil }

    /// `helper.m` спрашивает номер процесса отдельно от состояния, так что один
    /// отчёт бывает смесью двух приложений: верим повтору не раньше этого.
    static let confirmAfter: TimeInterval = 0.5

    /// Отчёты бывают вразнобой: не чаще этого.
    static let gap: TimeInterval = 2

    mutating func playerToPause(bundle: String?, pid: Int?, playing isPlaying: Bool, now: Date) -> PlayerApp? {
        guard bundle != nil || pid != nil else { return nil }
        if let player = PlayerApp.allCases.first(where: { $0.bundleID == bundle }) {
            playing = isPlaying ? player : nil
            candidate = nil
            return nil
        }
        // Чужой источник, который не играет (видео грузится), плеер не забывает.
        guard isPlaying, let player = playing else {
            candidate = nil
            return nil
        }
        let source = bundle ?? "pid \(pid ?? 0)"
        guard let first = candidate, first.source == source else {
            candidate = (source, now)
            return nil
        }
        guard now.timeIntervalSince(first.since) >= Self.confirmAfter else { return nil }
        candidate = nil
        if let pausedAt, now.timeIntervalSince(pausedAt) < Self.gap { return nil }
        playing = nil
        pausedAt = now
        return player
    }
}

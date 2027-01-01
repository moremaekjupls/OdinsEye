import Foundation
import Testing
@testable import OdinsEye

/// Пауза музыки, когда зазвучало другое: только Spotify и Apple Music, только
/// явная пауза и только если плеер перед этим играл.
@Suite struct PauseForVideoTests {
    private let spotify = PlayerApp.spotify.bundleID
    private let music = PlayerApp.music.bundleID
    private let browser = "com.google.Chrome"

    private struct Report {
        var bundle: String?
        var pid: Int? = 1
        var playing = true
        var after: TimeInterval = 10
    }

    private func paused(_ reports: [Report]) -> [PlayerApp] {
        var rule = PauseForOtherSources()
        var now = Date(timeIntervalSince1970: 1_000_000)
        return reports.compactMap { report in
            now += report.after
            return rule.playerToPause(bundle: report.bundle, pid: report.pid, playing: report.playing, now: now)
        }
    }

    @Test func aVideoPausesThePlayingPlayer() {
        #expect(paused([Report(bundle: spotify), Report(bundle: browser, pid: 2)]) == [.spotify])
        #expect(paused([Report(bundle: music), Report(bundle: "com.apple.TV", pid: 2)]) == [.music])
        // Браузер отдаёт вспомогательный процесс без bundle id: номер процесса есть.
        #expect(paused([Report(bundle: spotify), Report(bundle: nil, pid: 2)]) == [.spotify])
    }

    @Test func nothingElsePauses() {
        // Плеер уже стоял.
        #expect(paused([Report(bundle: spotify, playing: false), Report(bundle: browser)]) == [])
        // Видео открыто, но не играет.
        #expect(paused([Report(bundle: spotify), Report(bundle: browser, playing: false)]) == [])
        // Другой плеер, смена трека, музыка после видео, первый отчёт.
        #expect(paused([Report(bundle: spotify), Report(bundle: music)]) == [])
        #expect(paused([Report(bundle: spotify), Report(bundle: spotify)]) == [])
        #expect(paused([Report(bundle: browser), Report(bundle: spotify)]) == [])
        #expect(paused([Report(bundle: browser)]) == [])
        // Источник неизвестен совсем.
        #expect(paused([Report(bundle: spotify), Report(bundle: nil, pid: nil)]) == [])
    }

    /// Видео сначала появляется стоящим, потом играет.
    @Test func aLoadingVideoStillPauses() {
        #expect(paused([
            Report(bundle: spotify), Report(bundle: browser, playing: false), Report(bundle: browser),
        ]) == [.spotify])
    }

    /// Отчёты прыгают туда-сюда: не чаще раза в 2 с.
    @Test func bouncingReportsPauseOnce() {
        #expect(paused([
            Report(bundle: spotify), Report(bundle: browser, after: 0.1),
            Report(bundle: spotify, after: 0.1), Report(bundle: browser, after: 0.1),
        ]) == [.spotify])
    }

    /// Правило подключено к плееру и слушается переключателя.
    @MainActor @Test func theControllerAsksThePlayerToPause() {
        func run(enabled: Bool) -> [PlayerApp] {
            let media = MediaController()
            var asked: [PlayerApp] = []
            media.pausePlayer = { asked.append($0) }
            media.pausesForOtherSources = enabled
            for (bundle, pid) in [(spotify, 1), (browser, 2)] {
                var snapshot = NowPlayingFeed.Snapshot()
                snapshot.title = "t\(pid)"
                snapshot.isPlaying = true
                snapshot.sourceBundle = bundle
                snapshot.sourcePID = pid
                media.apply(snapshot)
            }
            return asked
        }
        #expect(run(enabled: true) == [.spotify])
        #expect(run(enabled: false) == [])
    }
}

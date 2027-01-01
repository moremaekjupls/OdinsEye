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

    /// Чужой источник считается только со второго отчёта: см. `helper.m`.
    private func video(_ bundle: String?, pid: Int? = 2) -> [Report] {
        [Report(bundle: bundle, pid: pid), Report(bundle: bundle, pid: pid, after: 0.6)]
    }

    @Test func aVideoPausesThePlayingPlayer() {
        #expect(paused([Report(bundle: spotify)] + video(browser)) == [.spotify])
        #expect(paused([Report(bundle: music)] + video("com.apple.TV")) == [.music])
        // Браузер отдаёт вспомогательный процесс без bundle id: номер процесса есть.
        #expect(paused([Report(bundle: spotify)] + video(nil)) == [.spotify])
    }

    /// Номер процесса в отчёте запрашивается отдельно от состояния и бывает на
    /// шаг впереди или позади: открытая, но стоящая страница не глушит музыку.
    @Test func oneMixedReportDoesNotPause() {
        #expect(paused([
            Report(bundle: spotify), Report(bundle: browser, pid: 2),
            Report(bundle: browser, pid: 2, playing: false, after: 0.6),
        ]) == [])
        #expect(paused([
            Report(bundle: spotify), Report(bundle: browser, pid: 2),
            Report(bundle: spotify, after: 0.6), Report(bundle: spotify, after: 0.6),
        ]) == [])
        // Два отчёта подряд в одно мгновение подтверждением не считаются.
        #expect(paused([
            Report(bundle: spotify), Report(bundle: browser), Report(bundle: browser, after: 0.1),
        ]) == [])
    }

    @Test func nothingElsePauses() {
        // Плеер уже стоял.
        #expect(paused([Report(bundle: spotify, playing: false)] + video(browser)) == [])
        // Видео открыто, но не играет.
        #expect(paused([Report(bundle: spotify), Report(bundle: browser, playing: false),
                        Report(bundle: browser, playing: false)]) == [])
        // Другой плеер, смена трека, музыка после видео, видео без музыки.
        #expect(paused([Report(bundle: spotify), Report(bundle: music), Report(bundle: music)]) == [])
        #expect(paused([Report(bundle: spotify), Report(bundle: spotify)]) == [])
        #expect(paused(video(browser) + [Report(bundle: spotify)]) == [])
        // Источник неизвестен совсем.
        #expect(paused([Report(bundle: spotify)] + video(nil, pid: nil)) == [])
    }

    /// Видео сначала появляется стоящим, потом играет.
    @Test func aLoadingVideoStillPauses() {
        #expect(paused(
            [Report(bundle: spotify), Report(bundle: browser, pid: 2, playing: false)] + video(browser)
        ) == [.spotify])
    }

    /// Плеер ещё не успел встать и отчитался «играет»: не чаще раза в 2 с.
    @Test func aStaleReportAfterThePauseDoesNotRepeatIt() {
        #expect(paused(
            [Report(bundle: spotify)] + video(browser)
                + [Report(bundle: spotify, after: 0.1), Report(bundle: browser, pid: 2, after: 0.1),
                   Report(bundle: browser, pid: 2, after: 0.6)]
        ) == [.spotify])
    }
    /// Правило подключено к плееру и слушается переключателя.
    @MainActor @Test func theControllerAsksThePlayerToPause() {
        func run(enabled: Bool) -> [PlayerApp] {
            let media = MediaController()
            var asked: [PlayerApp] = []
            media.pausePlayer = { asked.append($0) }
            media.pausesForOtherSources = enabled
            var now = Date(timeIntervalSince1970: 1_000_000)
            for (bundle, pid) in [(spotify, 1), (browser, 2), (browser, 2)] {
                now += 1
                var snapshot = NowPlayingFeed.Snapshot()
                snapshot.title = "t\(pid)"
                snapshot.isPlaying = true
                snapshot.sourceBundle = bundle
                snapshot.sourcePID = pid
                media.apply(snapshot, now: now)
            }
            return asked
        }
        #expect(run(enabled: true) == [.spotify])
        #expect(run(enabled: false) == [])
    }
}

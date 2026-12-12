import CoreGraphics
import Foundation
import Testing
@testable import OdinsEye

/// Ушки у выреза при музыке (Figma кадр 2, вариант 1А, утверждён 12.12):
/// слева обложка, справа волна, по 36 pt. Пока они есть, Peeky и точки
/// сессий уходят; запрос агента важнее музыки.
@Suite struct MusicEarsTests {
    private func shows(track: Bool = true, playing: Bool, pausedFor: TimeInterval = 0, waiting: Bool = false) -> Bool {
        MusicEarsPolicy.shows(hasTrack: track, isPlaying: playing, pausedFor: pausedFor, agentWaiting: waiting)
    }

    @Test func playingShowsTheEars() {
        #expect(shows(playing: true))
        #expect(!shows(track: false, playing: false))
    }

    /// На паузе ушки держатся 4 с и складываются.
    @Test func pauseFoldsAfterFourSeconds() {
        #expect(shows(playing: false, pausedFor: 1))
        #expect(shows(playing: false, pausedFor: 3.9))
        #expect(!shows(playing: false, pausedFor: 4))
        #expect(!shows(playing: false, pausedFor: 60))
    }

    @Test func aWaitingAgentOutranksMusic() {
        #expect(!shows(playing: true, waiting: true))
    }

    @Test func earsWidth() {
        let notch = CGSize(width: 185, height: 32)
        #expect(MusicEarsPolicy.collapsedSize(notch: notch, ears: true) == CGSize(width: 185 + 72, height: 32))
        #expect(MusicEarsPolicy.collapsedSize(notch: notch, ears: false) == notch)
    }

    /// Пока ушки заняты музыкой, Peeky уходит, и возвращается, когда они свободны.
    @MainActor @Test func peekyYieldsToMusic() {
        let store = AgentSessionStore(socketURL: URL(fileURLWithPath: "/tmp/odinseye-test-unused.sock"))
        let model = AvatarModel(store: store, poses: AvatarTests.poses, enabled: true)
        store.apply(AgentEvent(name: "PreToolUse", sessionID: "a", cwd: "/x/p", toolName: "Bash"))
        #expect(model.isPresent)
        model.setYielding(true)
        #expect(!model.isPresent && !model.isShown)
        model.setYielding(false)
        #expect(model.isPresent)
    }
}

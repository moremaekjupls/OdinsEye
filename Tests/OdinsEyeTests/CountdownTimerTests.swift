import CoreGraphics
import Foundation
import Testing
@testable import OdinsEye

/// Таймер (вариант В, 01.01): отдельная вкладка, отсчёт в ушках, «Время вышло»
/// до нажатия OK.
@MainActor @Suite struct CountdownTimerTests {
    private final class Clock { var now = Date(timeIntervalSince1970: 1_000); var rings = 0 }

    private func make(_ clock: Clock) -> CountdownTimer {
        CountdownTimer(now: { clock.now }, ring: { clock.rings += 1 })
    }

    @Test func countsByTheEndDateSoSleepDoesNotStopIt() {
        let clock = Clock()
        let timer = make(clock)
        timer.start(minutes: 25)
        #expect(timer.isRunning && timer.remaining == 1500)
        clock.now += 600
        timer.check()
        #expect(timer.isRunning && timer.remaining == 900)
        clock.now += 3600
        timer.check()
        #expect(timer.phase == .done && clock.rings == 1)
    }

    /// Часы перевели назад: срок по сну вышел, а по часам ещё нет. Таймер
    /// должен дождаться, а не застыть на 0:00.
    @Test func aClockSetBackDoesNotStallTheTimer() async {
        let clock = Clock()
        let timer = make(clock)
        timer.start(seconds: 0.05)
        try? await Task.sleep(for: .milliseconds(200))
        #expect(timer.isRunning)
        clock.now += 1
        for _ in 0..<100 where !timer.isDone { try? await Task.sleep(for: .milliseconds(20)) }
        #expect(timer.isDone)
    }

    @Test func doneStaysUntilAcknowledged() {
        let clock = Clock()
        let timer = make(clock)
        timer.start(minutes: 1)
        clock.now += 61
        timer.check()
        timer.check()
        #expect(timer.phase == .done && clock.rings == 1)
        timer.acknowledge()
        #expect(timer.phase == .idle)
    }

    @Test func cancelStops() {
        let clock = Clock()
        let timer = make(clock)
        timer.start(minutes: 5)
        timer.cancel()
        clock.now += 600
        timer.check()
        #expect(timer.phase == .idle && clock.rings == 0)
    }

    @Test func labels() {
        #expect(CountdownTimer.label(0) == "0:00")
        #expect(CountdownTimer.label(9) == "0:09")
        #expect(CountdownTimer.label(18 * 60 + 4) == "18:04")
        #expect(CountdownTimer.label(3600 + 2 * 60) == "1:02:00")
    }

    /// Зарядка важнее таймера, таймер важнее музыки и берёт её обложку.
    @Test func whatTheEarsShow() {
        #expect(EarContent.resolve(charge: .low(10), timer: true, music: true) == .charge(.low(10)))
        #expect(EarContent.resolve(charge: nil, timer: true, music: true) == .timer(cover: true))
        #expect(EarContent.resolve(charge: nil, timer: true, music: false) == .timer(cover: false))
        #expect(EarContent.resolve(charge: nil, timer: false, music: true) == .music)
        #expect(EarContent.resolve(charge: nil, timer: false, music: false) == nil)
        #expect(EarContent.timer(cover: true).width == 52)
        #expect(EarContent.music.width == MusicEarsPolicy.earWidth)
    }
}

import CoreGraphics
import Testing
@testable import OdinsEye

/// Ушки зарядки (вариант А, выбран 01.01): значок и проценты по 52 pt на 3 с
/// при подключении и при 20 и 10 %. Запрос агента важнее зарядки, зарядка
/// важнее музыки.
@Suite struct ChargeEarsTests {
    private func event(_ old: (Int, Bool)?, _ new: (Int, Bool)) -> ChargeEvent? {
        ChargePolicy.event(
            from: old.map { PowerReading(percent: $0.0, onAC: $0.1) },
            to: PowerReading(percent: new.0, onAC: new.1))
    }

    @Test func pluggingInShows() {
        #expect(event((64, false), (64, true)) == .plugged(64))
    }

    /// Первый отчёт после запуска и уже воткнутая зарядка молчат.
    @Test func nothingOnLaunchOrWhileStayingPlugged() {
        #expect(event(nil, (64, true)) == nil)
        #expect(event(nil, (5, false)) == nil)
        #expect(event((64, true), (65, true)) == nil)
        #expect(event((64, true), (64, false)) == nil)
    }

    @Test func lowBatteryWarnsOnceAtEachThreshold() {
        #expect(event((21, false), (20, false)) == .low(20))
        #expect(event((20, false), (19, false)) == nil)
        #expect(event((11, false), (10, false)) == .low(10))
        #expect(event((10, false), (9, false)) == nil)
        // После сна заряд мог упасть сразу через порог.
        #expect(event((25, false), (8, false)) == .low(8))
        #expect(event((21, true), (20, true)) == nil)
    }

    @Test func aWaitingAgentOutranksCharging() {
        #expect(ChargePolicy.visible(.plugged(64), agentWaiting: false) == .plugged(64))
        #expect(ChargePolicy.visible(.plugged(64), agentWaiting: true) == nil)
    }

    /// Зарядка важнее музыки, музыка остаётся со своей шириной.
    @Test func widthFollowsWhatIsShown() {
        #expect(ChargePolicy.earWidth(charge: .low(10), music: true) == 52)
        #expect(ChargePolicy.earWidth(charge: nil, music: true) == MusicEarsPolicy.earWidth)
        #expect(ChargePolicy.earWidth(charge: nil, music: false) == nil)
        let notch = CGSize(width: 179, height: 32)
        #expect(ChargePolicy.collapsedSize(notch: notch, earWidth: 52) == CGSize(width: 283, height: 32))
        #expect(ChargePolicy.collapsedSize(notch: notch, earWidth: nil) == notch)
    }

    @Test func holdsForThreeSeconds() {
        #expect(ChargePolicy.holdFor == 3)
    }
}

import Testing
@testable import OdinsEye

/// Быстрый темп из набора liquid-glass (одобрен 12.12): смена содержимого
/// 250 мс вместе с задержкой, при «Уменьшить движение» затухание 150 мс.
@Suite struct MotionTempoTests {
    @Test func contentSwapTakes250ms() {
        #expect(abs(Theme.revealDelay + Theme.revealDuration - 0.25) < 0.001)
        #expect(Theme.revealOutDuration <= 0.1)
    }

    @Test func reduceMotionFadesIn150ms() {
        #expect(Theme.reducedFade == 0.15)
    }
}

import CoreGraphics
import Testing
@testable import OdinsEye

/// Жидкие кнопки (вариант B, выбран 12.12): капля раздувается под курсором и
/// сильнее при нажатии, кнопка тянется за мышью с резинкой.
@Suite struct LiquidButtonTests {
    @Test func dropGrowsFromRestToHoverToPress() {
        #expect(LiquidDrop.growth(hover: false, down: false, prominent: false) < 0)
        #expect(LiquidDrop.growth(hover: true, down: false, prominent: false) == 6)
        #expect(LiquidDrop.growth(hover: true, down: true, prominent: false) == 14)
        // Круг под воспроизведением виден и в покое.
        #expect(LiquidDrop.growth(hover: false, down: false, prominent: true) == 0)
    }

    @Test func pullIsARubberBand() {
        #expect(LiquidDrop.band(0) == 0)
        #expect(LiquidDrop.band(20) == -LiquidDrop.band(-20))
        #expect(LiquidDrop.band(40) > LiquidDrop.band(20))
        #expect(LiquidDrop.band(10_000) < LiquidDrop.reach)
    }

    @Test func dropStretchesAlongThePullAndThinsAcross() {
        let still = LiquidDrop.stretch(.zero)
        #expect(still.width == 1 && still.height == 1)
        let right = LiquidDrop.stretch(CGSize(width: 12, height: 0))
        #expect(right.width > 1 && right.height < 1)
    }

    @Test func aShakyClickStillCounts() {
        #expect(LiquidDrop.releases(at: CGPoint(x: 23, y: 21), size: 40))
        #expect(!LiquidDrop.releases(at: CGPoint(x: 80, y: 20), size: 40))
        // Нажали у края, отпустили в зазоре за кнопкой: это уже мимо.
        #expect(!LiquidDrop.releases(at: CGPoint(x: 49, y: 15), size: 30))
    }
}

import CoreGraphics
import Foundation
import Testing
@testable import OdinsEye

/// Кнопки слева и справа: зажатую кнопку можно перетащить на другую сторону.
@MainActor @Suite struct RailLayoutTests {
    private let tabs = ["media", "agents", "shelf", "clipboard", "snippets", "currency", "timer"]

    @Test func pinAndTimerStartOnTheRight() {
        let columns = RailLayout.columns(tabs: tabs, right: RailLayout.defaultRight)
        #expect(columns.left == ["media", "agents", "shelf", "clipboard", "snippets", "currency"])
        #expect(columns.right == ["pin", "timer"])
    }

    @Test func movingKeepsTheRailOrder() {
        var right = RailLayout.moving("agents", to: .right, in: RailLayout.defaultRight)
        right = RailLayout.moving("timer", to: .left, in: right)
        let columns = RailLayout.columns(tabs: tabs, right: right)
        #expect(columns.left == ["media", "shelf", "clipboard", "snippets", "currency", "timer"])
        #expect(columns.right == ["pin", "agents"])
        #expect(RailLayout.moving("pin", to: .right, in: right) == right)
    }

    /// Куда отпустили, та сторона. Мимо панели: отмена.
    @Test func sideOfTheDrop() {
        let size = CGSize(width: 620, height: 162)
        #expect(RailLayout.side(at: CGPoint(x: 20, y: 40), in: size) == .left)
        #expect(RailLayout.side(at: CGPoint(x: 600, y: 40), in: size) == .right)
        #expect(RailLayout.side(at: CGPoint(x: 600, y: 300), in: size) == nil)
        #expect(RailLayout.side(at: CGPoint(x: -80, y: 40), in: size) == nil)
    }

    @Test func sidesSurviveARestart() {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("rail-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: file) }
        let first = ConfigStore(file: file)
        #expect(Set(first.rightButtons) == RailLayout.defaultRight)
        first.rightButtons = ["agents", "pin"]
        #expect(ConfigStore(file: file).rightButtons == ["agents", "pin"])
    }
}

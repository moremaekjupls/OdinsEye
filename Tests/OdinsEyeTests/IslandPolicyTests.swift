import CoreGraphics
import Testing
@testable import OdinsEye

/// Остров B (Figma 4a, выбран 12.12): два уровня открытой чёлки. Наведение при
/// музыке открывает остров 320×170, клик, шеврон или свайп вниз раскрывают
/// панель 620×208; без музыки наведение сразу открывает панель.
@Suite struct IslandPolicyTests {
    private func next(_ from: NotchLevel, _ event: NotchEvent, track: Bool = true, pinned: Bool = false) -> NotchLevel {
        IslandPolicy.next(from: from, event: event, hasTrack: track, pinned: pinned)
    }

    @Test func hoverOpensIslandOnlyWithMusic() {
        #expect(next(.closed, .hover, track: true) == .island)
        #expect(next(.closed, .hover, track: false) == .panel)
    }

    @Test func clickChevronAndSwipeExpandTheIsland() {
        for event in [NotchEvent.click, .chevron, .swipeDown] {
            #expect(next(.island, event) == .panel)
            // Уже раскрытая панель остаётся панелью.
            #expect(next(.panel, event) == .panel)
            // Свёрнутую чёлку жест мимо не открывает.
            #expect(next(.closed, event) == .closed)
        }
    }

    /// Всё, что открывает чёлку не наведением, сразу даёт панель: файлу нужна
    /// полка, запросу агента вкладка агентов, полю ввода вкладка с полем.
    @Test func nonHoverOpenersGoStraightToThePanel() {
        for event in [NotchEvent.drop, .agentRequest, .keyboard, .menuToggle] {
            #expect(next(.closed, event) == .panel)
            #expect(next(.island, event) == .panel)
        }
    }

    @Test func hoverDoesNotShrinkThePanelBackToTheIsland() {
        #expect(next(.panel, .hover) == .panel)
        #expect(next(.island, .hover) == .island)
    }

    @Test func leavingAndEscCloseUnlessPinned() {
        for event in [NotchEvent.leave, .escape] {
            #expect(next(.island, event) == .closed)
            #expect(next(.panel, event) == .closed)
            #expect(next(.panel, event, pinned: true) == .panel)
        }
        // Сон экрана закрывает и закреплённую панель.
        #expect(next(.panel, .sleep, pinned: true) == .closed)
        #expect(next(.island, .sleep) == .closed)
    }

    /// После закрытия следующее наведение снова решает по музыке: панель не
    /// запоминается.
    @Test func closingForgetsTheLevel() {
        let closed = next(.panel, .leave)
        #expect(next(closed, .hover, track: true) == .island)
    }

    @Test func sizes() {
        let notch = CGSize(width: 185, height: 32)
        #expect(IslandPolicy.bodySize(for: .island, notch: notch) == CGSize(width: 320, height: 170))
        #expect(IslandPolicy.bodySize(for: .panel, notch: notch) == CGSize(width: 620, height: 208))
        #expect(IslandPolicy.bodySize(for: .closed, notch: notch) == notch)
        // Остров уже панели и ниже её: раскрытие только растёт.
        let island = IslandPolicy.bodySize(for: .island, notch: notch)
        let panel = IslandPolicy.bodySize(for: .panel, notch: notch)
        #expect(island.width < panel.width && island.height < panel.height)
        #expect(island.width > notch.width)
    }

    /// Свайп вниз двумя пальцами: направление пальцев, а не содержимого, и
    /// порог, чтобы случайная прокрутка не раскрывала панель.
    @Test func swipeDownFollowsTheFingers() {
        // Естественная прокрутка: пальцы вниз дают положительную дельту.
        #expect(IslandPolicy.isSwipeDown(accumulated: 40, naturalScrolling: true))
        #expect(!IslandPolicy.isSwipeDown(accumulated: -40, naturalScrolling: true))
        // Обычная прокрутка: наоборот.
        #expect(IslandPolicy.isSwipeDown(accumulated: -40, naturalScrolling: false))
        // Меньше порога: ничего.
        #expect(!IslandPolicy.isSwipeDown(accumulated: 8, naturalScrolling: true))
    }
}

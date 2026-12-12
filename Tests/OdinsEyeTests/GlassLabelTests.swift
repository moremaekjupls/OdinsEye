import Testing
@testable import OdinsEye

/// Подписи на стекле (выбор Дамира 12.12, «сделать подписи светлее»): в виде
/// «Стекло» вторичный и третичный текст белые 70 %, в «Чёрном» как раньше.
@Suite struct GlassLabelTests {
    @Test func glassLiftsSecondaryLabels() {
        #expect(Theme.labelOpacity(.secondary, glass: true) == 0.7)
        #expect(Theme.labelOpacity(.tertiary, glass: true) == 0.7)
        #expect(Theme.labelOpacity(.primary, glass: true) == 0.92)
    }

    @Test func blackKeepsTheOldLabels() {
        #expect(Theme.labelOpacity(.primary, glass: false) == 0.92)
        #expect(Theme.labelOpacity(.secondary, glass: false) == 0.6)
        #expect(Theme.labelOpacity(.tertiary, glass: false) == 0.38)
    }
}

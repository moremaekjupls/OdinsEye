import Testing
@testable import OdinsEye

/// Вкладка «Валюта», вариант А (выбран 01.01): под парой та же сумма ещё в трёх
/// валютах.
@MainActor @Suite struct CurrencyOthersTests {
    @Test func sumsEurosAndTengeByDefault() {
        #expect(CurrencyStore.otherCodes(source: "rub", target: "usd") == ["uzs", "eur", "kzt"])
    }

    /// Валюта пары не повторяется внизу, на её место встаёт следующая.
    @Test func thePairIsNeverRepeated() {
        #expect(CurrencyStore.otherCodes(source: "usd", target: "uzs") == ["eur", "kzt", "rub"])
        #expect(CurrencyStore.otherCodes(source: "eur", target: "kzt") == ["uzs", "usd", "rub"])
    }

    @Test func convertsTheSourceAmount() {
        let rows = CurrencyStore.others(
            amountText: "10 000", source: "rub", target: "usd", rateBase: "rub",
            rates: ["uzs": 150, "eur": 0.0103, "kzt": 6.1])
        #expect(rows.map(\.code) == ["uzs", "eur", "kzt"])
        #expect(rows.map(\.amount) == [1_500_000, 103, 61_000].map { CurrencyStore.format($0) })
    }

    /// Курсы от другой базы, пустое поле или нет курса: прочерк, а не выдуманное число.
    @Test func noNumberWithoutARate() {
        func amounts(_ text: String, base: String, _ rates: [String: Double]) -> [String?] {
            CurrencyStore.others(
                amountText: text, source: "rub", target: "usd", rateBase: base, rates: rates).map(\.amount)
        }
        #expect(amounts("100", base: "usd", ["uzs": 150, "eur": 1, "kzt": 1]) == [nil, nil, nil])
        #expect(amounts("", base: "rub", ["uzs": 150, "eur": 1, "kzt": 1]) == [nil, nil, nil])
        #expect(amounts("100", base: "rub", ["eur": 1]) == [nil, CurrencyStore.format(100), nil])
    }
}

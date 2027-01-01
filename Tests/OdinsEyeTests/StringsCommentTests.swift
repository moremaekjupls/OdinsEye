import Foundation
import Testing

/// Строка, вставленная внутрь комментария `.strings`, молча пропадает.
@Suite struct StringsCommentTests {
    @Test(arguments: ["en", "ru"]) func newKeysAreReadable(_ language: String) throws {
        let file = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().appendingPathComponent("../../Resources/\(language).lproj/Localizable.strings")
        let table = try #require(NSDictionary(contentsOf: file.standardized) as? [String: String])
        #expect(table["Playback"] != nil)
        #expect(table["Pause Music When Video Starts"] != nil)
    }
}

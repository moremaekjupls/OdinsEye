import Testing
@testable import OdinsEye

/// Тесты без `Scripts/test.sh` не должны доставать до настоящей папки с
/// настройками (замечание проверки 12.12).
@Suite struct SupportFolderTests {
    @Test func testsNeverGetTheRealFolder() {
        #expect(!Support.folder.path.hasSuffix("Application Support/OdinsEye"))
        let bundle = ["helper", "--test-bundle-path", "/x/OdinsEyePackageTests.xctest/Contents/MacOS/x"]
        #expect(Support.temporaryForTests(arguments: bundle))
        #expect(!Support.temporaryForTests(arguments: ["/Applications/OdinsEye.app/Contents/MacOS/OdinsEye"]))
    }
}

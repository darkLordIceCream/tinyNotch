import Testing
@testable import TinyNotchCore

@Suite("Smoke")
struct SmokeTests {
    @Test("Version is non-empty")
    func versionIsNonEmpty() {
        #expect(!TinyNotchVersion.current.isEmpty)
    }
}

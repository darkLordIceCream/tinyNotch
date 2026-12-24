import Foundation
import Testing
@testable import TinyNotchCore

@Suite("PetPreferences")
struct PetPreferencesTests {
    @Test("Defaults and round-trip persistence work on isolated UserDefaults")
    func defaultsAndPersistence() {
        let suiteName = "com.tinynotch.tests.prefs.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let store = PetPreferencesStore(defaults: defaults)
        #expect(store.preferredSide == .right)
        #expect(store.selectedSkinID == "mochi")

        store.preferredSide = .left
        store.selectedSkinID = "kuro"

        let reloaded = PetPreferencesStore(defaults: defaults)
        #expect(reloaded.preferredSide == .left)
        #expect(reloaded.selectedSkinID == "kuro")
    }

    @Test("TINYNOTCH_SIDE environment variable overrides persisted preference when valid")
    func environmentOverridePrecedence() {
        let suiteName = "com.tinynotch.tests.prefs.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let store = PetPreferencesStore(defaults: defaults)
        store.preferredSide = .left

        #expect(store.resolvedSide(environmentOverride: nil) == .left)
        #expect(store.resolvedSide(environmentOverride: "invalid") == .left)
        #expect(store.resolvedSide(environmentOverride: "right") == .right)
        #expect(store.resolvedSide(environmentOverride: " LEFT ") == .left)
    }
}

import Foundation

public final class PetPreferencesStore: @unchecked Sendable {
    public static let preferredSideKey = "tinyNotch.preferredSide"
    public static let selectedSkinIDKey = "tinyNotch.selectedSkinID"
    public static let defaultSkinID = "mochi"

    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public var preferredSide: NotchSide {
        get {
            NotchSide.parse(defaults.string(forKey: Self.preferredSideKey))
        }
        set {
            defaults.set(newValue.rawValue, forKey: Self.preferredSideKey)
        }
    }

    public var selectedSkinID: String {
        get {
            guard let raw = defaults.string(forKey: Self.selectedSkinIDKey)?
                .trimmingCharacters(in: .whitespacesAndNewlines),
                  !raw.isEmpty else {
                return Self.defaultSkinID
            }
            return raw
        }
        set {
            let trimmed = newValue.trimmingCharacters(in: .whitespacesAndNewlines)
            defaults.set(trimmed.isEmpty ? Self.defaultSkinID : trimmed, forKey: Self.selectedSkinIDKey)
        }
    }

    /// Resolves the effective side, letting `TINYNOTCH_SIDE` override persisted preference when explicitly set.
    public func resolvedSide(environmentOverride raw: String?) -> NotchSide {
        guard let normalized = raw?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
              let side = NotchSide(rawValue: normalized) else {
            return preferredSide
        }
        return side
    }
}

import Foundation

/// Minimal, zero-UI extension seam reserved for future phases (e.g. Pomodoro, AI status, music).
/// MVP ships with zero active plugins and zero plugin UI.
public struct NotchPluginStatus: Sendable, Equatable {
    public let pluginID: String
    public let stateOverride: PetAnimationState?
    public let badgeHexColor: String?

    public init(
        pluginID: String,
        stateOverride: PetAnimationState? = nil,
        badgeHexColor: String? = nil
    ) {
        self.pluginID = pluginID
        self.stateOverride = stateOverride
        self.badgeHexColor = badgeHexColor
    }
}

public protocol NotchPlugin: Sendable {
    var id: String { get }
    var currentStatus: NotchPluginStatus? { get }
}

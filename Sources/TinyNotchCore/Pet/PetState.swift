import Foundation

public enum GazeDirection: String, Sendable, Equatable, CaseIterable {
    case center
    case left
    case right
    case downLeft
    case down
    case downRight
}

public enum PetAnimationState: Sendable, Equatable {
    case idle
    case blink
    case glancing(GazeDirection)
    case yawn
    case stretch
    case peek
    case petted
    case sleeping

    public var clipKey: String {
        switch self {
        case .idle:
            return "idle"
        case .blink:
            return "blink"
        case let .glancing(direction):
            switch direction {
            case .center: return "idle"
            case .left: return "glance_left"
            case .right: return "glance_right"
            case .downLeft: return "glance_down_left"
            case .down: return "glance_down"
            case .downRight: return "glance_down_right"
            }
        case .yawn:
            return "yawn"
        case .stretch:
            return "stretch"
        case .peek:
            return "peek"
        case .petted:
            return "petted"
        case .sleeping:
            return "sleep"
        }
    }

    public var isSleeping: Bool {
        if case .sleeping = self { return true }
        return false
    }

    public var isMicroAction: Bool {
        switch self {
        case .yawn, .stretch, .peek:
            return true
        default:
            return false
        }
    }
}

public struct PetBehaviorConfig: Sendable, Equatable {
    public var petDuration: TimeInterval
    public var gazeRadius: Double
    public var gazeHoldDuration: TimeInterval
    public var sleepTimeout: TimeInterval
    public var blinkInterval: TimeInterval
    public var blinkDuration: TimeInterval
    public var microActionInterval: TimeInterval
    public var microActionDuration: TimeInterval

    public init(
        petDuration: TimeInterval = 1.6,
        gazeRadius: Double = 280,
        gazeHoldDuration: TimeInterval = 1.4,
        sleepTimeout: TimeInterval = 25.0,
        blinkInterval: TimeInterval = 4.2,
        blinkDuration: TimeInterval = 0.16,
        microActionInterval: TimeInterval = 11.0,
        microActionDuration: TimeInterval = 1.6
    ) {
        self.petDuration = petDuration
        self.gazeRadius = gazeRadius
        self.gazeHoldDuration = gazeHoldDuration
        self.sleepTimeout = sleepTimeout
        self.blinkInterval = blinkInterval
        self.blinkDuration = blinkDuration
        self.microActionInterval = microActionInterval
        self.microActionDuration = microActionDuration
    }
}

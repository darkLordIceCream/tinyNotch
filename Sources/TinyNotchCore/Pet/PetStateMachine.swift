import Foundation

public struct PetGazeVector: Sendable, Equatable {
    public let x: Double
    public let y: Double

    public static let zero = PetGazeVector(x: 0, y: 0)

    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }
}

public struct PetStateMachine: Sendable, Equatable {
    public private(set) var state: PetAnimationState = .idle
    public private(set) var gazeVector: PetGazeVector = .zero
    public private(set) var isHoveringPet: Bool = false
    public let config: PetBehaviorConfig

    private static let microActionSequence: [PetAnimationState] = [.yawn, .stretch, .peek]

    private var lastActivityAt: TimeInterval
    private var pettedUntil: TimeInterval = 0
    private var gazeUntil: TimeInterval = 0
    private var nextBlinkAt: TimeInterval
    private var blinkUntil: TimeInterval = 0
    private var nextMicroActionAt: TimeInterval
    private var microActionUntil: TimeInterval = 0
    private var microActionCursor: Int = 0
    private var lastNearbyGaze: GazeDirection?
    private var lastNearbyGazeVector: PetGazeVector = .zero
    private var lastNearbyGazeAt: TimeInterval = -.infinity

    public init(config: PetBehaviorConfig = PetBehaviorConfig(), now: TimeInterval = 0) {
        self.config = config
        self.lastActivityAt = now
        self.nextBlinkAt = now + config.blinkInterval
        self.nextMicroActionAt = now + config.microActionInterval
    }

    /// Call when the cursor enters or glides across the cat ear hit area.
    public mutating func mouseEnteredPet(now: TimeInterval) {
        isHoveringPet = true
        triggerPet(now: now)
    }

    public mutating func mouseMovedOverPet(now: TimeInterval) {
        isHoveringPet = true
        triggerPet(now: now)
    }

    public mutating func mouseExitedPet(now: TimeInterval) {
        isHoveringPet = false
        // Keep petting glow briefly after cursor leaves, then transition smoothly via tick.
        if state == .petted {
            pettedUntil = min(pettedUntil, now + 0.65)
        }
    }

    /// Updates subtle eye-tracking when cursor moves in screen-visual space relative to the cat center.
    /// `dx > 0` means right of cat; `dy > 0` means below cat.
    public mutating func mouseMovedNearby(dx: Double, dy: Double, now: TimeInterval) {
        // Ignore cursor motion well above the notch (e.g., an external display stacked above the MacBook).
        guard dy >= -24 else {
            return
        }

        let distance = hypot(dx, dy)
        guard distance <= config.gazeRadius else {
            return
        }

        // Respectful stillness: distant or nearby cursor passes do NOT wake a sleeping cat.
        // Only petting directly over the cat wakes it up.
        guard !state.isSleeping else {
            return
        }

        let direction = Self.gazeDirection(dx: dx, dy: dy, distance: distance)
        let vector = direction == .center
            ? .zero
            : Self.normalizedGazeVector(dx: dx, dy: dy, distance: distance, maxRadius: config.gazeRadius)
        lastNearbyGaze = direction
        lastNearbyGazeVector = vector
        lastNearbyGazeAt = now
        lastActivityAt = now

        if state == .petted {
            return
        }

        if direction == .center {
            gazeVector = .zero
            if case .glancing = state {
                state = .idle
                gazeUntil = 0
                nextBlinkAt = now + config.blinkInterval
            }
        } else {
            state = .glancing(direction)
            gazeVector = vector
            gazeUntil = now + config.gazeHoldDuration
            blinkUntil = 0
            microActionUntil = 0
            nextMicroActionAt = now + config.microActionInterval
        }
    }

    public mutating func tick(now: TimeInterval) {
        switch state {
        case .petted:
            if isHoveringPet {
                pettedUntil = now + config.petDuration
                lastActivityAt = now
                return
            }
            if now >= pettedUntil {
                if let dir = lastNearbyGaze,
                   dir != .center,
                   now - lastNearbyGazeAt <= config.gazeHoldDuration {
                    state = .glancing(dir)
                    gazeVector = lastNearbyGazeVector
                    gazeUntil = lastNearbyGazeAt + config.gazeHoldDuration
                } else {
                    state = .idle
                    gazeVector = .zero
                    lastNearbyGazeVector = .zero
                    nextBlinkAt = now + config.blinkInterval
                    nextMicroActionAt = now + config.microActionInterval
                }
            }

        case .glancing:
            if now >= gazeUntil {
                state = .idle
                gazeVector = .zero
                lastNearbyGaze = nil
                lastNearbyGazeVector = .zero
                nextBlinkAt = now + config.blinkInterval
                nextMicroActionAt = now + config.microActionInterval
            }

        case .blink:
            if now - lastActivityAt >= config.sleepTimeout {
                enterSleep()
            } else if now >= blinkUntil {
                state = .idle
                nextBlinkAt = now + config.blinkInterval
            }

        case .yawn, .stretch, .peek:
            if now - lastActivityAt >= config.sleepTimeout {
                enterSleep()
            } else if now >= microActionUntil {
                state = .idle
                microActionUntil = 0
                nextBlinkAt = now + config.blinkInterval
                nextMicroActionAt = now + config.microActionInterval
            }

        case .idle:
            if now - lastActivityAt >= config.sleepTimeout {
                enterSleep()
            } else if now >= nextMicroActionAt {
                state = Self.microActionSequence[microActionCursor % Self.microActionSequence.count]
                microActionCursor = (microActionCursor + 1) % Self.microActionSequence.count
                microActionUntil = now + config.microActionDuration
                blinkUntil = 0
            } else if now >= nextBlinkAt {
                state = .blink
                blinkUntil = now + config.blinkDuration
            }

        case .sleeping:
            break
        }
    }

    public mutating func systemWillSleep(now: TimeInterval) {
        isHoveringPet = false
        enterSleep()
        lastActivityAt = now
    }

    public mutating func systemDidWake(now: TimeInterval) {
        isHoveringPet = false
        state = .idle
        gazeVector = .zero
        pettedUntil = 0
        gazeUntil = 0
        blinkUntil = 0
        microActionUntil = 0
        lastNearbyGaze = nil
        lastNearbyGazeVector = .zero
        lastActivityAt = now
        nextBlinkAt = now + config.blinkInterval
        nextMicroActionAt = now + config.microActionInterval
    }

    private mutating func enterSleep() {
        state = .sleeping
        gazeVector = .zero
        pettedUntil = 0
        gazeUntil = 0
        blinkUntil = 0
        microActionUntil = 0
        lastNearbyGaze = nil
        lastNearbyGazeVector = .zero
    }

    private mutating func triggerPet(now: TimeInterval) {
        state = .petted
        gazeVector = .zero
        pettedUntil = now + config.petDuration
        lastActivityAt = now
        gazeUntil = 0
        blinkUntil = 0
        microActionUntil = 0
        nextMicroActionAt = now + config.microActionInterval
    }

    public static func normalizedGazeVector(
        dx: Double,
        dy: Double,
        distance: Double? = nil,
        maxRadius: Double
    ) -> PetGazeVector {
        let dist = distance ?? hypot(dx, dy)
        guard dist >= 18 else {
            return .zero
        }
        let span = max(1.0, maxRadius * 0.45 - 18.0)
        let mag = min(1.0, (dist - 18.0) / span)
        return PetGazeVector(x: (dx / dist) * mag, y: (dy / dist) * mag)
    }

    public static func gazeDirection(dx: Double, dy: Double, distance: Double? = nil) -> GazeDirection {
        let dist = distance ?? hypot(dx, dy)
        guard dist >= 18 else {
            return .center
        }
        let nx = dx / dist
        let ny = dy / dist

        if ny > 0.35 {
            if nx < -0.35 { return .downLeft }
            if nx > 0.35 { return .downRight }
            return .down
        } else {
            if nx < -0.3 { return .left }
            if nx > 0.3 { return .right }
            return .center
        }
    }
}

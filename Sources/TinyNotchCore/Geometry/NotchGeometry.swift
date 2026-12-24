import CoreGraphics
import Foundation

public struct ScreenDescriptor: Sendable, Equatable, Codable {
    public let id: String
    public let name: String
    public let frame: CGRect
    public let safeAreaTop: CGFloat
    public let auxiliaryTopLeft: CGRect
    public let auxiliaryTopRight: CGRect
    public let isBuiltIn: Bool

    public init(
        id: String,
        name: String,
        frame: CGRect,
        safeAreaTop: CGFloat,
        auxiliaryTopLeft: CGRect,
        auxiliaryTopRight: CGRect,
        isBuiltIn: Bool
    ) {
        self.id = id
        self.name = name
        self.frame = frame
        self.safeAreaTop = safeAreaTop
        self.auxiliaryTopLeft = auxiliaryTopLeft
        self.auxiliaryTopRight = auxiliaryTopRight
        self.isBuiltIn = isBuiltIn
    }

    public var hasPlausibleNotch: Bool {
        guard safeAreaTop > 0,
              auxiliaryTopLeft.width > 0,
              auxiliaryTopRight.width > 0,
              frame.width > 0 else {
            return false
        }
        let gapWidth = auxiliaryTopRight.minX - auxiliaryTopLeft.maxX
        return gapWidth >= 40 && gapWidth <= frame.width * 0.6
    }
}

public enum NotchSide: String, Sendable, Equatable, Codable {
    case right
    case left

    public static func parse(_ raw: String?) -> NotchSide {
        guard let normalized = raw?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
              let side = NotchSide(rawValue: normalized) else {
            return .right
        }
        return side
    }
}

public enum NotchDisplayMode: Sendable, Equatable {
    case attached(notchRect: CGRect, earRect: CGRect, side: NotchSide, shoulderRadius: CGFloat)
    case floating(capsuleRect: CGRect)

    public var modeName: String {
        switch self {
        case .attached: return "attached"
        case .floating: return "floating"
        }
    }
}

public struct NotchPlacement: Sendable, Equatable {
    public let screenID: String
    public let mode: NotchDisplayMode
    /// AppKit screen coordinates (origin bottom-left, y upward).
    public let panelFrame: CGRect
    /// SwiftUI local coordinates inside `panelFrame` (origin top-left, y downward).
    public let petLocalRect: CGRect
    public let cornerRadius: CGFloat

    public init(
        screenID: String,
        mode: NotchDisplayMode,
        panelFrame: CGRect,
        petLocalRect: CGRect,
        cornerRadius: CGFloat
    ) {
        self.screenID = screenID
        self.mode = mode
        self.panelFrame = panelFrame
        self.petLocalRect = petLocalRect
        self.cornerRadius = cornerRadius
    }

    /// Center of the cat ear/capsule in AppKit global screen coordinates (y upward).
    public var petScreenCenter: CGPoint {
        CGPoint(x: hitRect.midX, y: hitRect.midY)
    }

    /// Global AppKit hit-testing rect of the cat ear/capsule (y upward).
    public var hitRect: CGRect {
        switch mode {
        case let .attached(_, earRect, _, _):
            return earRect
        case let .floating(capsuleRect):
            return capsuleRect
        }
    }

    public var side: NotchSide? {
        switch mode {
        case let .attached(_, _, side, _): return side
        case .floating: return nil
        }
    }
}

public enum NotchGeometry {
    public static let defaultEarWidth: CGFloat = 38
    public static let defaultShoulderRadius: CGFloat = 10
    public static let defaultCornerRadius: CGFloat = 10
    public static let defaultVerticalBleed: CGFloat = 1
    public static let floatingCapsuleWidth: CGFloat = 48
    public static let floatingCapsuleHeight: CGFloat = 34
    public static let floatingMenuBarClearance: CGFloat = 34
    public static let floatingTopGap: CGFloat = 8

    /// Chooses the target display and resolves pixel-exact window geometry.
    /// Priority: built-in notched display -> any notched display -> first screen (floating capsule).
    public static func resolve(
        screens: [ScreenDescriptor],
        preferredSide: NotchSide = .right,
        earWidth: CGFloat = defaultEarWidth,
        shoulderRadius: CGFloat = defaultShoulderRadius,
        cornerRadius: CGFloat = defaultCornerRadius,
        verticalBleed: CGFloat = defaultVerticalBleed
    ) -> NotchPlacement? {
        guard !screens.isEmpty else { return nil }

        let safeEarWidth = max(1, earWidth)
        let safeShoulderRadius = max(0, shoulderRadius)
        let safeCornerRadius = max(0, cornerRadius)
        let safeVerticalBleed = max(0, verticalBleed)

        if let builtInNotch = screens.first(where: { $0.isBuiltIn && $0.hasPlausibleNotch }) {
            return makeAttachedPlacement(
                screen: builtInNotch,
                side: preferredSide,
                earWidth: safeEarWidth,
                shoulderRadius: safeShoulderRadius,
                cornerRadius: safeCornerRadius,
                verticalBleed: safeVerticalBleed
            )
        }

        if let anyNotch = screens.first(where: { $0.hasPlausibleNotch }) {
            return makeAttachedPlacement(
                screen: anyNotch,
                side: preferredSide,
                earWidth: safeEarWidth,
                shoulderRadius: safeShoulderRadius,
                cornerRadius: safeCornerRadius,
                verticalBleed: safeVerticalBleed
            )
        }

        return makeFloatingPlacement(screen: screens[0])
    }

    private static func makeAttachedPlacement(
        screen: ScreenDescriptor,
        side: NotchSide,
        earWidth: CGFloat,
        shoulderRadius: CGFloat,
        cornerRadius: CGFloat,
        verticalBleed: CGFloat
    ) -> NotchPlacement {
        let gapWidth = screen.auxiliaryTopRight.minX - screen.auxiliaryTopLeft.maxX
        let notchHeight = max(
            screen.safeAreaTop,
            screen.auxiliaryTopLeft.height,
            screen.auxiliaryTopRight.height,
            28
        )
        let notchRect = CGRect(
            x: screen.auxiliaryTopLeft.maxX,
            y: screen.frame.maxY - notchHeight,
            width: gapWidth,
            height: notchHeight
        )
        let panelHeight = notchHeight + verticalBleed
        let panelMinY = screen.frame.maxY - panelHeight

        let earRect: CGRect
        let bodyMinX: CGFloat
        let petLocalX: CGFloat

        switch side {
        case .right:
            earRect = CGRect(
                x: notchRect.maxX,
                y: panelMinY,
                width: earWidth,
                height: panelHeight
            )
            bodyMinX = notchRect.minX
            petLocalX = shoulderRadius + notchRect.width
        case .left:
            earRect = CGRect(
                x: notchRect.minX - earWidth,
                y: panelMinY,
                width: earWidth,
                height: panelHeight
            )
            bodyMinX = earRect.minX
            petLocalX = shoulderRadius
        }

        let bodyWidth = notchRect.width + earWidth
        let panelFrame = CGRect(
            x: bodyMinX - shoulderRadius,
            y: panelMinY,
            width: bodyWidth + shoulderRadius * 2,
            height: panelHeight
        )
        let petLocalRect = CGRect(
            x: petLocalX,
            y: 0,
            width: earWidth,
            height: panelHeight
        )

        return NotchPlacement(
            screenID: screen.id,
            mode: .attached(
                notchRect: notchRect,
                earRect: earRect,
                side: side,
                shoulderRadius: shoulderRadius
            ),
            panelFrame: panelFrame,
            petLocalRect: petLocalRect,
            cornerRadius: cornerRadius
        )
    }

    private static func makeFloatingPlacement(screen: ScreenDescriptor) -> NotchPlacement {
        let width = min(floatingCapsuleWidth, max(1, screen.frame.width))
        let height = min(floatingCapsuleHeight, max(1, screen.frame.height))
        let rawY = screen.frame.maxY - floatingMenuBarClearance - floatingTopGap - height
        let clampedY = max(screen.frame.minY, min(rawY, screen.frame.maxY - height))

        let capsuleRect = CGRect(
            x: screen.frame.midX - width / 2,
            y: clampedY,
            width: width,
            height: height
        )

        return NotchPlacement(
            screenID: screen.id,
            mode: .floating(capsuleRect: capsuleRect),
            panelFrame: capsuleRect,
            petLocalRect: CGRect(x: 0, y: 0, width: width, height: height),
            cornerRadius: height / 2
        )
    }
}

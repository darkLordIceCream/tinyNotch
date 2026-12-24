import CoreGraphics
import Testing
@testable import TinyNotchCore

@Suite("NotchGeometry")
struct NotchGeometryTests {
    private let macBook14Notched = ScreenDescriptor(
        id: "builtin",
        name: "Built-in Retina Display",
        frame: CGRect(x: 0, y: 0, width: 1512, height: 982),
        safeAreaTop: 32,
        auxiliaryTopLeft: CGRect(x: 0, y: 950, width: 660, height: 32),
        auxiliaryTopRight: CGRect(x: 852, y: 950, width: 660, height: 32),
        isBuiltIn: true
    )

    private let externalMonitor = ScreenDescriptor(
        id: "external",
        name: "Studio Display",
        frame: CGRect(x: 1512, y: 0, width: 2560, height: 1440),
        safeAreaTop: 0,
        auxiliaryTopLeft: .zero,
        auxiliaryTopRight: .zero,
        isBuiltIn: false
    )

    @Test("Attached right keeps physical notch anchored and adds ear on right")
    func attachedRightPlacement() {
        let placement = NotchGeometry.resolve(screens: [macBook14Notched], preferredSide: .right)
        #expect(placement != nil)
        guard let placement else { return }

        #expect(placement.screenID == "builtin")
        guard case let .attached(notchRect, earRect, side, shoulder) = placement.mode else {
            Issue.record("Expected attached mode")
            return
        }

        #expect(side == .right)
        #expect(shoulder == NotchGeometry.defaultShoulderRadius)
        #expect(notchRect == CGRect(x: 660, y: 950, width: 192, height: 32))
        #expect(earRect == CGRect(x: 852, y: 949, width: 38, height: 33))
        #expect(placement.panelFrame == CGRect(x: 650, y: 949, width: 250, height: 33))
        #expect(placement.petLocalRect == CGRect(x: 202, y: 0, width: 38, height: 33))
        #expect(placement.petScreenCenter == CGPoint(x: 871, y: 965.5))
        #expect(placement.hitRect == earRect)
    }

    @Test("Attached left keeps physical notch anchored and mirrors ear to left")
    func attachedLeftPlacement() {
        let placement = NotchGeometry.resolve(screens: [macBook14Notched], preferredSide: .left)
        guard let placement,
              case let .attached(notchRect, earRect, side, _) = placement.mode else {
            Issue.record("Expected attached mode")
            return
        }

        #expect(side == .left)
        #expect(notchRect == CGRect(x: 660, y: 950, width: 192, height: 32))
        #expect(earRect == CGRect(x: 622, y: 949, width: 38, height: 33))
        #expect(placement.panelFrame == CGRect(x: 612, y: 949, width: 250, height: 33))
        #expect(placement.petLocalRect == CGRect(x: 10, y: 0, width: 38, height: 33))
        #expect(placement.petScreenCenter == CGPoint(x: 641, y: 965.5))
    }

    @Test("Attached mode extends 1pt downward by default while staying flush with top bezel")
    func attachedVerticalBleed() {
        let withDefaultBleed = NotchGeometry.resolve(screens: [macBook14Notched], preferredSide: .right)
        #expect(withDefaultBleed?.panelFrame.maxY == macBook14Notched.frame.maxY)
        #expect(withDefaultBleed?.panelFrame.height == 33)
        #expect(withDefaultBleed?.panelFrame.minY == 949)

        let withZeroBleed = NotchGeometry.resolve(
            screens: [macBook14Notched],
            preferredSide: .right,
            verticalBleed: 0
        )
        #expect(withZeroBleed?.panelFrame.maxY == macBook14Notched.frame.maxY)
        #expect(withZeroBleed?.panelFrame.height == 32)
        #expect(withZeroBleed?.panelFrame.minY == 950)
    }

    @Test("Multi-display prefers built-in notched screen over external monitor")
    func multiDisplayPrefersBuiltInNotch() {
        let placement = NotchGeometry.resolve(screens: [externalMonitor, macBook14Notched])
        #expect(placement?.screenID == "builtin")
        #expect(placement?.mode.modeName == "attached")
    }

    @Test("Clamshell external display falls back to centered floating capsule")
    func externalMonitorFallsBackToFloating() {
        let placement = NotchGeometry.resolve(screens: [externalMonitor])
        guard let placement,
              case let .floating(capsuleRect) = placement.mode else {
            Issue.record("Expected floating mode")
            return
        }

        #expect(placement.screenID == "external")
        #expect(capsuleRect.midX == externalMonitor.frame.midX)
        #expect(capsuleRect.width == NotchGeometry.floatingCapsuleWidth)
        #expect(capsuleRect.height == NotchGeometry.floatingCapsuleHeight)
        #expect(capsuleRect.maxY == externalMonitor.frame.maxY - NotchGeometry.floatingMenuBarClearance - NotchGeometry.floatingTopGap)
    }

    @Test("Zero safeAreaTop during lock screen does not falsely report notch")
    func zeroSafeAreaFallsBackSafely() {
        let invalidNotch = ScreenDescriptor(
            id: "locked",
            name: "Built-in",
            frame: CGRect(x: 0, y: 0, width: 1512, height: 982),
            safeAreaTop: 0,
            auxiliaryTopLeft: CGRect(x: 0, y: 950, width: 660, height: 32),
            auxiliaryTopRight: CGRect(x: 852, y: 950, width: 660, height: 32),
            isBuiltIn: true
        )
        let placement = NotchGeometry.resolve(screens: [invalidNotch])
        #expect(placement?.mode.modeName == "floating")
    }

    @Test("Empty screen list returns nil")
    func emptyScreensReturnsNil() {
        #expect(NotchGeometry.resolve(screens: []) == nil)
    }

    @Test("NotchSide parses left/right safely with right default")
    func notchSideParsing() {
        #expect(NotchSide.parse("left") == .left)
        #expect(NotchSide.parse(" RIGHT ") == .right)
        #expect(NotchSide.parse("invalid") == .right)
        #expect(NotchSide.parse(nil) == .right)
    }
}

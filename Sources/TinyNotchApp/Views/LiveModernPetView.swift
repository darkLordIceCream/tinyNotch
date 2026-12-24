import AppKit
import CoreGraphics
import Foundation
import QuartzCore
import TinyNotchCore

@MainActor
private final class DisplayLinkProxy: NSObject {
    weak var owner: LiveModernPetView?

    init(owner: LiveModernPetView) {
        self.owner = owner
    }

    @objc func step(_ link: CADisplayLink) {
        owner?.handleDisplayLinkTick(link)
    }
}

/// Real-time 60/120 FPS procedural CoreGraphics renderer for modern non-pixel pets (`Neko` & `Pudding`).
/// Driven by `NSView.displayLink(target:selector:)` with zero per-frame `CGGradient` allocations.
@MainActor
final class LiveModernPetView: NSView {
    private static let colorSpace = CGColorSpaceCreateDeviceRGB()

    private static func rgba(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1.0) -> CGColor {
        CGColor(colorSpace: colorSpace, components: [r / 255.0, g / 255.0, b / 255.0, a])!
    }

    private static func makeGradient(_ colors: [(CGColor, CGFloat)]) -> CGGradient {
        let cgColors = colors.map(\.0) as CFArray
        let locations = colors.map(\.1)
        return CGGradient(colorsSpace: colorSpace, colors: cgColors, locations: locations)!
    }

    // Cached gradients (zero per-frame allocations)
    private static let nekoFurGrad = makeGradient([
        (rgba(255, 255, 255), 0.0),
        (rgba(244, 247, 252), 0.58),
        (rgba(220, 228, 240), 1.0)
    ])
    private static let nekoEarGrad = makeGradient([
        (rgba(255, 198, 214), 0.0),
        (rgba(245, 134, 168), 1.0)
    ])
    private static let nekoPawGrad = makeGradient([
        (rgba(245, 248, 252), 0.0),
        (rgba(212, 220, 232), 1.0)
    ])
    private static let vectorHeartGrad = makeGradient([
        (rgba(255, 118, 146), 0.0),
        (rgba(235, 58, 94), 1.0)
    ])
    private static let glossyHeartGrad = makeGradient([
        (rgba(255, 168, 188), 0.0),
        (rgba(251, 102, 134), 0.45),
        (rgba(218, 48, 92), 1.0)
    ])

    private static let puddingAuraGrad = makeGradient([
        (rgba(255, 198, 152, 0.22), 0.0),
        (rgba(255, 160, 120, 0.0), 1.0)
    ])
    private static let puddingBodyGrad = makeGradient([
        (rgba(255, 252, 245), 0.0),
        (rgba(255, 234, 208), 0.42),
        (rgba(240, 192, 154), 0.78),
        (rgba(206, 146, 114), 1.0)
    ])
    private static let puddingEarDimpleGrad = makeGradient([
        (rgba(232, 134, 150, 0.85), 0.0),
        (rgba(248, 178, 188, 0.2), 1.0)
    ])
    private static let puddingCapGrad = makeGradient([
        (rgba(218, 152, 92, 0.34), 0.0),
        (rgba(218, 152, 92, 0.0), 1.0)
    ])
    private static let puddingBounceGrad = makeGradient([
        (rgba(255, 174, 132, 0.45), 0.0),
        (rgba(255, 174, 132, 0.0), 1.0)
    ])
    private static let puddingSpecGrad = makeGradient([
        (rgba(255, 255, 255, 0.72), 0.0),
        (rgba(255, 255, 255, 0.0), 1.0)
    ])
    private static let puddingBlushGrad = makeGradient([
        (rgba(255, 128, 152, 1.0), 0.0),
        (rgba(255, 128, 152, 0.0), 1.0)
    ])
    private static let puddingMarbleGrad = makeGradient([
        (rgba(68, 48, 44), 0.0),
        (rgba(28, 18, 16), 0.55),
        (rgba(10, 6, 6), 1.0)
    ])
    private static let puddingMouthGrad = makeGradient([
        (rgba(255, 134, 158), 0.0),
        (rgba(196, 62, 92), 1.0)
    ])

    // Cached static CGColors
    private static let nekoGlintColor = rgba(255, 255, 255, 0.55)
    private static let nekoCheekBase = rgba(255, 134, 168, 1.0)
    private static let nekoEyeInk = rgba(28, 34, 48)
    private static let whiteCatchlight = rgba(255, 255, 255, 0.96)
    private static let warmCatchlight = rgba(255, 232, 210, 0.65)
    private static let nekoMouthBg = rgba(235, 92, 130)
    private static let nekoTongue = rgba(255, 174, 194)
    private static let nekoNose = rgba(244, 114, 160)
    private static let nekoSmileStroke = rgba(74, 80, 96)
    private static let puddingLidStroke = rgba(74, 48, 38)
    private static let puddingNose = rgba(232, 110, 128)
    private static let puddingNoseHighlight = rgba(255, 224, 230, 0.72)
    private static let puddingSmileStroke = rgba(104, 68, 52)
    private static let heartHighlight = rgba(255, 255, 255, 0.72)
    private static let vectorZColor = rgba(125, 211, 252)
    private static let glossyZColor = rgba(116, 194, 255)
    private static let glossyZHighlight = rgba(224, 244, 255, 0.85)

    // Prebuilt static Neko head path (relative to centered coordinates)
    private static let nekoHeadRect = CGRect(x: 18, y: -34, width: 92, height: 68)
    private static let nekoHeadPath = CGPath(roundedRect: nekoHeadRect, cornerWidth: 34, cornerHeight: 33, transform: nil)
    private static let puddingDomePath: CGPath = {
        let cx: CGFloat = 64
        let topY: CGFloat = -34
        let botY: CGFloat = 34
        let path = CGMutablePath()
        path.move(to: CGPoint(x: cx, y: topY))
        path.addCurve(to: CGPoint(x: 112, y: 8), control1: CGPoint(x: 92, y: topY), control2: CGPoint(x: 112, y: -18))
        path.addCurve(to: CGPoint(x: cx, y: botY), control1: CGPoint(x: 112, y: botY + 2), control2: CGPoint(x: 92, y: botY))
        path.addCurve(to: CGPoint(x: 16, y: 8), control1: CGPoint(x: 36, y: botY), control2: CGPoint(x: 16, y: botY + 2))
        path.addCurve(to: CGPoint(x: cx, y: topY), control1: CGPoint(x: 16, y: -18), control2: CGPoint(x: 36, y: topY))
        path.closeSubpath()
        return path
    }()

    private enum CadenceTier: Equatable {
        case high
        case sleep
        case reduceMotion
    }

    private var style: LivePetStyle
    private var targetState: PetAnimationState = .idle
    private var targetGaze: PetGazeVector = .zero
    private var isActive: Bool = false
    private var isPaused: Bool = false
    private var isReduceMotion: Bool = false
    private var spriteSize: CGFloat
    private var currentCadence: CadenceTier?

    private lazy var displayLinkProxy = DisplayLinkProxy(owner: self)
    private nonisolated(unsafe) var displayLink: CADisplayLink?
    private var lastTimestamp: CFTimeInterval = 0

    // Continuous procedural animation state
    private var elapsedTime: Double = 0
    private var stateElapsed: Double = 0
    private var petPhase: Double = 0
    private var sleepPhase: Double = 0

    private var petEnergy: Double = 0
    private var sleepEnergy: Double = 0
    private var gazeX: Double = 0
    private var gazeY: Double = 0
    private var blinkClose: Double = 0
    private var yawnOpen: Double = 0
    private var stretchAmount: Double = 0
    private var peekAmount: Double = 0

    private var yOffset: Double = 0
    private var scaleX: Double = 1
    private var scaleY: Double = 1
    private var earTilt: Double = 0
    private var blushLevel: Double = 0.36

    override var isFlipped: Bool { true }

    init(style: LivePetStyle = .neko, spriteSize: CGFloat = 26) {
        self.style = style
        self.spriteSize = spriteSize
        super.init(frame: .zero)

        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor
        layer?.masksToBounds = false
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    deinit {
        if let link = displayLink {
            if Thread.isMainThread {
                link.invalidate()
            } else {
                final class LinkBox: @unchecked Sendable {
                    let link: CADisplayLink
                    init(_ link: CADisplayLink) { self.link = link }
                }
                let box = LinkBox(link)
                DispatchQueue.main.async { box.link.invalidate() }
            }
        }
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        syncDisplayLinkState()
    }

    func stop() {
        isActive = false
        invalidateDisplayLink()
    }

    func configure(style: LivePetStyle, active: Bool) {
        let styleChanged = self.style != style
        self.style = style
        self.isActive = active
        if styleChanged {
            stateElapsed = 0
            yawnOpen = 0
            stretchAmount = 0
            peekAmount = 0
            blinkClose = 0
        }
        syncDisplayLinkState()
        needsDisplay = true
    }

    func update(state: PetAnimationState, gaze: PetGazeVector, isPaused: Bool) {
        let stateChanged = state != targetState
        let pauseChanged = isPaused != self.isPaused

        if stateChanged {
            targetState = state
            stateElapsed = 0
            if state == .petted && petEnergy <= 0.05 {
                petPhase = 0
            } else if state == .sleeping && sleepEnergy <= 0.15 {
                sleepPhase = 0
            }
        }
        targetGaze = gaze
        self.isPaused = isPaused

        if stateChanged || pauseChanged {
            syncDisplayLinkState()
            if isActive && isPaused {
                needsDisplay = true
            }
        }
    }

    func setSpriteSize(_ size: CGFloat) {
        guard size != spriteSize else { return }
        spriteSize = size
        needsDisplay = true
    }

    private func desiredCadenceTier(reduceMotion: Bool) -> CadenceTier {
        if reduceMotion {
            return .reduceMotion
        }
        if targetState == .sleeping && sleepEnergy > 0.98 {
            return .sleep
        }
        return .high
    }

    private func syncDisplayLinkState(reduceMotion: Bool? = nil) {
        let shouldRun = isActive && !isPaused && window != nil
        guard shouldRun else {
            invalidateDisplayLink()
            return
        }

        let resolvedReduceMotion = reduceMotion ?? NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        isReduceMotion = resolvedReduceMotion
        let desired = desiredCadenceTier(reduceMotion: resolvedReduceMotion)
        if let existing = displayLink {
            if desired != currentCadence {
                applyCadence(desired, to: existing)
            }
            return
        }

        let link = self.displayLink(target: displayLinkProxy, selector: #selector(DisplayLinkProxy.step(_:)))
        applyCadence(desired, to: link)
        link.add(to: .main, forMode: .common)
        displayLink = link
        lastTimestamp = 0
    }

    private func applyCadence(_ tier: CadenceTier, to link: CADisplayLink) {
        currentCadence = tier
        switch tier {
        case .high:
            link.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: 120, preferred: 120)
        case .sleep:
            link.preferredFrameRateRange = CAFrameRateRange(minimum: 20, maximum: 30, preferred: 30)
        case .reduceMotion:
            link.preferredFrameRateRange = CAFrameRateRange(minimum: 15, maximum: 30, preferred: 30)
        }
    }

    private func invalidateDisplayLink() {
        displayLink?.invalidate()
        displayLink = nil
        currentCadence = nil
        lastTimestamp = 0
    }

    private static func damp(_ current: Double, _ target: Double, lambda: Double, dt: Double) -> Double {
        current + (target - current) * (1.0 - exp(-lambda * dt))
    }

    fileprivate func handleDisplayLinkTick(_ link: CADisplayLink) {
        guard isActive && !isPaused else {
            invalidateDisplayLink()
            return
        }

        let now = link.timestamp
        let dt: Double
        if lastTimestamp > 0 {
            dt = min(max(now - lastTimestamp, 1.0 / 240.0), 0.05)
        } else {
            dt = 1.0 / 60.0
        }
        lastTimestamp = now

        elapsedTime += dt
        stateElapsed += dt

        let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        isReduceMotion = reduceMotion
        let motionScale = reduceMotion ? 0.25 : 1.0

        // State energies
        let petTarget = targetState == .petted ? 1.0 : 0.0
        petEnergy = Self.damp(petEnergy, petTarget, lambda: petTarget > petEnergy ? 14.0 : 7.0, dt: dt)
        if petEnergy > 0.01 {
            petPhase += dt
        }

        let sleepTarget = targetState == .sleeping ? 1.0 : 0.0
        sleepEnergy = Self.damp(sleepEnergy, sleepTarget, lambda: 4.5, dt: dt)
        if sleepEnergy > 0.05 {
            sleepPhase += dt
        }

        // Smooth continuous gaze tracking (awake & not actively petted)
        let activeGaze = (!targetState.isSleeping && targetState != .petted)
        let desiredGazeX = activeGaze ? targetGaze.x : 0.0
        let desiredGazeY = activeGaze ? targetGaze.y : 0.0
        gazeX = Self.damp(gazeX, desiredGazeX, lambda: 15.0, dt: dt)
        gazeY = Self.damp(gazeY, desiredGazeY, lambda: 15.0, dt: dt)

        // Smooth eyelid blink (matches PetBehaviorConfig.blinkDuration = 0.16s)
        if targetState == .blink {
            let p = min(1.0, stateElapsed / 0.16)
            blinkClose = sin(p * .pi)
        } else {
            blinkClose = Self.damp(blinkClose, 0.0, lambda: 20.0, dt: dt)
        }

        // Smooth micro-action envelopes (matches PetBehaviorConfig.microActionDuration = 1.6s)
        let yawnTarget = targetState == .yawn ? sin(min(1.0, stateElapsed / 1.6) * .pi) : 0.0
        yawnOpen = Self.damp(yawnOpen, yawnTarget, lambda: 16.0, dt: dt)

        let stretchTarget = targetState == .stretch ? pow(sin(min(1.0, stateElapsed / 1.6) * .pi), 0.72) : 0.0
        stretchAmount = Self.damp(stretchAmount, stretchTarget, lambda: 12.0, dt: dt)

        let peekTarget = targetState == .peek ? sin(min(1.0, stateElapsed / 1.6) * .pi) : 0.0
        peekAmount = Self.damp(peekAmount, peekTarget, lambda: 12.0, dt: dt)

        // Blended breathing
        let awakeBreath = sin(elapsedTime * 2.2)
        let sleepBreath = sin(elapsedTime * 1.75)
        let breath = awakeBreath * (1.0 - sleepEnergy) + sleepBreath * sleepEnergy

        let baseIdleY = (breath * 1.8) * motionScale
        let baseIdleSX = 1.0 + (breath * 0.015) * motionScale
        let baseIdleSY = 1.0 - (breath * 0.015) * motionScale

        let isPudding = (style == .pudding)
        let petBounce = (sin(elapsedTime * 11.5) * 3.0 - 2.0) * petEnergy * motionScale
        let petEarWiggle = sin(elapsedTime * 9.5) * 4.5 * petEnergy * motionScale
        let petScaleBoost = (isPudding ? 0.03 : 0.025) * petEnergy * motionScale
        let petSquish = sin(elapsedTime * 11.5) * (isPudding ? 0.035 : 0.015) * petEnergy * motionScale

        let sleepY = (isPudding ? 9.5 : 9.0) + (sleepBreath * 1.8) * motionScale
        let sleepSX = (isPudding ? 1.075 : 1.055) + (sleepBreath * 0.018) * motionScale
        let sleepSY = (isPudding ? 0.905 : 0.918) - (sleepBreath * 0.018) * motionScale

        let targetY = baseIdleY * (1.0 - sleepEnergy)
            + sleepY * sleepEnergy
            + petBounce
            - yawnOpen * 3.0 * motionScale
            + stretchAmount * (isPudding ? 11.5 : 10.5) * motionScale
            + peekAmount * 36.0 * (reduceMotion ? 0.45 : 1.0)
            + gazeY * 1.1

        let targetSX = baseIdleSX * (1.0 - sleepEnergy)
            + sleepSX * sleepEnergy
            + petScaleBoost - petSquish
            - yawnOpen * (isPudding ? 0.03 : 0.01) * motionScale
            + stretchAmount * (isPudding ? 0.14 : 0.105) * motionScale

        let targetSY = baseIdleSY * (1.0 - sleepEnergy)
            + sleepSY * sleepEnergy
            + petScaleBoost + petSquish
            + yawnOpen * (isPudding ? 0.05 : 0.04) * motionScale
            - stretchAmount * (isPudding ? 0.16 : 0.125) * motionScale

        let targetEarTilt = petEarWiggle
            - stretchAmount * 3.5 * motionScale
            + gazeX * 1.0

        let baseBlush = isPudding ? 0.42 : 0.36
        let peakBlush = isPudding ? 0.65 : 0.62
        let targetBlush = baseBlush + (peakBlush - baseBlush) * max(petEnergy, yawnOpen * 0.85)

        yOffset = Self.damp(yOffset, targetY, lambda: 16.0, dt: dt)
        scaleX = Self.damp(scaleX, targetSX, lambda: 16.0, dt: dt)
        scaleY = Self.damp(scaleY, targetSY, lambda: 16.0, dt: dt)
        earTilt = Self.damp(earTilt, targetEarTilt, lambda: 16.0, dt: dt)
        blushLevel = Self.damp(blushLevel, targetBlush, lambda: 12.0, dt: dt)

        syncDisplayLinkState(reduceMotion: reduceMotion)
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        guard isActive, let ctx = NSGraphicsContext.current?.cgContext else { return }

        let clampedSize = min(spriteSize, bounds.width, bounds.height)
        guard clampedSize > 0 else { return }

        let originX = ((bounds.width - clampedSize) / 2).rounded()
        // Flipped coordinates: y increases downward; align paws flush near bottom edge like PetSpriteView.
        let originY = max(0, min(bounds.height - clampedSize, ((bounds.height - clampedSize) / 2 + 1).rounded()))

        ctx.saveGState()
        ctx.setAllowsAntialiasing(true)
        ctx.setShouldAntialias(true)
        ctx.translateBy(x: originX, y: originY)
        let s = clampedSize / 128.0
        ctx.scaleBy(x: s, y: s)
        ctx.clip(to: CGRect(x: 0, y: 0, width: 128, height: 128))

        switch style {
        case .neko:
            drawNeko(in: ctx)
        case .pudding:
            drawPudding(in: ctx)
        }

        if !isReduceMotion {
            drawFloatingOverlays(in: ctx, glossy: style == .pudding)
        }

        ctx.restoreGState()
    }

    // MARK: - Neko (Minimalist Apple Vector Kitten)

    private func makeRoundedEarPath(tip: CGPoint, left: CGPoint, right: CGPoint, corner: CGFloat) -> CGPath {
        let p = CGMutablePath()
        let pts = [tip, right, left]
        for i in 0..<3 {
            let prev = pts[(i + 2) % 3]
            let curr = pts[i]
            let next = pts[(i + 1) % 3]
            let v1 = CGPoint(x: prev.x - curr.x, y: prev.y - curr.y)
            let v2 = CGPoint(x: next.x - curr.x, y: next.y - curr.y)
            let l1 = max(1, hypot(v1.x, v1.y))
            let l2 = max(1, hypot(v2.x, v2.y))
            let r = min(corner, l1 * 0.42, l2 * 0.42)
            let start = CGPoint(x: curr.x + v1.x / l1 * r, y: curr.y + v1.y / l1 * r)
            let end = CGPoint(x: curr.x + v2.x / l2 * r, y: curr.y + v2.y / l2 * r)
            if i == 0 {
                p.move(to: start)
            } else {
                p.addLine(to: start)
            }
            p.addQuadCurve(to: end, control: curr)
        }
        p.closeSubpath()
        return p
    }

    private func drawNeko(in ctx: CGContext) {
        let cx: CGFloat = 64
        let headCenterY: CGFloat = 78 + CGFloat(yOffset)
        let gx = CGFloat(gazeX) * 6.0
        let gy = CGFloat(gazeY) * 5.0
        let earShift = CGFloat(earTilt)
        let parallaxX = CGFloat(gazeX) * 1.6

        ctx.saveGState()
        ctx.translateBy(x: cx + parallaxX, y: headCenterY)
        ctx.scaleBy(x: CGFloat(scaleX), y: CGFloat(scaleY))

        // Ears (local to head center)
        let earParallax = CGFloat(gazeX) * -1.0
        let leftEar = makeRoundedEarPath(
            tip: CGPoint(x: 28 - cx + earParallax, y: -50 + earShift),
            left: CGPoint(x: 18 - cx, y: -8),
            right: CGPoint(x: 56 - cx, y: -22),
            corner: 10
        )
        let rightEar = makeRoundedEarPath(
            tip: CGPoint(x: 100 - cx + earParallax, y: -50 - earShift),
            left: CGPoint(x: 72 - cx, y: -22),
            right: CGPoint(x: 110 - cx, y: -8),
            corner: 10
        )
        for ear in [leftEar, rightEar] {
            ctx.saveGState()
            ctx.addPath(ear)
            ctx.clip()
            ctx.drawLinearGradient(Self.nekoFurGrad, start: CGPoint(x: 0, y: -52), end: CGPoint(x: 0, y: 38), options: [])
            ctx.restoreGState()
        }

        let leftInner = makeRoundedEarPath(
            tip: CGPoint(x: 31 - cx + earParallax, y: -39 + earShift),
            left: CGPoint(x: 25 - cx, y: -14),
            right: CGPoint(x: 49 - cx, y: -24),
            corner: 6
        )
        let rightInner = makeRoundedEarPath(
            tip: CGPoint(x: 97 - cx + earParallax, y: -39 - earShift),
            left: CGPoint(x: 79 - cx, y: -24),
            right: CGPoint(x: 103 - cx, y: -14),
            corner: 6
        )
        for inner in [leftInner, rightInner] {
            ctx.saveGState()
            ctx.addPath(inner)
            ctx.clip()
            ctx.drawLinearGradient(Self.nekoEarGrad, start: CGPoint(x: 0, y: -40), end: CGPoint(x: 0, y: -12), options: [])
            ctx.restoreGState()
        }

        // Minimalist rounded-bean head silhouette
        ctx.saveGState()
        ctx.translateBy(x: -cx, y: 0)
        ctx.addPath(Self.nekoHeadPath)
        ctx.clip()
        ctx.drawLinearGradient(Self.nekoFurGrad, start: CGPoint(x: cx, y: -34), end: CGPoint(x: cx, y: 34), options: [])
        ctx.setFillColor(Self.nekoGlintColor)
        ctx.fillEllipse(in: CGRect(x: 32, y: -31, width: 64, height: 14))
        ctx.restoreGState()

        // Soft oval cheeks
        ctx.saveGState()
        ctx.setAlpha(CGFloat(blushLevel))
        ctx.setFillColor(Self.nekoCheekBase)
        ctx.fillEllipse(in: CGRect(x: 26 - cx, y: 6, width: 17, height: 10))
        ctx.fillEllipse(in: CGRect(x: 85 - cx, y: 6, width: 17, height: 10))
        ctx.restoreGState()

        // Eyes
        drawNekoEyes(in: ctx, leftX: -20, rightX: 20, ey: -6, gazeX: gx, gazeY: gy)

        // Nose & mouth / smooth yawn
        if yawnOpen > 0.12 {
            let yw = CGFloat(yawnOpen)
            let mw: CGFloat = 10 + 9 * yw
            let mh: CGFloat = 8 + 13 * yw
            let mRect = CGRect(x: -mw / 2, y: 5 - 2 * yw, width: mw, height: mh)
            ctx.setFillColor(Self.nekoMouthBg)
            ctx.fillEllipse(in: mRect)
            ctx.setFillColor(Self.nekoTongue)
            ctx.fillEllipse(in: CGRect(x: mRect.minX + mw * 0.2, y: mRect.maxY - mh * 0.42, width: mw * 0.6, height: mh * 0.36))
        } else {
            ctx.setFillColor(Self.nekoNose)
            ctx.fillEllipse(in: CGRect(x: -4.2, y: 4, width: 8.4, height: 5.5))

            ctx.saveGState()
            ctx.setStrokeColor(Self.nekoSmileStroke)
            ctx.setLineWidth(2.6)
            ctx.setLineCap(.round)
            ctx.move(to: CGPoint(x: -7, y: 12))
            ctx.addQuadCurve(to: CGPoint(x: 0, y: 11.5), control: CGPoint(x: -3.5, y: 16))
            ctx.addQuadCurve(to: CGPoint(x: 7, y: 12), control: CGPoint(x: 3.5, y: 16))
            ctx.strokePath()
            ctx.restoreGState()
        }

        // Cute rounded paws gliding outward on stretch, tucking down during peek
        let pawAlpha = max(0.0, 1.0 - peekAmount * 1.4)
        if pawAlpha > 0.02 {
            let spread = CGFloat(stretchAmount) * 15.0
            let pawY: CGFloat = 30
            ctx.saveGState()
            ctx.setAlpha(CGFloat(pawAlpha))
            for baseX in [-28.0 - spread, 8.0 + spread] {
                let pRect = CGRect(x: baseX, y: pawY, width: 20, height: 14)
                let pp = CGPath(roundedRect: pRect, cornerWidth: 7, cornerHeight: 7, transform: nil)
                ctx.saveGState()
                ctx.addPath(pp)
                ctx.clip()
                ctx.drawLinearGradient(Self.nekoPawGrad, start: CGPoint(x: baseX, y: pRect.minY), end: CGPoint(x: baseX, y: pRect.maxY), options: [])
                ctx.restoreGState()
            }
            ctx.restoreGState()
        }

        ctx.restoreGState()
    }

    private func drawNekoEyes(in ctx: CGContext, leftX: CGFloat, rightX: CGFloat, ey: CGFloat, gazeX: CGFloat, gazeY: CGFloat) {
        let closed = max(blinkClose, max(sleepEnergy, stretchAmount * 0.72))
        let yawnBlend = yawnOpen > 0.30 ? min(1.0, (yawnOpen - 0.30) / 0.28) : 0.0
        let happyBlend = (yawnBlend == 0 && petEnergy > 0.30) ? min(1.0, (petEnergy - 0.30) / 0.28) : 0.0
        let baseAlpha = 1.0 - max(yawnBlend, happyBlend)

        if baseAlpha > 0.02 {
            ctx.saveGState()
            ctx.setAlpha(CGFloat(baseAlpha))
            if closed > 0.78 {
                ctx.setStrokeColor(Self.nekoEyeInk)
                ctx.setLineWidth(4.5)
                ctx.setLineCap(.round)
                let droop = CGFloat(min(1.0, (closed - 0.78) / 0.22)) * 6.0 + 2.0
                for ex in [leftX, rightX] {
                    ctx.move(to: CGPoint(x: ex - 8, y: ey + 3))
                    ctx.addQuadCurve(to: CGPoint(x: ex + 8, y: ey + 3), control: CGPoint(x: ex, y: ey + 3 + droop))
                    ctx.strokePath()
                }
            } else {
                // Open pill eyes with smooth vertical eyelid squeeze on blink/sleep/transition
                let openFactor = CGFloat(max(0.14, 1.0 - closed * 0.92))
                let h = 17.0 * openFactor
                let w: CGFloat = 13.0 + CGFloat(closed) * 2.0
                for ex in [leftX, rightX] {
                    let eRect = CGRect(x: ex - w / 2 + gazeX, y: ey - h / 2 + gazeY + CGFloat(closed) * 2.5, width: w, height: h)
                    ctx.setFillColor(Self.nekoEyeInk)
                    let r = min(w / 2, h / 2)
                    ctx.addPath(CGPath(roundedRect: eRect, cornerWidth: r, cornerHeight: r, transform: nil))
                    ctx.fillPath()
                    if openFactor > 0.42 {
                        let ch = min(4.5, h * 0.48)
                        ctx.setFillColor(Self.whiteCatchlight)
                        ctx.fillEllipse(in: CGRect(x: eRect.minX + 2.5, y: eRect.minY + min(3.0, h * 0.2), width: 4.5, height: ch))
                    }
                }
            }
            ctx.restoreGState()
        }

        if yawnBlend > 0.02 {
            ctx.saveGState()
            ctx.setAlpha(CGFloat(yawnBlend))
            ctx.setStrokeColor(Self.nekoEyeInk)
            ctx.setLineWidth(4.5)
            ctx.setLineCap(.round)
            ctx.setLineJoin(.round)
            ctx.move(to: CGPoint(x: leftX - 7, y: ey - 5))
            ctx.addLine(to: CGPoint(x: leftX + 5, y: ey + 1))
            ctx.addLine(to: CGPoint(x: leftX - 7, y: ey + 7))
            ctx.move(to: CGPoint(x: rightX + 7, y: ey - 5))
            ctx.addLine(to: CGPoint(x: rightX - 5, y: ey + 1))
            ctx.addLine(to: CGPoint(x: rightX + 7, y: ey + 7))
            ctx.strokePath()
            ctx.restoreGState()
        } else if happyBlend > 0.02 {
            ctx.saveGState()
            ctx.setAlpha(CGFloat(happyBlend))
            ctx.setStrokeColor(Self.nekoEyeInk)
            ctx.setLineWidth(4.8)
            ctx.setLineCap(.round)
            for ex in [leftX, rightX] {
                ctx.move(to: CGPoint(x: ex - 8, y: ey + 4))
                ctx.addQuadCurve(to: CGPoint(x: ex + 8, y: ey + 4), control: CGPoint(x: ex, y: ey - 8))
                ctx.strokePath()
            }
            ctx.restoreGState()
        }
    }

    // MARK: - Pudding (Studio-Lit 3D Clay Squishy Mochi Blob)

    private func drawPudding(in ctx: CGContext) {
        let cx: CGFloat = 64
        let bodyCenterY: CGFloat = 80 + CGFloat(yOffset)
        let gx = CGFloat(gazeX) * 6.0
        let gy = CGFloat(gazeY) * 5.0
        let earShift = CGFloat(earTilt)
        let parallaxX = CGFloat(gazeX) * 1.4

        ctx.saveGState()
        ctx.translateBy(x: cx + parallaxX, y: bodyCenterY)
        ctx.scaleBy(x: CGFloat(scaleX), y: CGFloat(scaleY))

        // Soft ambient warm aura lifting 3D clay volume off pure #000000 notch black.
        ctx.drawRadialGradient(
            Self.puddingAuraGrad,
            startCenter: CGPoint(x: 0, y: 2),
            startRadius: 20,
            endCenter: CGPoint(x: 0, y: 2),
            endRadius: 62,
            options: [.drawsBeforeStartLocation]
        )

        // Two plump rounded nub ears
        let leftEarRect = CGRect(x: -40, y: -46 + earShift, width: 30, height: 34)
        let rightEarRect = CGRect(x: 10, y: -46 - earShift, width: 30, height: 34)
        for (rect, angle) in [(leftEarRect, -0.22), (rightEarRect, 0.22)] {
            ctx.saveGState()
            let ecx = rect.midX
            let ecy = rect.midY
            ctx.translateBy(x: ecx, y: ecy)
            ctx.rotate(by: angle)
            ctx.translateBy(x: -ecx, y: -ecy)
            ctx.addEllipse(in: rect)
            ctx.clip()
            ctx.drawRadialGradient(
                Self.puddingBodyGrad,
                startCenter: CGPoint(x: ecx - 6, y: ecy - 10),
                startRadius: 0,
                endCenter: CGPoint(x: ecx, y: ecy + 4),
                endRadius: 26,
                options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
            )
            ctx.drawRadialGradient(
                Self.puddingEarDimpleGrad,
                startCenter: CGPoint(x: ecx, y: ecy + 2),
                startRadius: 0,
                endCenter: CGPoint(x: ecx, y: ecy + 2),
                endRadius: 9,
                options: [.drawsBeforeStartLocation]
            )
            ctx.restoreGState()
        }

        // Main squishy 3D mochi dome
        ctx.saveGState()
        ctx.translateBy(x: -cx, y: 0)
        ctx.addPath(Self.puddingDomePath)
        ctx.clip()

        // Studio key light from upper-left
        ctx.drawRadialGradient(
            Self.puddingBodyGrad,
            startCenter: CGPoint(x: cx - 18 + gx * 0.35, y: -22 + gy * 0.25),
            startRadius: 0,
            endCenter: CGPoint(x: cx + 6, y: 6),
            endRadius: 68,
            options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
        )

        // Caramel pudding cap glaze
        ctx.drawRadialGradient(
            Self.puddingCapGrad,
            startCenter: CGPoint(x: cx, y: -38),
            startRadius: 0,
            endCenter: CGPoint(x: cx, y: -14),
            endRadius: 42,
            options: [.drawsBeforeStartLocation]
        )

        // Warm subsurface coral bounce rim
        ctx.drawLinearGradient(
            Self.puddingBounceGrad,
            start: CGPoint(x: cx, y: 36),
            end: CGPoint(x: cx, y: 16),
            options: []
        )

        // Glossy clay top-left specular oval
        ctx.saveGState()
        ctx.translateBy(x: cx - 20 + gx * 0.4, y: -18 + gy * 0.3)
        ctx.rotate(by: -0.35)
        ctx.drawRadialGradient(
            Self.puddingSpecGrad,
            startCenter: .zero,
            startRadius: 0,
            endCenter: .zero,
            endRadius: 16,
            options: [.drawsBeforeStartLocation]
        )
        ctx.restoreGState()
        ctx.restoreGState()

        // Soft airbrushed blush cheeks
        ctx.saveGState()
        ctx.setAlpha(CGFloat(blushLevel))
        for bx in [-29.0, 29.0] {
            ctx.drawRadialGradient(
                Self.puddingBlushGrad,
                startCenter: CGPoint(x: bx, y: 11),
                startRadius: 0,
                endCenter: CGPoint(x: bx, y: 11),
                endRadius: 13,
                options: [.drawsBeforeStartLocation]
            )
        }
        ctx.restoreGState()

        // 3D glossy dark espresso marble eyes
        drawPuddingEyes(in: ctx, leftX: -19, rightX: 19, ey: -1, gazeX: gx, gazeY: gy)

        // Plump tiny nose & mouth / soft 3D yawn
        if yawnOpen > 0.12 {
            let yw = CGFloat(yawnOpen)
            let mw: CGFloat = 11 + 9 * yw
            let mh: CGFloat = 9 + 13 * yw
            let mRect = CGRect(x: -mw / 2, y: 8 - 2 * yw, width: mw, height: mh)
            ctx.saveGState()
            ctx.addEllipse(in: mRect)
            ctx.clip()
            ctx.drawRadialGradient(
                Self.puddingMouthGrad,
                startCenter: CGPoint(x: mRect.midX, y: mRect.maxY - 3),
                startRadius: 0,
                endCenter: CGPoint(x: mRect.midX, y: mRect.midY),
                endRadius: mw * 0.8,
                options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
            )
            ctx.restoreGState()
        } else {
            ctx.setFillColor(Self.puddingNose)
            ctx.fillEllipse(in: CGRect(x: -4.4, y: 7, width: 8.8, height: 5.8))
            ctx.setFillColor(Self.puddingNoseHighlight)
            ctx.fillEllipse(in: CGRect(x: -2.4, y: 7.8, width: 3.0, height: 1.8))

            ctx.saveGState()
            ctx.setStrokeColor(Self.puddingSmileStroke)
            ctx.setLineWidth(2.6)
            ctx.setLineCap(.round)
            ctx.move(to: CGPoint(x: -6.5, y: 15))
            ctx.addQuadCurve(to: CGPoint(x: 0, y: 14), control: CGPoint(x: -3.2, y: 18.5))
            ctx.addQuadCurve(to: CGPoint(x: 6.5, y: 15), control: CGPoint(x: 3.2, y: 18.5))
            ctx.strokePath()
            ctx.restoreGState()
        }

        ctx.restoreGState()
    }

    private func drawPuddingEyes(in ctx: CGContext, leftX: CGFloat, rightX: CGFloat, ey: CGFloat, gazeX: CGFloat, gazeY: CGFloat) {
        let closed = max(blinkClose, max(sleepEnergy, stretchAmount * 0.72))
        let yawnBlend = yawnOpen > 0.30 ? min(1.0, (yawnOpen - 0.30) / 0.28) : 0.0
        let happyBlend = (yawnBlend == 0 && petEnergy > 0.30) ? min(1.0, (petEnergy - 0.30) / 0.28) : 0.0
        let baseAlpha = 1.0 - max(yawnBlend, happyBlend)

        if baseAlpha > 0.02 {
            ctx.saveGState()
            ctx.setAlpha(CGFloat(baseAlpha))
            if closed > 0.78 {
                ctx.setStrokeColor(Self.puddingLidStroke)
                ctx.setLineWidth(4.5)
                ctx.setLineCap(.round)
                let droop = CGFloat(min(1.0, (closed - 0.78) / 0.22)) * 5.5 + 2.0
                for ex in [leftX, rightX] {
                    ctx.move(to: CGPoint(x: ex - 8, y: ey + 2))
                    ctx.addQuadCurve(to: CGPoint(x: ex + 8, y: ey + 2), control: CGPoint(x: ex, y: ey + 2 + droop))
                    ctx.strokePath()
                }
            } else {
                let openFactor = CGFloat(max(0.16, 1.0 - closed * 0.90))
                let rx: CGFloat = 8.2 + CGFloat(closed) * 0.8
                let ry: CGFloat = 8.2 * openFactor
                for ex in [leftX, rightX] {
                    let eCenter = CGPoint(x: ex + gazeX, y: ey + gazeY + CGFloat(closed) * 2.0)
                    ctx.saveGState()
                    ctx.addEllipse(in: CGRect(x: eCenter.x - rx, y: eCenter.y - ry, width: rx * 2, height: ry * 2))
                    ctx.clip()
                    ctx.drawRadialGradient(
                        Self.puddingMarbleGrad,
                        startCenter: CGPoint(x: eCenter.x - 2.5, y: eCenter.y - 3.0 * openFactor),
                        startRadius: 0,
                        endCenter: eCenter,
                        endRadius: rx * 1.15,
                        options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
                    )
                    ctx.restoreGState()

                    if openFactor > 0.42 {
                        ctx.setFillColor(Self.whiteCatchlight)
                        ctx.fillEllipse(in: CGRect(x: eCenter.x - 4.2, y: eCenter.y - 5.2 * openFactor, width: 4.8, height: 4.2 * openFactor))
                        ctx.setFillColor(Self.warmCatchlight)
                        ctx.fillEllipse(in: CGRect(x: eCenter.x + 1.8, y: eCenter.y + 2.4 * openFactor, width: 2.5, height: 2.5 * openFactor))
                    }
                }
            }
            ctx.restoreGState()
        }

        if yawnBlend > 0.02 {
            ctx.saveGState()
            ctx.setAlpha(CGFloat(yawnBlend))
            ctx.setStrokeColor(Self.puddingLidStroke)
            ctx.setLineWidth(4.4)
            ctx.setLineCap(.round)
            ctx.setLineJoin(.round)
            ctx.move(to: CGPoint(x: leftX - 7, y: ey - 5))
            ctx.addLine(to: CGPoint(x: leftX + 5, y: ey + 1))
            ctx.addLine(to: CGPoint(x: leftX - 7, y: ey + 7))
            ctx.move(to: CGPoint(x: rightX + 7, y: ey - 5))
            ctx.addLine(to: CGPoint(x: rightX - 5, y: ey + 1))
            ctx.addLine(to: CGPoint(x: rightX + 7, y: ey + 7))
            ctx.strokePath()
            ctx.restoreGState()
        } else if happyBlend > 0.02 {
            ctx.saveGState()
            ctx.setAlpha(CGFloat(happyBlend))
            ctx.setStrokeColor(Self.puddingLidStroke)
            ctx.setLineWidth(4.8)
            ctx.setLineCap(.round)
            for ex in [leftX, rightX] {
                ctx.move(to: CGPoint(x: ex - 8, y: ey + 4))
                ctx.addQuadCurve(to: CGPoint(x: ex + 8, y: ey + 4), control: CGPoint(x: ex, y: ey - 8))
                ctx.strokePath()
            }
            ctx.restoreGState()
        }
    }

    // MARK: - Smooth Floating Overlays

    private func drawFloatingOverlays(in ctx: CGContext, glossy: Bool) {
        // Rising floating heart while petted
        if petEnergy > 0.05 {
            let phase = (petPhase / 0.95).truncatingRemainder(dividingBy: 1.0)
            let fadeIn = min(1.0, phase / 0.2)
            let fadeOut = min(1.0, (1.0 - phase) / 0.28)
            let alpha = petEnergy * min(fadeIn, fadeOut)
            if alpha > 0.02 {
                let cy = CGFloat(28.0 - phase * 19.0)
                let cx = CGFloat(64.0 + sin(phase * .pi * 2.0) * 4.5)
                let size = CGFloat((glossy ? 19.5 : 17.5) * (0.78 + 0.28 * sin(min(1.0, phase * 1.4) * .pi * 0.5)))
                ctx.saveGState()
                ctx.setAlpha(CGFloat(alpha))
                drawHeart(in: ctx, cx: cx, cy: cy, size: size, glossy: glossy)
                ctx.restoreGState()
            }
        }

        // Staggered rising Z particles while sleeping
        if sleepEnergy > 0.15 {
            for offset in [0.0, 0.5] {
                let phase = ((sleepPhase / 2.2) + offset).truncatingRemainder(dividingBy: 1.0)
                let fadeIn = min(1.0, phase / 0.22)
                let fadeOut = min(1.0, (1.0 - phase) / 0.26)
                let alpha = sleepEnergy * min(fadeIn, fadeOut)
                if alpha > 0.02 {
                    let x = CGFloat(55.0 + phase * 16.0 + sin(phase * .pi * 2.0) * 2.5)
                    let y = CGFloat(28.0 - phase * 19.0)
                    let size = CGFloat(11.0 + phase * 8.0)
                    ctx.saveGState()
                    ctx.setAlpha(CGFloat(alpha))
                    drawZ(in: ctx, x: x, y: y, size: size, glossy: glossy)
                    ctx.restoreGState()
                }
            }
        }
    }

    private func drawHeart(in ctx: CGContext, cx: CGFloat, cy: CGFloat, size: CGFloat, glossy: Bool) {
        let path = CGMutablePath()
        let s = size
        path.move(to: CGPoint(x: cx, y: cy + s * 0.45))
        path.addCurve(to: CGPoint(x: cx - s * 0.62, y: cy - s * 0.12), control1: CGPoint(x: cx - s * 0.18, y: cy + s * 0.28), control2: CGPoint(x: cx - s * 0.62, y: cy + s * 0.12))
        path.addCurve(to: CGPoint(x: cx, y: cy - s * 0.22), control1: CGPoint(x: cx - s * 0.62, y: cy - s * 0.56), control2: CGPoint(x: cx - s * 0.12, y: cy - s * 0.58))
        path.addCurve(to: CGPoint(x: cx + s * 0.62, y: cy - s * 0.12), control1: CGPoint(x: cx + s * 0.12, y: cy - s * 0.58), control2: CGPoint(x: cx + s * 0.62, y: cy - s * 0.56))
        path.addCurve(to: CGPoint(x: cx, y: cy + s * 0.45), control1: CGPoint(x: cx + s * 0.62, y: cy + s * 0.12), control2: CGPoint(x: cx + s * 0.18, y: cy + s * 0.28))
        path.closeSubpath()

        ctx.saveGState()
        ctx.addPath(path)
        ctx.clip()
        if glossy {
            ctx.drawRadialGradient(
                Self.glossyHeartGrad,
                startCenter: CGPoint(x: cx - s * 0.2, y: cy - s * 0.24),
                startRadius: 0,
                endCenter: CGPoint(x: cx, y: cy),
                endRadius: s * 0.9,
                options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
            )
            ctx.setFillColor(Self.heartHighlight)
            ctx.fillEllipse(in: CGRect(x: cx - s * 0.36, y: cy - s * 0.36, width: s * 0.26, height: s * 0.16))
        } else {
            ctx.drawLinearGradient(
                Self.vectorHeartGrad,
                start: CGPoint(x: cx, y: cy - s * 0.5),
                end: CGPoint(x: cx, y: cy + s * 0.5),
                options: []
            )
        }
        ctx.restoreGState()
    }

    private func drawZ(in ctx: CGContext, x: CGFloat, y: CGFloat, size: CGFloat, glossy: Bool) {
        let lw = glossy ? size * 0.24 : size * 0.20
        ctx.saveGState()
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)
        ctx.setLineWidth(lw)
        ctx.setStrokeColor(glossy ? Self.glossyZColor : Self.vectorZColor)

        ctx.move(to: CGPoint(x: x, y: y))
        ctx.addLine(to: CGPoint(x: x + size, y: y))
        ctx.addLine(to: CGPoint(x: x, y: y + size))
        ctx.addLine(to: CGPoint(x: x + size, y: y + size))
        ctx.strokePath()

        if glossy {
            ctx.setLineWidth(lw * 0.36)
            ctx.setStrokeColor(Self.glossyZHighlight)
            ctx.move(to: CGPoint(x: x + 1.5, y: y - lw * 0.16))
            ctx.addLine(to: CGPoint(x: x + size - 1.5, y: y - lw * 0.16))
            ctx.strokePath()
        }
        ctx.restoreGState()
    }
}

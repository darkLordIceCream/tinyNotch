import AppKit
import TinyNotchCore

@MainActor
final class PetTrackingView: NSView {
    var onMouseEntered: (() -> Void)?
    var onMouseMovedOverPet: (() -> Void)?
    var onMouseExited: (() -> Void)?
    var onMenuRequested: (() -> Void)?

    private var trackingAreaRef: NSTrackingArea?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let existing = trackingAreaRef {
            removeTrackingArea(existing)
        }
        let area = NSTrackingArea(
            rect: .zero,
            options: [.mouseEnteredAndExited, .mouseMoved, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingAreaRef = area
    }

    override func mouseEntered(with event: NSEvent) {
        onMouseEntered?()
    }

    override func mouseMoved(with event: NSEvent) {
        onMouseMovedOverPet?()
    }

    override func mouseExited(with event: NSEvent) {
        onMouseExited?()
    }

    override func mouseDown(with event: NSEvent) {
        if event.modifierFlags.contains(.option) {
            onMenuRequested?()
        } else {
            onMouseMovedOverPet?()
        }
    }

    override func rightMouseDown(with event: NSEvent) {
        onMenuRequested?()
    }
}

@MainActor
final class NotchContentView: NSView {
    private let spriteView: PetSpriteView
    private let livePetView: LiveModernPetView
    let trackingView: PetTrackingView

    private(set) var isLiveHighFPS: Bool = false
    private var placement: NotchPlacement
    private var currentState: PetAnimationState = .idle
    private var currentGaze: PetGazeVector = .zero
    private var currentPaused: Bool = false

    override var isFlipped: Bool { true }

    init(placement: NotchPlacement, cache: SpriteSheetCache) {
        self.placement = placement
        self.spriteView = PetSpriteView(cache: cache, spriteSize: 26)
        self.livePetView = LiveModernPetView(style: cache.descriptor.manifest.liveStyle ?? .neko, spriteSize: 26)
        self.trackingView = PetTrackingView(frame: placement.petLocalRect)
        super.init(frame: NSRect(origin: .zero, size: placement.panelFrame.size))

        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor

        addSubview(spriteView)
        addSubview(livePetView)
        addSubview(trackingView)
        applyPlacementLayout()
        applySkinMode(for: cache)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    func update(placement: NotchPlacement) {
        self.placement = placement
        applyPlacementLayout()
        needsDisplay = true
    }

    func update(state: PetAnimationState, gaze: PetGazeVector, isPaused: Bool) {
        currentState = state
        currentGaze = gaze
        currentPaused = isPaused

        if isLiveHighFPS {
            spriteView.update(state: state, isPaused: true)
            livePetView.update(state: state, gaze: gaze, isPaused: isPaused)
        } else {
            livePetView.update(state: state, gaze: .zero, isPaused: true)
            spriteView.update(state: state, isPaused: isPaused)
        }
    }

    func replaceCache(_ newCache: SpriteSheetCache) {
        applySkinMode(for: newCache)
        update(state: currentState, gaze: currentGaze, isPaused: currentPaused)
    }

    func stop() {
        spriteView.stop()
        livePetView.stop()
    }

    private func applySkinMode(for cache: SpriteSheetCache) {
        if let liveStyle = cache.descriptor.manifest.liveStyle {
            isLiveHighFPS = true
            spriteView.stop()
            spriteView.isHidden = true
            livePetView.isHidden = false
            livePetView.configure(style: liveStyle, active: true)
        } else {
            isLiveHighFPS = false
            livePetView.stop()
            livePetView.isHidden = true
            spriteView.isHidden = false
            spriteView.replaceCache(cache)
        }
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        // Let clicks outside the pet ear/capsule (e.g., transparent shoulder corners over the menu bar) pass through.
        let localPoint = convert(point, from: superview)
        guard placement.petLocalRect.contains(localPoint) else {
            return nil
        }
        return super.hitTest(point)
    }

    override func layout() {
        super.layout()
        applyPlacementLayout()
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        let w = bounds.width
        let h = bounds.height
        guard w > 0, h > 0 else { return }

        // Raw device-space RGB(0,0,0) prevents ColorSync black-point lifting against the physical notch.
        let deviceBlack = NSColor(deviceRed: 0, green: 0, blue: 0, alpha: 1)

        switch placement.mode {
        case let .attached(_, _, _, shoulderRadius):
            let path = Self.makeAttachedPath(
                width: w,
                height: h,
                shoulderRadius: shoulderRadius,
                cornerRadius: placement.cornerRadius
            )
            deviceBlack.setFill()
            path.fill()

        case .floating:
            let insetRect = bounds.insetBy(dx: 0.5, dy: 0.5)
            let radius = min(insetRect.height / 2, insetRect.width / 2)
            let path = NSBezierPath(roundedRect: insetRect, xRadius: radius, yRadius: radius)
            deviceBlack.setFill()
            path.fill()
            NSColor.white.withAlphaComponent(0.14).setStroke()
            path.lineWidth = 1.0
            path.stroke()
        }
    }

    private func applyPlacementLayout() {
        let rect = placement.petLocalRect
        spriteView.frame = rect
        livePetView.frame = rect
        trackingView.frame = rect
        let spriteDim = min(26, max(16, min(rect.width - 6, rect.height - 4)))
        spriteView.setSpriteSize(spriteDim)
        livePetView.setSpriteSize(spriteDim)
    }

    /// Top-left origin (flipped NSView): y = 0 hugs the physical top display bezel.
    private static func makeAttachedPath(
        width w: CGFloat,
        height h: CGFloat,
        shoulderRadius: CGFloat,
        cornerRadius: CGFloat
    ) -> NSBezierPath {
        let r = min(max(0, shoulderRadius), h, w / 2)
        let bodyWidth = max(0, w - 2 * r)
        let c = min(max(0, cornerRadius), max(0, h - r), bodyWidth / 2)

        let path = NSBezierPath()
        // Top-left bezel tip
        path.move(to: NSPoint(x: 0, y: 0))
        // Concave left shoulder hugging the top bezel down into the black wall
        path.curve(
            to: NSPoint(x: r, y: r),
            controlPoint1: NSPoint(x: r * 0.55, y: 0),
            controlPoint2: NSPoint(x: r, y: r * 0.45)
        )
        // Left vertical edge down to bottom-left corner
        path.line(to: NSPoint(x: r, y: h - c))
        path.curve(
            to: NSPoint(x: r + c, y: h),
            controlPoint1: NSPoint(x: r, y: h - c * 0.45),
            controlPoint2: NSPoint(x: r + c * 0.45, y: h)
        )
        // Bottom edge across notch + ear
        path.line(to: NSPoint(x: w - r - c, y: h))
        path.curve(
            to: NSPoint(x: w - r, y: h - c),
            controlPoint1: NSPoint(x: w - r - c * 0.45, y: h),
            controlPoint2: NSPoint(x: w - r, y: h - c * 0.45)
        )
        // Right vertical edge up to concave shoulder
        path.line(to: NSPoint(x: w - r, y: r))
        path.curve(
            to: NSPoint(x: w, y: 0),
            controlPoint1: NSPoint(x: w - r, y: r * 0.45),
            controlPoint2: NSPoint(x: w - r * 0.55, y: 0)
        )
        path.close()
        return path
    }
}

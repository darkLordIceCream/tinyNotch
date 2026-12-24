import AppKit
import TinyNotchCore

@MainActor
final class PetTrackingView: NSView {
    var onMouseEntered: (() -> Void)?
    var onMouseMovedOverPet: (() -> Void)?
    var onMouseExited: (() -> Void)?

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
}

@MainActor
final class NotchContentView: NSView {
    let spriteView: PetSpriteView
    let trackingView: PetTrackingView

    private var placement: NotchPlacement
    private var currentState: PetAnimationState = .idle

    override var isFlipped: Bool { true }

    init(placement: NotchPlacement, cache: SpriteSheetCache) {
        self.placement = placement
        self.spriteView = PetSpriteView(cache: cache, spriteSize: 26)
        self.trackingView = PetTrackingView(frame: placement.petLocalRect)
        super.init(frame: NSRect(origin: .zero, size: placement.panelFrame.size))

        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor

        addSubview(spriteView)
        addSubview(trackingView)
        applyPlacementLayout()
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

    func update(state: PetAnimationState, isPaused: Bool) {
        let stateChanged = state != currentState
        currentState = state
        spriteView.update(state: state, isPaused: isPaused)

        if stateChanged {
            applyPettingScale(active: state == .petted)
        }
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

        switch placement.mode {
        case let .attached(_, _, _, shoulderRadius):
            let path = Self.makeAttachedPath(
                width: w,
                height: h,
                shoulderRadius: shoulderRadius,
                cornerRadius: placement.cornerRadius
            )
            NSColor.black.setFill()
            path.fill()

        case .floating:
            let insetRect = bounds.insetBy(dx: 0.5, dy: 0.5)
            let radius = min(insetRect.height / 2, insetRect.width / 2)
            let path = NSBezierPath(roundedRect: insetRect, xRadius: radius, yRadius: radius)
            NSColor.black.setFill()
            path.fill()
            NSColor.white.withAlphaComponent(0.14).setStroke()
            path.lineWidth = 1.0
            path.stroke()
        }
    }

    private func applyPlacementLayout() {
        let rect = placement.petLocalRect
        spriteView.frame = rect
        trackingView.frame = rect
        let spriteDim = min(26, max(16, min(rect.width - 6, rect.height - 4)))
        spriteView.setSpriteSize(spriteDim)
    }

    private func applyPettingScale(active: Bool) {
        guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion,
              let layer = spriteView.layer else {
            spriteView.layer?.transform = CATransform3DIdentity
            return
        }

        let targetScale: CGFloat = active ? 1.06 : 1.0
        let cx = layer.bounds.midX
        let cy = layer.bounds.midY
        var transform = CATransform3DIdentity
        transform = CATransform3DTranslate(transform, cx, cy, 0)
        transform = CATransform3DScale(transform, targetScale, targetScale, 1)
        transform = CATransform3DTranslate(transform, -cx, -cy, 0)

        CATransaction.begin()
        CATransaction.setAnimationDuration(0.16)
        CATransaction.setAnimationTimingFunction(CAMediaTimingFunction(name: .easeOut))
        layer.transform = transform
        CATransaction.commit()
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

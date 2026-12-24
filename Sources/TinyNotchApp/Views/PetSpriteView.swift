import AppKit
import CoreGraphics
import QuartzCore
import TinyNotchCore

@MainActor
final class PetSpriteView: NSView {
    private let spriteLayer = CALayer()
    private var cache: SpriteSheetCache
    private var currentState: PetAnimationState = .idle
    private var frameCursor: Int = 0
    private var isPaused: Bool = false
    private var isPettingScaled: Bool = false
    private nonisolated(unsafe) var frameTimer: Timer?
    private var spriteSize: CGFloat

    init(cache: SpriteSheetCache, spriteSize: CGFloat = 26) {
        self.cache = cache
        self.spriteSize = spriteSize
        super.init(frame: .zero)

        wantsLayer = true
        layer?.masksToBounds = false

        spriteLayer.contentsGravity = .resizeAspect
        spriteLayer.contentsScale = 2.0
        spriteLayer.anchorPoint = CGPoint(x: 0.5, y: 0.5)
        spriteLayer.actions = [
            "contents": NSNull(),
            "position": NSNull(),
            "bounds": NSNull(),
            "transform": NSNull()
        ]
        layer?.addSublayer(spriteLayer)

        applyRenderingFilter()
        renderCurrentFrame()
        scheduleTimerIfNeeded()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    deinit {
        if let timer = frameTimer {
            if Thread.isMainThread {
                timer.invalidate()
            } else {
                final class TimerBox: @unchecked Sendable {
                    let timer: Timer
                    init(_ timer: Timer) { self.timer = timer }
                }
                let box = TimerBox(timer)
                DispatchQueue.main.async { box.timer.invalidate() }
            }
        }
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        spriteLayer.contentsScale = window?.backingScaleFactor ?? 2.0
    }

    func stop() {
        frameTimer?.invalidate()
        frameTimer = nil
    }

    override func layout() {
        super.layout()
        let clampedSize = min(spriteSize, bounds.width, bounds.height)
        let originX = ((bounds.width - clampedSize) / 2).rounded()
        // Rest paws subtly flush toward the bottom edge of the black ear/capsule.
        let originY = max(0, ((bounds.height - clampedSize) / 2 - 1).rounded())
        spriteLayer.bounds = CGRect(x: 0, y: 0, width: clampedSize, height: clampedSize)
        spriteLayer.position = CGPoint(x: originX + clampedSize / 2, y: originY + clampedSize / 2)
    }

    func update(state: PetAnimationState, isPaused: Bool = false) {
        let stateChanged = state != currentState
        let pauseChanged = isPaused != self.isPaused
        guard stateChanged || pauseChanged else { return }

        if stateChanged {
            currentState = state
            frameCursor = 0
            applyPettingScale(active: state == .petted)
        }
        self.isPaused = isPaused
        renderCurrentFrame()
        scheduleTimerIfNeeded()
    }

    private func applyPettingScale(active: Bool) {
        guard active != isPettingScaled else { return }
        isPettingScaled = active

        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            spriteLayer.transform = CATransform3DIdentity
            return
        }

        let targetScale: CGFloat = active ? 1.06 : 1.0
        let fromTransform = spriteLayer.presentation()?.transform ?? spriteLayer.transform
        let toTransform = CATransform3DMakeScale(targetScale, targetScale, 1.0)
        spriteLayer.transform = toTransform

        let anim = CABasicAnimation(keyPath: "transform")
        anim.fromValue = fromTransform
        anim.toValue = toTransform
        anim.duration = 0.16
        anim.timingFunction = CAMediaTimingFunction(name: .easeOut)
        spriteLayer.add(anim, forKey: "pettingScale")
    }

    func setSpriteSize(_ size: CGFloat) {
        guard size != spriteSize else { return }
        spriteSize = size
        needsLayout = true
    }

    func replaceCache(_ newCache: SpriteSheetCache) {
        cache = newCache
        frameCursor = 0
        applyRenderingFilter()
        renderCurrentFrame()
        scheduleTimerIfNeeded()
    }

    private func applyRenderingFilter() {
        switch cache.descriptor.manifest.rendering {
        case .pixel:
            spriteLayer.magnificationFilter = .nearest
            spriteLayer.minificationFilter = .nearest
        case .smooth:
            spriteLayer.magnificationFilter = .linear
            spriteLayer.minificationFilter = .trilinear
        }
    }

    private func renderCurrentFrame() {
        let clip = cache.descriptor.manifest.clip(for: currentState)
        guard !clip.frames.isEmpty else {
            spriteLayer.contents = nil
            return
        }
        let frameIndex = clip.frames[frameCursor % clip.frames.count]
        if let cgImage = try? cache.frame(at: frameIndex) {
            spriteLayer.contents = cgImage
        }
    }

    private func scheduleTimerIfNeeded() {
        frameTimer?.invalidate()
        frameTimer = nil

        let clip = cache.descriptor.manifest.clip(for: currentState)
        guard !isPaused, clip.frames.count > 1 else {
            return
        }

        let interval = max(0.05, 1.0 / clip.fps)
        let timer = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.advanceFrame()
            }
        }
        timer.tolerance = interval * 0.15
        RunLoop.main.add(timer, forMode: .common)
        frameTimer = timer
    }

    private func advanceFrame() {
        let clip = cache.descriptor.manifest.clip(for: currentState)
        guard clip.frames.count > 1 else {
            frameTimer?.invalidate()
            frameTimer = nil
            return
        }
        if clip.loop {
            frameCursor = (frameCursor + 1) % clip.frames.count
        } else if frameCursor < clip.frames.count - 1 {
            frameCursor += 1
        } else {
            frameTimer?.invalidate()
            frameTimer = nil
            return
        }
        renderCurrentFrame()
    }
}

import AppKit
import CoreGraphics
import QuartzCore
import TinyNotchCore

@MainActor
final class PetSpriteView: NSView {
    private let spriteLayer = CALayer()
    private let cache: SpriteSheetCache
    private var currentState: PetAnimationState = .idle
    private var frameCursor: Int = 0
    private var isPaused: Bool = false
    private nonisolated(unsafe) var frameTimer: Timer?
    private var spriteSize: CGFloat

    init(cache: SpriteSheetCache, spriteSize: CGFloat = 26) {
        self.cache = cache
        self.spriteSize = spriteSize
        super.init(frame: .zero)

        wantsLayer = true
        layer?.masksToBounds = false

        spriteLayer.contentsGravity = .resizeAspect
        spriteLayer.magnificationFilter = .nearest
        spriteLayer.minificationFilter = .nearest
        spriteLayer.contentsScale = 1.0
        spriteLayer.actions = [
            "contents": NSNull(),
            "position": NSNull(),
            "bounds": NSNull()
        ]
        layer?.addSublayer(spriteLayer)

        renderCurrentFrame()
        scheduleTimerIfNeeded()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    deinit {
        frameTimer?.invalidate()
    }

    func stop() {
        frameTimer?.invalidate()
        frameTimer = nil
    }

    override func layout() {
        super.layout()
        let clampedSize = min(spriteSize, bounds.width, bounds.height)
        let originX = (bounds.width - clampedSize) / 2
        // Rest paws subtly flush toward the bottom edge of the black ear/capsule.
        let originY = max(0, (bounds.height - clampedSize) / 2 - 1)
        spriteLayer.frame = CGRect(
            x: originX.rounded(),
            y: originY.rounded(),
            width: clampedSize,
            height: clampedSize
        )
    }

    func update(state: PetAnimationState, isPaused: Bool = false) {
        let stateChanged = state != currentState
        let pauseChanged = isPaused != self.isPaused
        guard stateChanged || pauseChanged else { return }

        if stateChanged {
            currentState = state
            frameCursor = 0
        }
        self.isPaused = isPaused
        renderCurrentFrame()
        scheduleTimerIfNeeded()
    }

    func setSpriteSize(_ size: CGFloat) {
        guard size != spriteSize else { return }
        spriteSize = size
        needsLayout = true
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
            Task { @MainActor [weak self] in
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

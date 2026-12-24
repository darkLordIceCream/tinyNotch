import AppKit
import CoreGraphics
import Foundation
import TinyNotchCore

@MainActor
final class NotchWindowController {
    private let cache: SpriteSheetCache
    private let preferredSide: NotchSide
    private var stateMachine: PetStateMachine
    private var panel: NotchPanel?
    private var contentView: NotchContentView?
    private var currentPlacement: NotchPlacement?
    private var isSystemSleeping: Bool = false

    private nonisolated(unsafe) var tickTimer: Timer?
    private nonisolated(unsafe) var screenObserver: NSObjectProtocol?
    private nonisolated(unsafe) var workspaceObservers: [NSObjectProtocol] = []
    private nonisolated(unsafe) var globalMouseMonitor: Any?
    private nonisolated(unsafe) var localMouseMonitor: Any?
    private var relocateWorkItem: DispatchWorkItem?
    private var lastMouseSampleAt: TimeInterval = 0

    private static let mouseThrottleInterval: TimeInterval = 1.0 / 15.0

    init(cache: SpriteSheetCache, preferredSide: NotchSide) {
        self.cache = cache
        self.preferredSide = preferredSide
        self.stateMachine = PetStateMachine(now: ProcessInfo.processInfo.systemUptime)
    }

    deinit {
        tickTimer?.invalidate()
        if let screenObserver {
            NotificationCenter.default.removeObserver(screenObserver)
        }
        for observer in workspaceObservers {
            NSWorkspace.shared.notificationCenter.removeObserver(observer)
        }
        if let globalMouseMonitor {
            NSEvent.removeMonitor(globalMouseMonitor)
        }
        if let localMouseMonitor {
            NSEvent.removeMonitor(localMouseMonitor)
        }
    }

    static func currentScreenDescriptors() -> [ScreenDescriptor] {
        NSScreen.screens.enumerated().map { index, screen in
            let num = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber
            let displayID = num.map { CGDirectDisplayID($0.uint32Value) } ?? 0
            let isBuiltIn = displayID != 0 ? CGDisplayIsBuiltin(displayID) != 0 : false
            let id = displayID != 0 ? String(displayID) : "screen-\(index)"
            return ScreenDescriptor(
                id: id,
                name: screen.localizedName,
                frame: screen.frame,
                safeAreaTop: screen.safeAreaInsets.top,
                auxiliaryTopLeft: screen.auxiliaryTopLeftArea ?? .zero,
                auxiliaryTopRight: screen.auxiliaryTopRightArea ?? .zero,
                isBuiltIn: isBuiltIn
            )
        }
    }

    func start() {
        applyPlacement()
        installObservers()
        installMouseMonitors()
        startTickTimer()
    }

    func stop() {
        relocateWorkItem?.cancel()
        relocateWorkItem = nil

        tickTimer?.invalidate()
        tickTimer = nil

        if let screenObserver {
            NotificationCenter.default.removeObserver(screenObserver)
            self.screenObserver = nil
        }
        for observer in workspaceObservers {
            NSWorkspace.shared.notificationCenter.removeObserver(observer)
        }
        workspaceObservers.removeAll()

        if let globalMouseMonitor {
            NSEvent.removeMonitor(globalMouseMonitor)
            self.globalMouseMonitor = nil
        }
        if let localMouseMonitor {
            NSEvent.removeMonitor(localMouseMonitor)
            self.localMouseMonitor = nil
        }

        contentView?.spriteView.stop()
        panel?.orderOut(nil)
        panel = nil
        contentView = nil
    }

    private func applyPlacement() {
        let screens = Self.currentScreenDescriptors()
        guard let placement = NotchGeometry.resolve(screens: screens, preferredSide: preferredSide) else {
            panel?.orderOut(nil)
            return
        }

        currentPlacement = placement

        let isFloating: Bool
        if case .floating = placement.mode {
            isFloating = true
        } else {
            isFloating = false
        }

        if let panel, let contentView {
            panel.hasShadow = isFloating
            panel.setFrame(placement.panelFrame, display: true)
            contentView.update(placement: placement)
            contentView.update(state: stateMachine.state, isPaused: isSystemSleeping)
            panel.orderFrontRegardless()
        } else {
            let newPanel = NotchPanel(contentRect: placement.panelFrame)
            newPanel.hasShadow = isFloating

            let newContent = NotchContentView(placement: placement, cache: cache)
            newContent.trackingView.onMouseEntered = { [weak self] in
                self?.handleMouseEnteredPet()
            }
            newContent.trackingView.onMouseMovedOverPet = { [weak self] in
                self?.handleMouseMovedOverPet()
            }
            newContent.trackingView.onMouseExited = { [weak self] in
                self?.handleMouseExitedPet()
            }
            newContent.update(state: stateMachine.state, isPaused: isSystemSleeping)

            newPanel.contentView = newContent
            newPanel.setFrame(placement.panelFrame, display: true)
            newPanel.orderFrontRegardless()

            self.panel = newPanel
            self.contentView = newContent
        }
    }

    private func scheduleRelocate() {
        relocateWorkItem?.cancel()
        let work = DispatchWorkItem { [weak self] in
            Task { @MainActor [weak self] in
                self?.applyPlacement()
            }
        }
        relocateWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2, execute: work)
    }

    private func installObservers() {
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.scheduleRelocate()
            }
        }

        let wsCenter = NSWorkspace.shared.notificationCenter
        let willSleep = wsCenter.addObserver(
            forName: NSWorkspace.willSleepNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.handleSystemWillSleep()
            }
        }
        let didWake = wsCenter.addObserver(
            forName: NSWorkspace.didWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.handleSystemDidWake()
            }
        }
        let screensDidWake = wsCenter.addObserver(
            forName: NSWorkspace.screensDidWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.handleSystemDidWake()
            }
        }
        workspaceObservers = [willSleep, didWake, screensDidWake]
    }

    private func installMouseMonitors() {
        globalMouseMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.mouseMoved]) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.handleGlobalMouseMoved()
            }
        }
        localMouseMonitor = NSEvent.addLocalMonitorForEvents(matching: [.mouseMoved]) { [weak self] event in
            Task { @MainActor [weak self] in
                self?.handleGlobalMouseMoved()
            }
            return event
        }
    }

    private func startTickTimer() {
        tickTimer?.invalidate()
        let timer = Timer(timeInterval: 0.25, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.handleTick()
            }
        }
        timer.tolerance = 0.05
        RunLoop.main.add(timer, forMode: .common)
        tickTimer = timer
    }

    private func handleMouseEnteredPet() {
        let now = ProcessInfo.processInfo.systemUptime
        stateMachine.mouseEnteredPet(now: now)
        syncView()
    }

    private func handleMouseMovedOverPet() {
        let now = ProcessInfo.processInfo.systemUptime
        stateMachine.mouseMovedOverPet(now: now)
        syncView()
    }

    private func handleMouseExitedPet() {
        let now = ProcessInfo.processInfo.systemUptime
        stateMachine.mouseExitedPet(now: now)
        syncView()
    }

    private func handleGlobalMouseMoved() {
        guard !isSystemSleeping, let placement = currentPlacement else { return }
        let now = ProcessInfo.processInfo.systemUptime
        guard now - lastMouseSampleAt >= Self.mouseThrottleInterval else { return }
        lastMouseSampleAt = now

        let mouse = NSEvent.mouseLocation
        let center = placement.petScreenCenter
        // AppKit origin is bottom-left (y upward). Convert to visual screen space (dy > 0 = below cat).
        let dx = Double(mouse.x - center.x)
        let dy = Double(center.y - mouse.y)

        stateMachine.mouseMovedNearby(dx: dx, dy: dy, now: now)
        syncView()
    }

    private func handleTick() {
        guard !isSystemSleeping else { return }
        let now = ProcessInfo.processInfo.systemUptime
        stateMachine.tick(now: now)
        syncView()
    }

    private func handleSystemWillSleep() {
        isSystemSleeping = true
        tickTimer?.invalidate()
        tickTimer = nil
        stateMachine.systemWillSleep(now: ProcessInfo.processInfo.systemUptime)
        syncView()
    }

    private func handleSystemDidWake() {
        isSystemSleeping = false
        stateMachine.systemDidWake(now: ProcessInfo.processInfo.systemUptime)
        syncView()
        startTickTimer()
        scheduleRelocate()
    }

    private func syncView() {
        contentView?.update(state: stateMachine.state, isPaused: isSystemSleeping)
    }
}

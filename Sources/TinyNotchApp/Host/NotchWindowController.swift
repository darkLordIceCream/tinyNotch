import AppKit
import CoreGraphics
import Foundation
import TinyNotchCore

@MainActor
final class NotchWindowController {
    private var cache: SpriteSheetCache
    private let preferences: PetPreferencesStore
    private let availableSkins: [String: LoadedSkinDescriptor]
    private var currentSkinID: String
    private var preferredSide: NotchSide
    private var stateMachine: PetStateMachine
    private var panel: NotchPanel?
    private var contentView: NotchContentView?
    private var overlaySpace: NotchOverlaySpace?
    private let quickMenu = NotchQuickMenuPanel()
    private var currentPlacement: NotchPlacement?
    private var currentScreenFrame: CGRect?
    private var isSystemSleeping: Bool = false

    private nonisolated(unsafe) var tickTimer: Timer?
    private nonisolated(unsafe) var screenObserver: NSObjectProtocol?
    private nonisolated(unsafe) var workspaceObservers: [NSObjectProtocol] = []
    private nonisolated(unsafe) var globalMouseMonitor: Any?
    private nonisolated(unsafe) var localMouseMonitor: Any?
    private var relocateWorkItem: DispatchWorkItem?
    private var lastMouseSampleAt: TimeInterval = 0

    private static let mouseThrottleInterval: TimeInterval = 1.0 / 15.0

    init(
        cache: SpriteSheetCache,
        preferences: PetPreferencesStore,
        availableSkins: [String: LoadedSkinDescriptor],
        initialSkinID: String,
        preferredSide: NotchSide
    ) {
        self.cache = cache
        self.preferences = preferences
        self.availableSkins = availableSkins
        self.currentSkinID = initialSkinID
        self.preferredSide = preferredSide
        self.stateMachine = PetStateMachine(now: ProcessInfo.processInfo.systemUptime)
    }

    deinit {
        final class CleanupBox: @unchecked Sendable {
            let timer: Timer?
            let screenObserver: NSObjectProtocol?
            let workspaceObservers: [NSObjectProtocol]
            let globalMonitor: Any?
            let localMonitor: Any?

            init(
                timer: Timer?,
                screenObserver: NSObjectProtocol?,
                workspaceObservers: [NSObjectProtocol],
                globalMonitor: Any?,
                localMonitor: Any?
            ) {
                self.timer = timer
                self.screenObserver = screenObserver
                self.workspaceObservers = workspaceObservers
                self.globalMonitor = globalMonitor
                self.localMonitor = localMonitor
            }

            func perform() {
                timer?.invalidate()
                if let screenObserver {
                    NotificationCenter.default.removeObserver(screenObserver)
                }
                for observer in workspaceObservers {
                    NSWorkspace.shared.notificationCenter.removeObserver(observer)
                }
                if let globalMonitor {
                    NSEvent.removeMonitor(globalMonitor)
                }
                if let localMonitor {
                    NSEvent.removeMonitor(localMonitor)
                }
            }
        }

        let box = CleanupBox(
            timer: tickTimer,
            screenObserver: screenObserver,
            workspaceObservers: workspaceObservers,
            globalMonitor: globalMouseMonitor,
            localMonitor: localMouseMonitor
        )
        if Thread.isMainThread {
            box.perform()
        } else {
            DispatchQueue.main.async { box.perform() }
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
        stop()
        overlaySpace = NotchOverlaySpace()
        applyPlacement()
        installObservers()
        installMouseMonitors()
        startTickTimer()
    }

    func stop() {
        relocateWorkItem?.cancel()
        relocateWorkItem = nil

        quickMenu.dismiss()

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

        overlaySpace?.invalidate()
        overlaySpace = nil

        contentView?.spriteView.stop()
        panel?.orderOut(nil)
        panel = nil
        contentView = nil
        currentPlacement = nil
        currentScreenFrame = nil
    }

    private func applyPlacement() {
        let screens = Self.currentScreenDescriptors()
        guard let placement = NotchGeometry.resolve(screens: screens, preferredSide: preferredSide) else {
            quickMenu.dismiss()
            currentPlacement = nil
            currentScreenFrame = nil
            panel?.orderOut(nil)
            contentView?.update(state: stateMachine.state, isPaused: true)
            return
        }

        currentPlacement = placement
        currentScreenFrame = screens.first(where: { $0.id == placement.screenID })?.frame ?? screens.first?.frame

        let isFloating: Bool
        if case .floating = placement.mode {
            isFloating = true
        } else {
            isFloating = false
        }

        if let panel, let contentView {
            panel.hasShadow = isFloating
            panel.configureLevel(usingOverlaySpace: overlaySpace != nil)
            panel.setFrame(placement.panelFrame, display: true)
            contentView.update(placement: placement)
            contentView.update(state: stateMachine.state, isPaused: isSystemSleeping)
            panel.orderFrontRegardless()
            overlaySpace?.pinWindow(panel)
        } else {
            let newPanel = NotchPanel(contentRect: placement.panelFrame)
            newPanel.hasShadow = isFloating
            newPanel.configureLevel(usingOverlaySpace: overlaySpace != nil)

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
            newContent.trackingView.onOptionClicked = { [weak self] in
                self?.toggleQuickMenu()
            }
            newContent.update(state: stateMachine.state, isPaused: isSystemSleeping)

            newPanel.contentView = newContent
            newPanel.setFrame(placement.panelFrame, display: true)
            newPanel.orderFrontRegardless()
            overlaySpace?.pinWindow(newPanel)

            self.panel = newPanel
            self.contentView = newContent
        }

        // Synthesize exit if display relocation moved the cat out from under a hovering cursor.
        if stateMachine.isHoveringPet && !placement.hitRect.contains(NSEvent.mouseLocation) {
            stateMachine.mouseExitedPet(now: ProcessInfo.processInfo.systemUptime)
            syncView()
        }
    }

    private func toggleQuickMenu() {
        guard !isSystemSleeping else { return }
        if quickMenu.isVisible {
            quickMenu.dismiss()
            return
        }
        guard let placement = currentPlacement,
              let screenFrame = currentScreenFrame else {
            return
        }

        let orderedSkins = availableSkins.values
            .sorted(by: { lhs, rhs in
                if lhs.manifest.id == "mochi" { return true }
                if rhs.manifest.id == "mochi" { return false }
                return lhs.manifest.name.localizedCaseInsensitiveCompare(rhs.manifest.name) == .orderedAscending
            })
            .map { (id: $0.manifest.id, name: $0.manifest.name) }

        let config = QuickMenuConfiguration(
            currentSide: preferredSide,
            currentSkinID: currentSkinID,
            skins: orderedSkins,
            launchAtLoginEnabled: LaunchAtLoginManager.isEnabled,
            onSelectSide: { [weak self] side in
                self?.switchSide(side)
            },
            onSelectSkin: { [weak self] skinID in
                self?.switchSkin(id: skinID)
            },
            onToggleLaunchAtLogin: {
                LaunchAtLoginManager.toggle()
            },
            onQuit: {
                NSApp.terminate(nil)
            }
        )

        quickMenu.show(
            near: placement.hitRect,
            on: screenFrame,
            configuration: config,
            overlaySpace: overlaySpace
        )
    }

    private func switchSide(_ side: NotchSide) {
        guard side != preferredSide else { return }
        preferredSide = side
        preferences.preferredSide = side
        applyPlacement()
    }

    private func switchSkin(id: String) {
        guard id != currentSkinID, let descriptor = availableSkins[id] else { return }
        do {
            let newCache = try SpriteSheetCache(descriptor: descriptor)
            try newCache.preloadAllFrames()
            self.cache = newCache
            self.currentSkinID = id
            preferences.selectedSkinID = id
            contentView?.spriteView.replaceCache(newCache)
            stateMachine.mouseEnteredPet(now: ProcessInfo.processInfo.systemUptime)
            stateMachine.mouseExitedPet(now: ProcessInfo.processInfo.systemUptime)
            syncView()
        } catch {
            fputs("TinyNotch warning: failed to switch skin to '\(id)': \(error)\n", stderr)
        }
    }

    private func scheduleRelocate() {
        relocateWorkItem?.cancel()
        var workItem: DispatchWorkItem!
        workItem = DispatchWorkItem { [weak self] in
            guard !workItem.isCancelled else { return }
            MainActor.assumeIsolated {
                self?.quickMenu.dismiss()
                self?.applyPlacement()
            }
        }
        relocateWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2, execute: workItem)
    }

    private func installObservers() {
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.scheduleRelocate()
            }
        }

        let wsCenter = NSWorkspace.shared.notificationCenter
        let willSleep = wsCenter.addObserver(
            forName: NSWorkspace.willSleepNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.handleSystemWillSleep()
            }
        }
        let didWake = wsCenter.addObserver(
            forName: NSWorkspace.didWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.handleSystemDidWake()
            }
        }
        let screensDidWake = wsCenter.addObserver(
            forName: NSWorkspace.screensDidWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.handleSystemDidWake()
                self?.scheduleRelocate()
            }
        }
        let activeSpaceDidChange = wsCenter.addObserver(
            forName: NSWorkspace.activeSpaceDidChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, let panel = self.panel else { return }
                panel.orderFrontRegardless()
                self.overlaySpace?.pinWindow(panel)
            }
        }
        workspaceObservers = [willSleep, didWake, screensDidWake, activeSpaceDidChange]
    }

    private func installMouseMonitors() {
        globalMouseMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.mouseMoved]) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.handleGlobalMouseMoved()
            }
        }
        localMouseMonitor = NSEvent.addLocalMonitorForEvents(matching: [.mouseMoved]) { [weak self] event in
            MainActor.assumeIsolated {
                self?.handleGlobalMouseMoved()
            }
            return event
        }
    }

    private func startTickTimer() {
        tickTimer?.invalidate()
        let timer = Timer(timeInterval: 0.25, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.handleTick()
            }
        }
        timer.tolerance = 0.05
        RunLoop.main.add(timer, forMode: .common)
        tickTimer = timer
    }

    private func handleMouseEnteredPet() {
        guard !isSystemSleeping else { return }
        let now = ProcessInfo.processInfo.systemUptime
        stateMachine.mouseEnteredPet(now: now)
        syncView()
    }

    private func handleMouseMovedOverPet() {
        guard !isSystemSleeping else { return }
        let now = ProcessInfo.processInfo.systemUptime
        stateMachine.mouseMovedOverPet(now: now)
        syncView()
    }

    private func handleMouseExitedPet() {
        guard !isSystemSleeping else { return }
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
        // Recover cleanly if macOS dropped mouseExited during Space/fullscreen switches.
        if stateMachine.isHoveringPet && !placement.hitRect.contains(mouse) {
            stateMachine.mouseExitedPet(now: now)
        }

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
        if let placement = currentPlacement,
           stateMachine.isHoveringPet,
           !placement.hitRect.contains(NSEvent.mouseLocation) {
            stateMachine.mouseExitedPet(now: now)
        }
        stateMachine.tick(now: now)
        syncView()
    }

    private func handleSystemWillSleep() {
        isSystemSleeping = true
        quickMenu.dismiss()
        tickTimer?.invalidate()
        tickTimer = nil
        stateMachine.systemWillSleep(now: ProcessInfo.processInfo.systemUptime)
        syncView()
    }

    private func handleSystemDidWake() {
        guard isSystemSleeping else {
            scheduleRelocate()
            return
        }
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

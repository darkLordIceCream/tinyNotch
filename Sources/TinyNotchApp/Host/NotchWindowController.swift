import AppKit
import CoreGraphics
import Foundation
import TinyNotchCore

@MainActor
final class NotchWindowController {
    private var cache: SpriteSheetCache
    private let preferences: PetPreferencesStore
    private var availableSkins: [String: LoadedSkinDescriptor]
    private var currentSkinID: String
    private var preferredSide: NotchSide
    private var stateMachine: PetStateMachine
    private var panel: NotchPanel?
    private var contentView: NotchContentView?
    private var overlaySpace: NotchOverlaySpace?
    private let nativeMenu = NotchNativeMenu()
    private var currentPlacement: NotchPlacement?
    private var isSystemSleeping: Bool = false

    private nonisolated(unsafe) var tickTimer: Timer?
    private nonisolated(unsafe) var screenObserver: NSObjectProtocol?
    private nonisolated(unsafe) var workspaceObservers: [NSObjectProtocol] = []
    private nonisolated(unsafe) var globalMouseMonitor: Any?
    private nonisolated(unsafe) var localMouseMonitor: Any?
    private var relocateWorkItem: DispatchWorkItem?
    private var lastMouseSampleAt: TimeInterval = 0

    private static let pixelMouseThrottleInterval: TimeInterval = 1.0 / 15.0
    private static let liveMouseThrottleInterval: TimeInterval = 1.0 / 60.0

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

        nativeMenu.dismiss()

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

        contentView?.stop()
        panel?.orderOut(nil)
        panel = nil
        contentView = nil
        currentPlacement = nil
    }

    private func applyPlacement() {
        let screens = Self.currentScreenDescriptors()
        guard let placement = NotchGeometry.resolve(screens: screens, preferredSide: preferredSide) else {
            nativeMenu.dismiss()
            currentPlacement = nil
            panel?.orderOut(nil)
            contentView?.update(state: stateMachine.state, gaze: stateMachine.gazeVector, isPaused: true)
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
            panel.configureLevel(usingOverlaySpace: overlaySpace != nil)
            panel.setFrame(placement.panelFrame, display: true)
            contentView.update(placement: placement)
            contentView.update(state: stateMachine.state, gaze: stateMachine.gazeVector, isPaused: isSystemSleeping)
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
            newContent.trackingView.onMenuRequested = { [weak self] in
                self?.showNativeMenu()
            }
            newContent.update(state: stateMachine.state, gaze: stateMachine.gazeVector, isPaused: isSystemSleeping)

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

    private func refreshAvailableSkins() {
        let discovered = SkinLoader.discoverSkins(bundledDirectory: AppResources.bundledSkinsDirectory())
        if !discovered.isEmpty {
            availableSkins = discovered
        }
    }

    private func showNativeMenu() {
        guard !isSystemSleeping, let anchorView = contentView?.trackingView else { return }
        refreshAvailableSkins()

        let skinOrder = ["mochi", "kuro", "shiba", "neko", "pudding"]
        let orderedSkins = availableSkins.values
            .sorted { lhs, rhs in
                let li = skinOrder.firstIndex(of: lhs.manifest.id) ?? Int.max
                let ri = skinOrder.firstIndex(of: rhs.manifest.id) ?? Int.max
                if li != ri { return li < ri }
                return lhs.manifest.name.localizedCaseInsensitiveCompare(rhs.manifest.name) == .orderedAscending
            }
            .map { (id: $0.manifest.id, name: $0.manifest.name, rendering: $0.manifest.rendering, isUserOverride: $0.isUserOverride) }

        let config = NativeMenuConfiguration(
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
            onOpenSkinsDirectory: { [weak self] in
                self?.openSkinsDirectory()
            },
            onToggleLaunchAtLogin: {
                LaunchAtLoginManager.toggle()
            },
            onQuit: {
                NSApp.terminate(nil)
            }
        )

        nativeMenu.show(from: anchorView, configuration: config)
    }

    private func openSkinsDirectory() {
        let url = SkinLoader.defaultUserSkinsDirectory()
        do {
            try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
            NSWorkspace.shared.open(url)
        } catch {
            fputs("TinyNotch warning: failed to open skins directory \(url.path): \(error)\n", stderr)
        }
    }

    private func switchSide(_ side: NotchSide) {
        guard side != preferredSide else { return }
        preferredSide = side
        preferences.preferredSide = side
        applyPlacement()
    }

    private func switchSkin(id: String) {
        guard let descriptor = availableSkins[id],
              id != currentSkinID || descriptor.isUserOverride else {
            return
        }
        do {
            let newCache = try SpriteSheetCache(descriptor: descriptor)
            try newCache.preloadAllFrames()
            self.cache = newCache
            self.currentSkinID = id
            preferences.selectedSkinID = id
            contentView?.replaceCache(newCache)
            let now = ProcessInfo.processInfo.systemUptime
            stateMachine.mouseEnteredPet(now: now)
            stateMachine.mouseExitedPet(now: now)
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
        let interval = (contentView?.isLiveHighFPS ?? false)
            ? Self.liveMouseThrottleInterval
            : Self.pixelMouseThrottleInterval
        guard now - lastMouseSampleAt >= interval else { return }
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
        nativeMenu.dismiss()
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
        contentView?.update(state: stateMachine.state, gaze: stateMachine.gazeVector, isPaused: isSystemSleeping)
    }
}

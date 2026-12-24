import AppKit
import CoreGraphics
import TinyNotchCore

@MainActor
struct QuickMenuConfiguration {
    let currentSide: NotchSide
    let currentSkinID: String
    let skins: [(id: String, name: String)]
    let launchAtLoginEnabled: Bool
    let onSelectSide: (NotchSide) -> Void
    let onSelectSkin: (String) -> Void
    let onToggleLaunchAtLogin: () -> Bool
    let onQuit: () -> Void
}

@MainActor
private final class QuickMenuButton: NSButton {
    var isSelectedOption: Bool = false {
        didSet { updateAppearance() }
    }
    var isDestructive: Bool = false {
        didSet { updateAppearance() }
    }
    var isHovered: Bool = false {
        didSet { updateAppearance() }
    }
    var actionHandler: (() -> Void)?

    private var trackingRef: NSTrackingArea?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        isBordered = false
        wantsLayer = true
        layer?.cornerRadius = 7
        font = NSFont.systemFont(ofSize: 12, weight: .medium)
        alignment = .center
        setButtonType(.momentaryPushIn)
        updateAppearance()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let trackingRef {
            removeTrackingArea(trackingRef)
        }
        let area = NSTrackingArea(
            rect: .zero,
            options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingRef = area
    }

    override func mouseEntered(with event: NSEvent) {
        isHovered = true
    }

    override func mouseExited(with event: NSEvent) {
        isHovered = false
    }

    @objc func triggerAction() {
        actionHandler?()
    }

    private func updateAppearance() {
        let fg: NSColor
        let bg: NSColor

        if isSelectedOption {
            bg = NSColor.white.withAlphaComponent(isHovered ? 0.24 : 0.18)
            fg = NSColor.white
        } else if isDestructive {
            bg = isHovered ? NSColor.systemRed.withAlphaComponent(0.22) : .clear
            fg = isHovered ? NSColor.systemRed : NSColor.white.withAlphaComponent(0.76)
        } else {
            bg = NSColor.white.withAlphaComponent(isHovered ? 0.11 : 0.05)
            fg = NSColor.white.withAlphaComponent(isHovered ? 0.95 : 0.72)
        }

        layer?.backgroundColor = bg.cgColor
        attributedTitle = NSAttributedString(
            string: title,
            attributes: [
                .foregroundColor: fg,
                .font: font ?? NSFont.systemFont(ofSize: 12, weight: .medium)
            ]
        )
    }
}

/// Minimal invisible-by-default quick menu opened ONLY via Option + Click on the cat.
/// Uses a custom non-activating borderless NSPanel (never system NSMenu/.contextMenu).
@MainActor
final class NotchQuickMenuPanel {
    private static let panelWidth: CGFloat = 186

    private var panel: NSPanel?
    private weak var pinnedOverlaySpace: NotchOverlaySpace?
    private nonisolated(unsafe) var globalClickMonitor: Any?
    private nonisolated(unsafe) var localClickMonitor: Any?
    private nonisolated(unsafe) var localKeyMonitor: Any?

    deinit {
        final class MonitorBox: @unchecked Sendable {
            let monitors: [Any]
            init(_ monitors: [Any]) { self.monitors = monitors }
            func remove() { monitors.forEach { NSEvent.removeMonitor($0) } }
        }
        let active = [globalClickMonitor, localClickMonitor, localKeyMonitor].compactMap { $0 }
        guard !active.isEmpty else { return }
        let box = MonitorBox(active)
        if Thread.isMainThread {
            box.remove()
        } else {
            DispatchQueue.main.async { box.remove() }
        }
    }

    var isVisible: Bool {
        panel != nil
    }

    func show(
        near hitRect: CGRect,
        on screenFrame: CGRect,
        configuration: QuickMenuConfiguration,
        overlaySpace: NotchOverlaySpace?
    ) {
        dismiss()

        let contentView = buildContentView(configuration: configuration)
        contentView.layoutSubtreeIfNeeded()
        let contentSize = contentView.fittingSize
        let width = Self.panelWidth
        let height = max(120, contentSize.height)

        let rawX = hitRect.midX - width / 2
        let rawY = hitRect.minY - height - 8
        let clampedX = max(screenFrame.minX + 8, min(rawX, screenFrame.maxX - width - 8))
        let clampedY = max(screenFrame.minY + 8, min(rawY, screenFrame.maxY - height - 8))
        let frame = CGRect(x: clampedX.rounded(), y: clampedY.rounded(), width: width, height: height)

        let newPanel = NSPanel(
            contentRect: frame,
            styleMask: [.borderless, .nonactivatingPanel, .utilityWindow],
            backing: .buffered,
            defer: false
        )
        newPanel.isFloatingPanel = true
        if overlaySpace != nil {
            newPanel.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.mainMenuWindow)) + 4)
        } else {
            newPanel.level = .screenSaver
        }
        newPanel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        newPanel.isOpaque = false
        newPanel.backgroundColor = .clear
        newPanel.hasShadow = true
        newPanel.isMovable = false
        newPanel.hidesOnDeactivate = false
        newPanel.isReleasedWhenClosed = false
        newPanel.contentView = contentView
        newPanel.setFrame(frame, display: true)
        newPanel.orderFrontRegardless()
        overlaySpace?.pinWindow(newPanel)

        self.pinnedOverlaySpace = overlaySpace
        self.panel = newPanel
        installDismissMonitors()
    }

    func dismiss() {
        removeDismissMonitors()

        if let panel {
            pinnedOverlaySpace?.unpinWindow(panel)
            panel.orderOut(nil)
            self.panel = nil
        }
        pinnedOverlaySpace = nil
    }

    private func buildContentView(configuration config: QuickMenuConfiguration) -> NSView {
        let container = NSView(frame: .zero)
        container.translatesAutoresizingMaskIntoConstraints = false
        container.wantsLayer = true
        container.layer?.backgroundColor = NSColor(deviceRed: 0.08, green: 0.08, blue: 0.10, alpha: 0.96).cgColor
        container.layer?.cornerRadius = 12
        container.layer?.borderWidth = 1
        container.layer?.borderColor = NSColor.white.withAlphaComponent(0.14).cgColor

        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 8
        stack.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(stack)

        NSLayoutConstraint.activate([
            container.widthAnchor.constraint(equalToConstant: Self.panelWidth),
            stack.topAnchor.constraint(equalTo: container.topAnchor, constant: 10),
            stack.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -10),
            stack.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 10),
            stack.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -10)
        ])

        // 1. Side toggle row
        stack.addArrangedSubview(makeSectionLabel("位置"))
        let sideRow = NSStackView()
        sideRow.orientation = .horizontal
        sideRow.distribution = .fillEqually
        sideRow.spacing = 6
        sideRow.translatesAutoresizingMaskIntoConstraints = false

        let leftBtn = makeActionButton(title: "左侧", selected: config.currentSide == .left) { [weak self] in
            config.onSelectSide(.left)
            self?.dismiss()
        }
        let rightBtn = makeActionButton(title: "右侧", selected: config.currentSide == .right) { [weak self] in
            config.onSelectSide(.right)
            self?.dismiss()
        }
        sideRow.addArrangedSubview(leftBtn)
        sideRow.addArrangedSubview(rightBtn)
        stack.addArrangedSubview(sideRow)
        sideRow.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true

        // 2. Skin picker grid (rows of 3)
        stack.addArrangedSubview(makeSectionLabel("皮肤"))
        let skinGrid = NSStackView()
        skinGrid.orientation = .vertical
        skinGrid.spacing = 5
        skinGrid.translatesAutoresizingMaskIntoConstraints = false
        var currentRow: NSStackView?
        for (idx, skin) in config.skins.enumerated() {
            if idx % 3 == 0 {
                let row = NSStackView()
                row.orientation = .horizontal
                row.distribution = .fillEqually
                row.spacing = 5
                row.translatesAutoresizingMaskIntoConstraints = false
                skinGrid.addArrangedSubview(row)
                row.widthAnchor.constraint(equalTo: skinGrid.widthAnchor).isActive = true
                currentRow = row
            }
            let btn = makeActionButton(title: skin.name, selected: skin.id == config.currentSkinID) { [weak self] in
                config.onSelectSkin(skin.id)
                self?.dismiss()
            }
            currentRow?.addArrangedSubview(btn)
        }
        stack.addArrangedSubview(skinGrid)
        skinGrid.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true

        // 3. Launch at Login toggle
        let loginTitle = config.launchAtLoginEnabled ? "✓ 开机自启" : "开机自启"
        let loginBtn = makeActionButton(title: loginTitle, selected: config.launchAtLoginEnabled) { [weak self] in
            _ = config.onToggleLaunchAtLogin()
            self?.dismiss()
        }
        loginBtn.alignment = .left
        stack.addArrangedSubview(loginBtn)
        loginBtn.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true

        // Divider
        let divider = NSView()
        divider.translatesAutoresizingMaskIntoConstraints = false
        divider.wantsLayer = true
        divider.layer?.backgroundColor = NSColor.white.withAlphaComponent(0.10).cgColor
        stack.addArrangedSubview(divider)
        divider.heightAnchor.constraint(equalToConstant: 1).isActive = true
        divider.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true

        // 4. Quit button
        let quitBtn = makeActionButton(title: "退出 TinyNotch", selected: false, destructive: true) { [weak self] in
            self?.dismiss()
            config.onQuit()
        }
        stack.addArrangedSubview(quitBtn)
        quitBtn.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true

        return container
    }

    private func makeSectionLabel(_ text: String) -> NSTextField {
        let label = NSTextField(labelWithString: text)
        label.font = NSFont.systemFont(ofSize: 11, weight: .regular)
        label.textColor = NSColor.white.withAlphaComponent(0.48)
        return label
    }

    private func makeActionButton(
        title: String,
        selected: Bool,
        destructive: Bool = false,
        action: @escaping () -> Void
    ) -> QuickMenuButton {
        let btn = QuickMenuButton(frame: .zero)
        btn.title = title
        btn.isSelectedOption = selected
        btn.isDestructive = destructive
        btn.translatesAutoresizingMaskIntoConstraints = false
        btn.heightAnchor.constraint(equalToConstant: 26).isActive = true
        btn.actionHandler = action
        btn.target = btn
        btn.action = #selector(QuickMenuButton.triggerAction)
        return btn
    }

    private func installDismissMonitors() {
        globalClickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.dismissIfOutside()
            }
        }
        localClickMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] event in
            let shouldDismiss = MainActor.assumeIsolated { () -> Bool in
                guard let self, let panel = self.panel else { return false }
                if event.window == panel { return false }
                // Allow PetTrackingView Option+Click to toggle itself directly.
                if event.modifierFlags.contains(.option) { return false }
                self.dismiss()
                return false
            }
            _ = shouldDismiss
            return event
        }
        localKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown]) { [weak self] event in
            if event.keyCode == 53 { // Escape
                MainActor.assumeIsolated {
                    self?.dismiss()
                }
                return nil
            }
            return event
        }
    }

    private func dismissIfOutside() {
        guard let panel else { return }
        if !panel.frame.contains(NSEvent.mouseLocation) {
            dismiss()
        }
    }

    private func removeDismissMonitors() {
        if let globalClickMonitor {
            NSEvent.removeMonitor(globalClickMonitor)
            self.globalClickMonitor = nil
        }
        if let localClickMonitor {
            NSEvent.removeMonitor(localClickMonitor)
            self.localClickMonitor = nil
        }
        if let localKeyMonitor {
            NSEvent.removeMonitor(localKeyMonitor)
            self.localKeyMonitor = nil
        }
    }
}

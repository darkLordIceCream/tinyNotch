import AppKit
import TinyNotchCore

@MainActor
struct NativeMenuConfiguration {
    let currentSide: NotchSide
    let currentSkinID: String
    let skins: [(id: String, name: String, rendering: SkinRenderingMode)]
    let launchAtLoginEnabled: Bool
    let onSelectSide: (NotchSide) -> Void
    let onSelectSkin: (String) -> Void
    let onOpenSkinsDirectory: () -> Void
    let onToggleLaunchAtLogin: () -> Void
    let onQuit: () -> Void
}

@MainActor
private final class MenuItemActionTarget: NSObject {
    private let action: () -> Void

    init(action: @escaping () -> Void) {
        self.action = action
    }

    @objc func invoke() {
        action()
    }
}

/// True Apple native NSMenu with SF Symbols, native vibrancy/liquid glass, and
/// native submenus, triggered by Right-Click or Option + Left-Click on the cat.
@MainActor
final class NotchNativeMenu {
    private var activeTargets: [MenuItemActionTarget] = []
    private var isQuitting = false

    func show(from anchorView: NSView, configuration config: NativeMenuConfiguration) {
        activeTargets.removeAll()
        isQuitting = false

        let menu = NSMenu(title: "TinyNotch")
        menu.autoenablesItems = false

        // Position items
        menu.addItem(makeItem(
            title: "刘海左侧",
            symbol: "sidebar.leading",
            checked: config.currentSide == .left
        ) {
            config.onSelectSide(.left)
        })
        menu.addItem(makeItem(
            title: "刘海右侧",
            symbol: "sidebar.trailing",
            checked: config.currentSide == .right
        ) {
            config.onSelectSide(.right)
        })

        menu.addItem(.separator())

        // Skins submenu
        let skinsItem = NSMenuItem(title: "皮肤", action: nil, keyEquivalent: "")
        skinsItem.image = symbolImage("pawprint.fill")
        let skinsMenu = NSMenu(title: "皮肤")
        skinsMenu.autoenablesItems = false

        for skin in config.skins {
            let label = Self.displayLabel(for: skin)
            let symbol = skin.rendering == .smooth ? "sparkles" : "square.grid.2x2"
            skinsMenu.addItem(makeItem(
                title: label,
                symbol: symbol,
                checked: skin.id == config.currentSkinID
            ) {
                config.onSelectSkin(skin.id)
            })
        }

        skinsMenu.addItem(.separator())
        skinsMenu.addItem(makeItem(
            title: "打开皮肤目录…",
            symbol: "folder",
            checked: false
        ) {
            config.onOpenSkinsDirectory()
        })

        skinsItem.submenu = skinsMenu
        menu.addItem(skinsItem)

        menu.addItem(.separator())

        // Launch at Login
        menu.addItem(makeItem(
            title: "开机自启",
            symbol: "power",
            checked: config.launchAtLoginEnabled
        ) {
            config.onToggleLaunchAtLogin()
        })

        menu.addItem(.separator())

        // Quit
        menu.addItem(makeItem(
            title: "退出 TinyNotch",
            symbol: "xmark.circle",
            checked: false
        ) { [weak self] in
            self?.isQuitting = true
            config.onQuit()
        })

        let ownPID = ProcessInfo.processInfo.processIdentifier
        let previousApp = NSWorkspace.shared.frontmostApplication.flatMap {
            $0.processIdentifier == ownPID ? nil : $0
        }

        // Temporarily activate so NSMenu's modal tracking loop never flashes/dismisses on nonactivatingPanel.
        NSApp.activate()
        // PetTrackingView is unflipped (y = 0 is bottom edge of ear), so y = -6 opens cleanly below the cat.
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: -6), in: anchorView)

        activeTargets.removeAll()
        if !isQuitting {
            previousApp?.activate()
        }
    }

    private func makeItem(
        title: String,
        symbol: String,
        checked: Bool,
        action: @escaping () -> Void
    ) -> NSMenuItem {
        let target = MenuItemActionTarget(action: action)
        activeTargets.append(target)
        let item = NSMenuItem(title: title, action: #selector(MenuItemActionTarget.invoke), keyEquivalent: "")
        item.target = target
        item.state = checked ? .on : .off
        item.image = symbolImage(symbol)
        return item
    }

    private func symbolImage(_ name: String) -> NSImage? {
        let image = NSImage(systemSymbolName: name, accessibilityDescription: nil)
        let config = NSImage.SymbolConfiguration(pointSize: 13, weight: .regular)
        return image?.withSymbolConfiguration(config)
    }

    private static func displayLabel(for skin: (id: String, name: String, rendering: SkinRenderingMode)) -> String {
        switch skin.id {
        case "mochi": return "Mochi · 像素猫"
        case "kuro": return "Kuro · 黑猫"
        case "shiba": return "Shiba · 柴犬"
        case "neko": return "Neko · 现代矢量"
        case "pudding": return "Pudding · 3D 黏土"
        default:
            let style = skin.rendering == .smooth ? "高清" : "像素"
            return "\(skin.name) · \(style)"
        }
    }
}

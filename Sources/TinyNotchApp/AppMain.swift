import AppKit
import Foundation
import TinyNotchCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var windowController: NotchWindowController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let side = NotchSide.parse(ProcessInfo.processInfo.environment["TINYNOTCH_SIDE"])
        let skins = SkinLoader.discoverSkins(bundledDirectory: AppResources.bundledSkinsDirectory())
        guard let mochi = skins["mochi"] ?? skins.values.sorted(by: { $0.manifest.id < $1.manifest.id }).first else {
            fputs("TinyNotch error: no valid skins found.\n", stderr)
            NSApp.terminate(nil)
            return
        }

        do {
            let cache = try SpriteSheetCache(descriptor: mochi)
            let controller = NotchWindowController(cache: cache, preferredSide: side)
            self.windowController = controller
            controller.start()
        } catch {
            fputs("TinyNotch error: failed to load skin '\(mochi.manifest.id)': \(error)\n", stderr)
            NSApp.terminate(nil)
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        windowController?.stop()
        windowController = nil
    }
}

@MainActor
@main
struct AppMain {
    static func main() {
        if CommandLine.arguments.contains("--self-check") {
            let exitCode = runSelfCheck()
            exit(exitCode)
        }

        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.setActivationPolicy(.accessory)
        app.delegate = delegate
        withExtendedLifetime(delegate) {
            app.run()
        }
    }

    private static func runSelfCheck() -> Int32 {
        let side = NotchSide.parse(ProcessInfo.processInfo.environment["TINYNOTCH_SIDE"])
        let screens = NotchWindowController.currentScreenDescriptors()
        let placement = NotchGeometry.resolve(screens: screens, preferredSide: side)

        let bundledDir = AppResources.bundledSkinsDirectory()
        let skins = SkinLoader.discoverSkins(bundledDirectory: bundledDir)

        guard let mochi = skins["mochi"] else {
            printJSON([
                "ok": false,
                "version": TinyNotchVersion.current,
                "error": "Missing required 'mochi' skin",
                "bundledSkinsDirectory": bundledDir?.path ?? NSNull()
            ])
            return 1
        }

        do {
            let cache = try SpriteSheetCache(descriptor: mochi)
            try cache.preloadAllFrames()

            let screensJSON: [[String: Any]] = screens.map { s in
                [
                    "id": s.id,
                    "name": s.name,
                    "isBuiltIn": s.isBuiltIn,
                    "hasPlausibleNotch": s.hasPlausibleNotch,
                    "frame": rectDict(s.frame),
                    "safeAreaTop": s.safeAreaTop
                ]
            }

            let placementJSON: Any
            if let placement {
                placementJSON = [
                    "screenID": placement.screenID,
                    "mode": placement.mode.modeName,
                    "side": placement.side?.rawValue ?? NSNull(),
                    "panelFrame": rectDict(placement.panelFrame),
                    "petLocalRect": rectDict(placement.petLocalRect)
                ]
            } else {
                placementJSON = NSNull()
            }

            printJSON([
                "ok": true,
                "version": TinyNotchVersion.current,
                "side": side.rawValue,
                "screens": screensJSON,
                "placement": placementJSON,
                "skin": [
                    "id": mochi.manifest.id,
                    "name": mochi.manifest.name,
                    "sheetWidth": cache.sheetWidth,
                    "sheetHeight": cache.sheetHeight,
                    "frameCount": cache.frameCount,
                    "isUserOverride": mochi.isUserOverride
                ]
            ])
            return 0
        } catch {
            printJSON([
                "ok": false,
                "version": TinyNotchVersion.current,
                "error": error.localizedDescription
            ])
            return 1
        }
    }

    private static func rectDict(_ rect: CGRect) -> [String: CGFloat] {
        [
            "x": rect.origin.x,
            "y": rect.origin.y,
            "width": rect.size.width,
            "height": rect.size.height
        ]
    }

    private static func printJSON(_ payload: [String: Any]) {
        if let data = try? JSONSerialization.data(withJSONObject: payload, options: [.sortedKeys]),
           let json = String(data: data, encoding: .utf8) {
            print(json)
        } else {
            print("{\"ok\":false,\"error\":\"Failed to encode self-check JSON\"}")
        }
    }
}

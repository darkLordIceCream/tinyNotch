import AppKit
import Foundation
import TinyNotchCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var windowController: NotchWindowController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let preferences = PetPreferencesStore()
        let side = preferences.resolvedSide(environmentOverride: ProcessInfo.processInfo.environment["TINYNOTCH_SIDE"])
        let bundledDir = AppResources.bundledSkinsDirectory()
        let mergedSkins = SkinLoader.discoverSkins(bundledDirectory: bundledDir)
        let bundledSkins = SkinLoader.discoverSkins(bundledDirectory: bundledDir, userDirectory: nil)

        let preferredID = preferences.selectedSkinID
        let preferredDescriptor = mergedSkins[preferredID] ?? mergedSkins["mochi"]
        let fallbackDescriptor = bundledSkins[preferredID] ?? bundledSkins["mochi"]

        guard let (resolvedID, cache) = loadBestSkinCache(
            preferred: preferredDescriptor,
            fallback: fallbackDescriptor
        ) else {
            fputs("TinyNotch error: no valid skin could be loaded.\n", stderr)
            NSApp.terminate(nil)
            return
        }

        let controller = NotchWindowController(
            cache: cache,
            preferences: preferences,
            availableSkins: mergedSkins,
            initialSkinID: resolvedID,
            preferredSide: side
        )
        self.windowController = controller
        controller.start()
    }

    func applicationWillTerminate(_ notification: Notification) {
        windowController?.stop()
        windowController = nil
    }

    private func loadBestSkinCache(
        preferred: LoadedSkinDescriptor?,
        fallback: LoadedSkinDescriptor?
    ) -> (String, SpriteSheetCache)? {
        if let preferred {
            do {
                let cache = try SpriteSheetCache(descriptor: preferred)
                try cache.preloadAllFrames()
                return (preferred.manifest.id, cache)
            } catch {
                fputs("TinyNotch warning: failed to load skin '\(preferred.manifest.id)' (userOverride=\(preferred.isUserOverride)): \(error)\n", stderr)
            }
        }

        guard let fallback, fallback != preferred else {
            return nil
        }

        do {
            let cache = try SpriteSheetCache(descriptor: fallback)
            try cache.preloadAllFrames()
            fputs("TinyNotch warning: fell back to bundled '\(fallback.manifest.id)' skin.\n", stderr)
            return (fallback.manifest.id, cache)
        } catch {
            fputs("TinyNotch error: failed to load fallback bundled skin '\(fallback.manifest.id)': \(error)\n", stderr)
            return nil
        }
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
        // Exclude user override directory so verify.sh remains deterministic against bundled assets.
        let skins = SkinLoader.discoverSkins(bundledDirectory: bundledDir, userDirectory: nil)

        guard let mochi = skins["mochi"] else {
            printJSON([
                "ok": false,
                "version": TinyNotchVersion.current,
                "error": "Missing required bundled 'mochi' skin",
                "bundledSkinsDirectory": bundledDir?.path ?? NSNull()
            ])
            return 1
        }

        do {
            let cache = try SpriteSheetCache(descriptor: mochi)
            try cache.preloadAllFrames()

            var validatedSkins: [[String: Any]] = []
            for key in skins.keys.sorted() {
                guard let descriptor = skins[key] else { continue }
                let skinCache = try SpriteSheetCache(descriptor: descriptor)
                try skinCache.preloadAllFrames()
                validatedSkins.append([
                    "id": descriptor.manifest.id,
                    "name": descriptor.manifest.name,
                    "rendering": descriptor.manifest.rendering.rawValue,
                    "liveStyle": descriptor.manifest.liveStyle?.rawValue ?? NSNull(),
                    "sheetWidth": skinCache.sheetWidth,
                    "sheetHeight": skinCache.sheetHeight,
                    "frameCount": skinCache.frameCount
                ])
            }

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
                "overlaySpaceAvailable": NotchOverlaySpace.probeSymbolsAvailable(),
                "screens": screensJSON,
                "placement": placementJSON,
                "availableSkins": validatedSkins,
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

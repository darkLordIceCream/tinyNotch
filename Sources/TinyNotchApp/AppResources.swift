import Foundation

enum AppResources {
    static let resourceBundleName = "TinyNotch_TinyNotchApp.bundle"

    static func bundledSkinsDirectory() -> URL? {
        var candidateRoots: [URL] = []

        if let resourceURL = Bundle.main.resourceURL {
            candidateRoots.append(resourceURL.appendingPathComponent(resourceBundleName, isDirectory: true))
        }
        candidateRoots.append(Bundle.main.bundleURL.appendingPathComponent(resourceBundleName, isDirectory: true))

        if let found = findSkinsDirectory(in: candidateRoots) {
            return found
        }

        // Only evaluate Bundle.module as a last resort, since SwiftPM's generated accessor traps if absent.
        #if SWIFT_PACKAGE
        if let spmResourceURL = Bundle.module.resourceURL,
           let found = findSkinsDirectory(in: [spmResourceURL]) {
            return found
        }
        #endif

        return nil
    }

    private static func findSkinsDirectory(in roots: [URL]) -> URL? {
        let fm = FileManager.default
        for root in roots {
            let direct = root.appendingPathComponent("Skins", isDirectory: true)
            if fm.fileExists(atPath: direct.path) {
                return direct
            }
            let nested = root
                .appendingPathComponent("Resources", isDirectory: true)
                .appendingPathComponent("Skins", isDirectory: true)
            if fm.fileExists(atPath: nested.path) {
                return nested
            }
        }
        return nil
    }
}

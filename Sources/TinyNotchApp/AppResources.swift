import Foundation

enum AppResources {
    static let resourceBundleName = "TinyNotch_TinyNotchApp.bundle"

    static func bundledSkinsDirectory() -> URL? {
        var candidateRoots: [URL] = []

        if let resourceURL = Bundle.main.resourceURL {
            candidateRoots.append(resourceURL.appendingPathComponent(resourceBundleName, isDirectory: true))
        }
        candidateRoots.append(Bundle.main.bundleURL.appendingPathComponent(resourceBundleName, isDirectory: true))

        #if SWIFT_PACKAGE
        if let spmResourceURL = Bundle.module.resourceURL {
            candidateRoots.append(spmResourceURL)
        }
        #endif

        let fm = FileManager.default
        for root in candidateRoots {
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

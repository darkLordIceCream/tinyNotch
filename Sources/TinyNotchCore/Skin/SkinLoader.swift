import Foundation

public struct LoadedSkinDescriptor: Sendable, Equatable {
    public let manifest: SkinManifest
    public let directoryURL: URL
    public let spriteSheetURL: URL
    public let isUserOverride: Bool

    public init(
        manifest: SkinManifest,
        directoryURL: URL,
        spriteSheetURL: URL,
        isUserOverride: Bool
    ) {
        self.manifest = manifest
        self.directoryURL = directoryURL
        self.spriteSheetURL = spriteSheetURL
        self.isUserOverride = isUserOverride
    }
}

public enum SkinLoaderError: Error, LocalizedError, Equatable {
    case invalidManifest(String)
    case missingSpriteSheet(String)
    case missingRequiredClip(String)
    case invalidFrameIndex(clip: String, index: Int)
    case skinNotFound(String)

    public var errorDescription: String? {
        switch self {
        case let .invalidManifest(msg): return "Invalid skin manifest: \(msg)"
        case let .missingSpriteSheet(path): return "Missing spritesheet.png at \(path)"
        case let .missingRequiredClip(key): return "Missing required animation clip '\(key)'"
        case let .invalidFrameIndex(clip, index): return "Invalid frame index \(index) in clip '\(clip)'"
        case let .skinNotFound(id): return "Skin '\(id)' not found"
        }
    }
}

public enum SkinLoader {
    public static let manifestFilename = "pet.json"
    public static let spriteSheetFilename = "spritesheet.png"

    public static func defaultUserSkinsDirectory() -> URL {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support", isDirectory: true)
        return appSupport
            .appendingPathComponent("tinyNotch", isDirectory: true)
            .appendingPathComponent("Skins", isDirectory: true)
    }

    public static func decodeAndValidate(data: Data) throws -> SkinManifest {
        let manifest: SkinManifest
        do {
            manifest = try JSONDecoder().decode(SkinManifest.self, from: data)
        } catch {
            throw SkinLoaderError.invalidManifest(error.localizedDescription)
        }

        guard !manifest.id.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw SkinLoaderError.invalidManifest("id must not be empty")
        }
        guard manifest.frameWidth > 0, manifest.frameHeight > 0 else {
            throw SkinLoaderError.invalidManifest("frameWidth and frameHeight must be > 0")
        }
        guard manifest.columns > 0 else {
            throw SkinLoaderError.invalidManifest("columns must be > 0")
        }
        guard manifest.pixelScale > 0 else {
            throw SkinLoaderError.invalidManifest("pixelScale must be > 0")
        }

        for required in SkinManifest.requiredClipKeys {
            guard let clip = manifest.animations[required], !clip.frames.isEmpty else {
                throw SkinLoaderError.missingRequiredClip(required)
            }
        }

        for (clipKey, clip) in manifest.animations {
            guard clip.fps > 0 else {
                throw SkinLoaderError.invalidManifest("fps for clip '\(clipKey)' must be > 0")
            }
            guard !clip.frames.isEmpty else {
                throw SkinLoaderError.invalidManifest("clip '\(clipKey)' must contain at least one frame")
            }
            for idx in clip.frames where idx < 0 {
                throw SkinLoaderError.invalidFrameIndex(clip: clipKey, index: idx)
            }
        }

        return manifest
    }

    public static func loadSkin(from directoryURL: URL, isUserOverride: Bool) throws -> LoadedSkinDescriptor {
        let manifestURL = directoryURL.appendingPathComponent(manifestFilename)
        let spriteURL = directoryURL.appendingPathComponent(spriteSheetFilename)

        guard FileManager.default.fileExists(atPath: spriteURL.path) else {
            throw SkinLoaderError.missingSpriteSheet(spriteURL.path)
        }

        let data = try Data(contentsOf: manifestURL)
        let manifest = try decodeAndValidate(data: data)

        return LoadedSkinDescriptor(
            manifest: manifest,
            directoryURL: directoryURL,
            spriteSheetURL: spriteURL,
            isUserOverride: isUserOverride
        )
    }

    /// Discovers skins from bundled directory and user override directory.
    /// User skins with matching `id` take precedence over bundled skins.
    public static func discoverSkins(
        bundledDirectory: URL?,
        userDirectory: URL? = defaultUserSkinsDirectory()
    ) -> [String: LoadedSkinDescriptor] {
        var result: [String: LoadedSkinDescriptor] = [:]

        if let bundledDirectory {
            for skin in scanDirectory(bundledDirectory, isUserOverride: false) {
                result[skin.manifest.id] = skin
            }
        }

        if let userDirectory {
            for skin in scanDirectory(userDirectory, isUserOverride: true) {
                result[skin.manifest.id] = skin
            }
        }

        return result
    }

    private static func scanDirectory(_ root: URL, isUserOverride: Bool) -> [LoadedSkinDescriptor] {
        let fm = FileManager.default
        guard let children = try? fm.contentsOfDirectory(
            at: root,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) else {
            return []
        }

        var found: [LoadedSkinDescriptor] = []
        for url in children.sorted(by: { $0.lastPathComponent < $1.lastPathComponent }) {
            let isDir = (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
            guard isDir else { continue }
            if let descriptor = try? loadSkin(from: url, isUserOverride: isUserOverride) {
                found.append(descriptor)
            }
        }
        return found
    }
}

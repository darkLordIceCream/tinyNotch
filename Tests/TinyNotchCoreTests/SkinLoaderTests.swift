import Foundation
import Testing
@testable import TinyNotchCore

@Suite("SkinLoader")
struct SkinLoaderTests {
    private let validJSON = """
    {
      "id": "mochi",
      "name": "Mochi",
      "frameWidth": 20,
      "frameHeight": 20,
      "columns": 5,
      "pixelScale": 1.0,
      "animations": {
        "idle": { "frames": [0, 1], "fps": 2.0, "loop": true },
        "petted": { "frames": [8, 9], "fps": 5.0, "loop": true },
        "sleep": { "frames": [10, 11], "fps": 1.5, "loop": true }
      }
    }
    """

    @Test("Valid manifest decodes and falls back cleanly for missing glance clips")
    func validManifestAndFallback() throws {
        let manifest = try SkinLoader.decodeAndValidate(data: Data(validJSON.utf8))
        #expect(manifest.id == "mochi")
        #expect(manifest.frameWidth == 20)
        #expect(manifest.columns == 5)
        #expect(manifest.rendering == .pixel)
        #expect(manifest.clip(for: .glancing(.left)) == manifest.animations["idle"])
        #expect(manifest.clip(for: .yawn) == manifest.animations["idle"])
        #expect(manifest.clip(for: .stretch) == manifest.animations["idle"])
        #expect(manifest.clip(for: .peek) == manifest.animations["idle"])
        #expect(manifest.clip(for: .sleeping) == manifest.animations["sleep"])
    }

    @Test("Missing required clip fails validation")
    func missingRequiredClipThrows() {
        let broken = """
        {
          "id": "broken",
          "name": "Broken",
          "frameWidth": 20,
          "frameHeight": 20,
          "columns": 2,
          "pixelScale": 1.0,
          "animations": {
            "idle": { "frames": [0], "fps": 2.0, "loop": true }
          }
        }
        """
        #expect(throws: SkinLoaderError.missingRequiredClip("petted")) {
            try SkinLoader.decodeAndValidate(data: Data(broken.utf8))
        }
    }

    @Test("Negative frame index fails validation")
    func negativeFrameIndexThrows() {
        let broken = """
        {
          "id": "neg",
          "name": "Neg",
          "frameWidth": 20,
          "frameHeight": 20,
          "columns": 2,
          "pixelScale": 1.0,
          "animations": {
            "idle": { "frames": [-1], "fps": 2.0, "loop": true },
            "petted": { "frames": [0], "fps": 4.0, "loop": true },
            "sleep": { "frames": [0], "fps": 1.5, "loop": true }
          }
        }
        """
        #expect(throws: SkinLoaderError.invalidFrameIndex(clip: "idle", index: -1)) {
            try SkinLoader.decodeAndValidate(data: Data(broken.utf8))
        }
    }

    @Test("User skin directory overrides bundled skin with same id")
    func userOverridePrecedence() throws {
        let fm = FileManager.default
        let tempRoot = fm.temporaryDirectory.appendingPathComponent("tinynotch-skin-test-\(UUID().uuidString)")
        defer { try? fm.removeItem(at: tempRoot) }

        let bundledDir = tempRoot.appendingPathComponent("bundled/mochi", isDirectory: true)
        let userDir = tempRoot.appendingPathComponent("user/mochi", isDirectory: true)
        try fm.createDirectory(at: bundledDir, withIntermediateDirectories: true)
        try fm.createDirectory(at: userDir, withIntermediateDirectories: true)

        try Data(validJSON.utf8).write(to: bundledDir.appendingPathComponent("pet.json"))
        try Data([0x89, 0x50]).write(to: bundledDir.appendingPathComponent("spritesheet.png"))

        let overrideJSON = validJSON.replacingOccurrences(of: "\"name\": \"Mochi\"", with: "\"name\": \"Mochi Custom\"")
        try Data(overrideJSON.utf8).write(to: userDir.appendingPathComponent("pet.json"))
        try Data([0x89, 0x50]).write(to: userDir.appendingPathComponent("spritesheet.png"))

        let discovered = SkinLoader.discoverSkins(
            bundledDirectory: tempRoot.appendingPathComponent("bundled"),
            userDirectory: tempRoot.appendingPathComponent("user")
        )
        #expect(discovered["mochi"]?.manifest.name == "Mochi Custom")
        #expect(discovered["mochi"]?.isUserOverride == true)
    }

    @Test("Explicit smooth rendering mode decodes accurately")
    func smoothRenderingModeDecodes() throws {
        let smoothJSON = """
        {
          "id": "neko",
          "name": "Neko",
          "frameWidth": 128,
          "frameHeight": 128,
          "columns": 5,
          "pixelScale": 1.0,
          "rendering": "smooth",
          "animations": {
            "idle": { "frames": [0], "fps": 2.0, "loop": true },
            "petted": { "frames": [0], "fps": 4.0, "loop": true },
            "sleep": { "frames": [0], "fps": 1.5, "loop": true }
          }
        }
        """
        let manifest = try SkinLoader.decodeAndValidate(data: Data(smoothJSON.utf8))
        #expect(manifest.rendering == .smooth)
    }
}

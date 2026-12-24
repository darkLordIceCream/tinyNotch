import CoreGraphics
import Foundation
import ImageIO
import TinyNotchCore

@MainActor
final class SpriteSheetCache {
    enum LoadError: Error, LocalizedError {
        case unreadableImage(String)
        case emptySheet(String)
        case invalidFrameRect(index: Int)

        var errorDescription: String? {
            switch self {
            case let .unreadableImage(path): return "Unable to decode spritesheet at \(path)"
            case let .emptySheet(path): return "Spritesheet has zero dimensions at \(path)"
            case let .invalidFrameRect(index): return "Frame index \(index) is out of bounds"
            }
        }
    }

    let descriptor: LoadedSkinDescriptor
    let sheetWidth: Int
    let sheetHeight: Int
    private let sheetImage: CGImage
    private var cache: [Int: CGImage] = [:]

    init(descriptor: LoadedSkinDescriptor) throws {
        self.descriptor = descriptor

        guard let source = CGImageSourceCreateWithURL(descriptor.spriteSheetURL as CFURL, nil),
              let cgImage = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
            throw LoadError.unreadableImage(descriptor.spriteSheetURL.path)
        }

        guard cgImage.width > 0, cgImage.height > 0 else {
            throw LoadError.emptySheet(descriptor.spriteSheetURL.path)
        }

        self.sheetImage = cgImage
        self.sheetWidth = cgImage.width
        self.sheetHeight = cgImage.height

        // Synchronously pre-slice only the default idle frames for fast startup.
        if let idleClip = descriptor.manifest.animations["idle"] {
            for index in idleClip.frames {
                _ = try frame(at: index)
            }
        }
    }

    var frameCount: Int {
        descriptor.manifest.totalUniqueFrameIndices
    }

    func frame(at index: Int) throws -> CGImage {
        if let cached = cache[index] {
            return cached
        }
        let manifest = descriptor.manifest
        let col = index % manifest.columns
        let row = index / manifest.columns
        let rect = CGRect(
            x: col * manifest.frameWidth,
            y: row * manifest.frameHeight,
            width: manifest.frameWidth,
            height: manifest.frameHeight
        )

        guard index >= 0,
              rect.maxX <= CGFloat(sheetWidth),
              rect.maxY <= CGFloat(sheetHeight),
              let cropped = sheetImage.cropping(to: rect) else {
            throw LoadError.invalidFrameRect(index: index)
        }

        cache[index] = cropped
        return cropped
    }

    func preloadAllFrames() throws {
        for clip in descriptor.manifest.animations.values {
            for index in clip.frames {
                _ = try frame(at: index)
            }
        }
    }
}

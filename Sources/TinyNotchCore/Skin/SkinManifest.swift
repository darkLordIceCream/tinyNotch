import Foundation

public enum SkinRenderingMode: String, Sendable, Equatable, Codable {
    case pixel
    case smooth
}

public enum LivePetStyle: String, Sendable, Equatable, Codable {
    case neko
    case pudding
}

public struct SkinClip: Sendable, Equatable, Codable {
    public let frames: [Int]
    public let fps: Double
    public let loop: Bool

    public init(frames: [Int], fps: Double, loop: Bool = true) {
        self.frames = frames
        self.fps = fps
        self.loop = loop
    }
}

public struct SkinManifest: Sendable, Equatable, Codable {
    public let id: String
    public let name: String
    public let frameWidth: Int
    public let frameHeight: Int
    public let columns: Int
    public let pixelScale: Double
    public let rendering: SkinRenderingMode
    public let liveStyle: LivePetStyle?
    public let animations: [String: SkinClip]

    private enum CodingKeys: String, CodingKey {
        case id, name, frameWidth, frameHeight, columns, pixelScale, rendering, liveStyle, animations
    }

    public init(
        id: String,
        name: String,
        frameWidth: Int,
        frameHeight: Int,
        columns: Int,
        pixelScale: Double = 1.0,
        rendering: SkinRenderingMode = .pixel,
        liveStyle: LivePetStyle? = nil,
        animations: [String: SkinClip]
    ) {
        self.id = id
        self.name = name
        self.frameWidth = frameWidth
        self.frameHeight = frameHeight
        self.columns = columns
        self.pixelScale = pixelScale
        self.rendering = rendering
        self.liveStyle = liveStyle
        self.animations = animations
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decode(String.self, forKey: .id)
        self.name = try container.decode(String.self, forKey: .name)
        self.frameWidth = try container.decode(Int.self, forKey: .frameWidth)
        self.frameHeight = try container.decode(Int.self, forKey: .frameHeight)
        self.columns = try container.decode(Int.self, forKey: .columns)
        self.pixelScale = try container.decodeIfPresent(Double.self, forKey: .pixelScale) ?? 1.0
        self.rendering = try container.decodeIfPresent(SkinRenderingMode.self, forKey: .rendering) ?? .pixel
        self.liveStyle = try container.decodeIfPresent(LivePetStyle.self, forKey: .liveStyle)
        self.animations = try container.decode([String: SkinClip].self, forKey: .animations)
    }

    public static let requiredClipKeys: [String] = ["idle", "petted", "sleep"]

    public var totalUniqueFrameIndices: Int {
        var indices = Set<Int>()
        for clip in animations.values {
            for idx in clip.frames {
                indices.insert(idx)
            }
        }
        return indices.count
    }

    public var maxFrameIndex: Int {
        animations.values
            .flatMap(\.frames)
            .max() ?? 0
    }

    /// Resolves the clip for a given animation state, falling back gracefully to `idle`.
    public func clip(for state: PetAnimationState) -> SkinClip {
        if let exact = animations[state.clipKey], !exact.frames.isEmpty {
            return exact
        }
        if case .glancing = state,
           let fallbackDown = animations["glance_down"],
           !fallbackDown.frames.isEmpty {
            return fallbackDown
        }
        return animations["idle"] ?? SkinClip(frames: [0], fps: 1, loop: true)
    }
}

#!/usr/bin/env swift
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

let frameSize = 128
let cols = 5
let rows = 4
let sheetW = frameSize * cols
let sheetH = frameSize * rows

let scriptURL = URL(fileURLWithPath: CommandLine.arguments[0]).standardizedFileURL
let rootURL = scriptURL.deletingLastPathComponent().deletingLastPathComponent()
let skinsRoot = rootURL
    .appendingPathComponent("Sources/TinyNotchApp/Resources/Skins", isDirectory: true)

let colorSpace = CGColorSpaceCreateDeviceRGB()

func rgba(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1.0) -> CGColor {
    CGColor(colorSpace: colorSpace, components: [r / 255.0, g / 255.0, b / 255.0, a])!
}

func makeLinearGradient(_ colors: [(CGColor, CGFloat)]) -> CGGradient {
    let cgColors = colors.map(\.0) as CFArray
    let locations = colors.map(\.1)
    return CGGradient(colorsSpace: colorSpace, colors: cgColors, locations: locations)!
}

func drawHeart(in ctx: CGContext, cx: CGFloat, cy: CGFloat, size: CGFloat, glossy: Bool) {
    let path = CGMutablePath()
    let s = size
    path.move(to: CGPoint(x: cx, y: cy + s * 0.45))
    path.addCurve(
        to: CGPoint(x: cx - s * 0.62, y: cy - s * 0.12),
        control1: CGPoint(x: cx - s * 0.18, y: cy + s * 0.28),
        control2: CGPoint(x: cx - s * 0.62, y: cy + s * 0.12)
    )
    path.addCurve(
        to: CGPoint(x: cx, y: cy - s * 0.22),
        control1: CGPoint(x: cx - s * 0.62, y: cy - s * 0.56),
        control2: CGPoint(x: cx - s * 0.12, y: cy - s * 0.58)
    )
    path.addCurve(
        to: CGPoint(x: cx + s * 0.62, y: cy - s * 0.12),
        control1: CGPoint(x: cx + s * 0.12, y: cy - s * 0.58),
        control2: CGPoint(x: cx + s * 0.62, y: cy - s * 0.56)
    )
    path.addCurve(
        to: CGPoint(x: cx, y: cy + s * 0.45),
        control1: CGPoint(x: cx + s * 0.62, y: cy + s * 0.12),
        control2: CGPoint(x: cx + s * 0.18, y: cy + s * 0.28)
    )
    path.closeSubpath()

    ctx.saveGState()
    ctx.addPath(path)
    ctx.clip()
    if glossy {
        let grad = makeLinearGradient([
            (rgba(255, 168, 188), 0.0),
            (rgba(251, 102, 134), 0.45),
            (rgba(218, 48, 92), 1.0)
        ])
        ctx.drawRadialGradient(
            grad,
            startCenter: CGPoint(x: cx - s * 0.2, y: cy - s * 0.24),
            startRadius: 0,
            endCenter: CGPoint(x: cx, y: cy),
            endRadius: s * 0.9,
            options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
        )
        ctx.setFillColor(rgba(255, 255, 255, 0.72))
        ctx.fillEllipse(in: CGRect(x: cx - s * 0.36, y: cy - s * 0.36, width: s * 0.26, height: s * 0.16))
    } else {
        let grad = makeLinearGradient([
            (rgba(255, 118, 146), 0.0),
            (rgba(235, 58, 94), 1.0)
        ])
        ctx.drawLinearGradient(
            grad,
            start: CGPoint(x: cx, y: cy - s * 0.5),
            end: CGPoint(x: cx, y: cy + s * 0.5),
            options: []
        )
    }
    ctx.restoreGState()
}

func drawZ(in ctx: CGContext, x: CGFloat, y: CGFloat, size: CGFloat, glossy: Bool) {
    let lw = glossy ? size * 0.24 : size * 0.20
    ctx.saveGState()
    ctx.setLineCap(.round)
    ctx.setLineJoin(.round)
    ctx.setLineWidth(lw)
    ctx.setStrokeColor(glossy ? rgba(116, 194, 255) : rgba(125, 211, 252))

    ctx.move(to: CGPoint(x: x, y: y))
    ctx.addLine(to: CGPoint(x: x + size, y: y))
    ctx.addLine(to: CGPoint(x: x, y: y + size))
    ctx.addLine(to: CGPoint(x: x + size, y: y + size))
    ctx.strokePath()

    if glossy {
        ctx.setLineWidth(lw * 0.36)
        ctx.setStrokeColor(rgba(224, 244, 255, 0.85))
        ctx.move(to: CGPoint(x: x + 1.5, y: y - lw * 0.16))
        ctx.addLine(to: CGPoint(x: x + size - 1.5, y: y - lw * 0.16))
        ctx.strokePath()
    }
    ctx.restoreGState()
}

func writeManifest(to dir: URL, id: String, name: String) throws {
    let manifest: [String: Any] = [
        "id": id,
        "name": name,
        "frameWidth": frameSize,
        "frameHeight": frameSize,
        "columns": cols,
        "pixelScale": 1.0,
        "rendering": "smooth",
        "liveStyle": id,
        "animations": [
            "idle": ["frames": [0, 1], "fps": 1.8, "loop": true],
            "blink": ["frames": [2], "fps": 1.0, "loop": false],
            "glance_left": ["frames": [3], "fps": 1.0, "loop": true],
            "glance_right": ["frames": [4], "fps": 1.0, "loop": true],
            "glance_down_left": ["frames": [5], "fps": 1.0, "loop": true],
            "glance_down": ["frames": [6], "fps": 1.0, "loop": true],
            "glance_down_right": ["frames": [7], "fps": 1.0, "loop": true],
            "petted": ["frames": [8, 9], "fps": 4.5, "loop": true],
            "sleep": ["frames": [10, 11, 12], "fps": 1.2, "loop": true],
            "yawn": ["frames": [13, 14, 13], "fps": 1.8, "loop": false],
            "stretch": ["frames": [15, 16, 15], "fps": 2.0, "loop": false],
            "peek": ["frames": [17, 18, 17], "fps": 1.8, "loop": false]
        ]
    ]
    let data = try JSONSerialization.data(withJSONObject: manifest, options: [.prettyPrinted, .sortedKeys])
    var withNewline = data
    withNewline.append(0x0A)
    try withNewline.write(to: dir.appendingPathComponent("pet.json"))
}

func renderSheet(id: String, name: String, drawFrame: (CGContext, Int) -> Void) throws {
    let dir = skinsRoot.appendingPathComponent(id, isDirectory: true)
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)

    guard let ctx = CGContext(
        data: nil,
        width: sheetW,
        height: sheetH,
        bitsPerComponent: 8,
        bytesPerRow: sheetW * 4,
        space: colorSpace,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ) else {
        fatalError("Failed to create CGContext for \(id)")
    }

    ctx.setAllowsAntialiasing(true)
    ctx.setShouldAntialias(true)
    ctx.clear(CGRect(x: 0, y: 0, width: sheetW, height: sheetH))

    for index in 0..<19 {
        let col = index % cols
        let row = index / cols
        let cellOriginX = CGFloat(col * frameSize)
        // Row 0 sits at the top of the PNG (CGContext y=0 is bottom).
        let cellTopY = CGFloat(sheetH - row * frameSize)

        ctx.saveGState()
        // Clip strictly to the 128x128 cell and flip to intuitive top-left coordinates.
        ctx.translateBy(x: cellOriginX, y: cellTopY)
        ctx.scaleBy(x: 1.0, y: -1.0)
        ctx.clip(to: CGRect(x: 0, y: 0, width: frameSize, height: frameSize))
        drawFrame(ctx, index)
        ctx.restoreGState()
    }

    guard let image = ctx.makeImage() else {
        fatalError("Failed to snapshot CGImage for \(id)")
    }
    let outURL = dir.appendingPathComponent("spritesheet.png")
    guard let dest = CGImageDestinationCreateWithURL(outURL as CFURL, UTType.png.identifier as CFString, 1, nil) else {
        fatalError("Failed to create PNG destination for \(outURL)")
    }
    CGImageDestinationAddImage(dest, image, nil)
    guard CGImageDestinationFinalize(dest) else {
        fatalError("Failed to finalize PNG for \(outURL)")
    }

    try writeManifest(to: dir, id: id, name: name)
    print("Generated \(outURL.path) (\(sheetW)x\(sheetH), 19 smooth frames)")
}

// MARK: - Neko (Minimalist Apple-style modern vector kitten)

func makeRoundedEarPath(tip: CGPoint, left: CGPoint, right: CGPoint, corner: CGFloat) -> CGPath {
    let p = CGMutablePath()
    let pts = [tip, right, left]
    for i in 0..<3 {
        let prev = pts[(i + 2) % 3]
        let curr = pts[i]
        let next = pts[(i + 1) % 3]
        let v1 = CGPoint(x: prev.x - curr.x, y: prev.y - curr.y)
        let v2 = CGPoint(x: next.x - curr.x, y: next.y - curr.y)
        let l1 = max(1, hypot(v1.x, v1.y))
        let l2 = max(1, hypot(v2.x, v2.y))
        let r = min(corner, l1 * 0.42, l2 * 0.42)
        let start = CGPoint(x: curr.x + v1.x / l1 * r, y: curr.y + v1.y / l1 * r)
        let end = CGPoint(x: curr.x + v2.x / l2 * r, y: curr.y + v2.y / l2 * r)
        if i == 0 {
            p.move(to: start)
        } else {
            p.addLine(to: start)
        }
        p.addQuadCurve(to: end, control: curr)
    }
    p.closeSubpath()
    return p
}

func drawNekoFrame(_ ctx: CGContext, _ index: Int) {
    var yOff: CGFloat = 0
    var scaleX: CGFloat = 1.0
    var scaleY: CGFloat = 1.0
    var earTilt: CGFloat = 0
    var brightBlush = false
    var showPaws = true
    var widePaws = false
    var hideSmile = false
    var eyeMode = "open"
    var gazeX: CGFloat = 0
    var gazeY: CGFloat = 0

    switch index {
    case 0: break
    case 1: yOff = 3; scaleX = 1.02; scaleY = 0.98
    case 2: eyeMode = "blink"
    case 3: gazeX = -5
    case 4: gazeX = 5
    case 5: gazeX = -4.5; gazeY = 4
    case 6: gazeY = 4.5
    case 7: gazeX = 4.5; gazeY = 4
    case 8: earTilt = -3; brightBlush = true; eyeMode = "happy"
    case 9: yOff = -4; earTilt = 3; brightBlush = true; eyeMode = "happy"
    case 10: yOff = 8; scaleX = 1.05; scaleY = 0.93; eyeMode = "sleep"
    case 11: yOff = 11; scaleX = 1.07; scaleY = 0.90; eyeMode = "sleep"
    case 12: yOff = 8; scaleX = 1.05; scaleY = 0.93; eyeMode = "sleep"
    case 13: brightBlush = true; eyeMode = "blink"; hideSmile = true
    case 14: yOff = -3; scaleY = 1.04; brightBlush = true; eyeMode = "squint"; hideSmile = true
    case 15: yOff = 9; scaleX = 1.09; scaleY = 0.89; widePaws = true; eyeMode = "happy"
    case 16: yOff = 12; scaleX = 1.12; scaleY = 0.86; widePaws = true; earTilt = -4; eyeMode = "blink"
    case 17: yOff = 24; showPaws = false
    case 18: yOff = 38; showPaws = false; gazeY = -3
    default: break
    }

    let cx: CGFloat = 64
    let headCenterY: CGFloat = 78 + yOff

    ctx.saveGState()
    ctx.translateBy(x: cx, y: headCenterY)
    ctx.scaleBy(x: scaleX, y: scaleY)
    ctx.translateBy(x: -cx, y: -headCenterY)

    // Ears (sleek rounded triangles)
    let leftEar = makeRoundedEarPath(
        tip: CGPoint(x: 28, y: headCenterY - 50 + earTilt),
        left: CGPoint(x: 18, y: headCenterY - 8),
        right: CGPoint(x: 56, y: headCenterY - 22),
        corner: 10
    )
    let rightEar = makeRoundedEarPath(
        tip: CGPoint(x: 100, y: headCenterY - 50 - earTilt),
        left: CGPoint(x: 72, y: headCenterY - 22),
        right: CGPoint(x: 110, y: headCenterY - 8),
        corner: 10
    )

    let furGrad = makeLinearGradient([
        (rgba(255, 255, 255), 0.0),
        (rgba(244, 247, 252), 0.58),
        (rgba(220, 228, 240), 1.0)
    ])
    let earGrad = makeLinearGradient([
        (rgba(255, 198, 214), 0.0),
        (rgba(245, 134, 168), 1.0)
    ])

    for ear in [leftEar, rightEar] {
        ctx.saveGState()
        ctx.addPath(ear)
        ctx.clip()
        ctx.drawLinearGradient(furGrad, start: CGPoint(x: cx, y: headCenterY - 52), end: CGPoint(x: cx, y: headCenterY + 38), options: [])
        ctx.restoreGState()
    }

    let leftInner = makeRoundedEarPath(
        tip: CGPoint(x: 31, y: headCenterY - 39 + earTilt),
        left: CGPoint(x: 25, y: headCenterY - 14),
        right: CGPoint(x: 49, y: headCenterY - 24),
        corner: 6
    )
    let rightInner = makeRoundedEarPath(
        tip: CGPoint(x: 97, y: headCenterY - 39 - earTilt),
        left: CGPoint(x: 79, y: headCenterY - 24),
        right: CGPoint(x: 103, y: headCenterY - 14),
        corner: 6
    )
    for inner in [leftInner, rightInner] {
        ctx.saveGState()
        ctx.addPath(inner)
        ctx.clip()
        ctx.drawLinearGradient(earGrad, start: CGPoint(x: cx, y: headCenterY - 40), end: CGPoint(x: cx, y: headCenterY - 12), options: [])
        ctx.restoreGState()
    }

    // Minimalist rounded-bean head silhouette
    let headRect = CGRect(x: 18, y: headCenterY - 34, width: 92, height: 68)
    let headPath = CGPath(roundedRect: headRect, cornerWidth: 34, cornerHeight: 33, transform: nil)
    ctx.saveGState()
    ctx.addPath(headPath)
    ctx.clip()
    ctx.drawLinearGradient(furGrad, start: CGPoint(x: cx, y: headRect.minY), end: CGPoint(x: cx, y: headRect.maxY), options: [])

    // Subtle soft cool-silver top edge glint
    ctx.setFillColor(rgba(255, 255, 255, 0.55))
    ctx.fillEllipse(in: CGRect(x: 32, y: headRect.minY + 3, width: 64, height: 14))
    ctx.restoreGState()

    // Soft oval cheeks
    let cheekAlpha: CGFloat = brightBlush ? 0.62 : 0.36
    let cheekColor = rgba(255, 134, 168, cheekAlpha)
    ctx.setFillColor(cheekColor)
    ctx.fillEllipse(in: CGRect(x: 26, y: headCenterY + 6, width: 17, height: 10))
    ctx.fillEllipse(in: CGRect(x: 85, y: headCenterY + 6, width: 17, height: 10))

    // Clean modern dark pill eyes
    let eyeInk = rgba(28, 34, 48)
    let ey = headCenterY - 6
    switch eyeMode {
    case "open":
        for ex in [44.0, 84.0] {
            let eRect = CGRect(x: ex - 6.5 + gazeX, y: ey - 8.5 + gazeY, width: 13, height: 17)
            ctx.setFillColor(eyeInk)
            ctx.addPath(CGPath(roundedRect: eRect, cornerWidth: 6.5, cornerHeight: 6.5, transform: nil))
            ctx.fillPath()
            ctx.setFillColor(rgba(255, 255, 255, 0.96))
            ctx.fillEllipse(in: CGRect(x: eRect.minX + 2.5, y: eRect.minY + 3.0, width: 4.5, height: 4.5))
        }
    case "blink", "sleep":
        ctx.saveGState()
        ctx.setStrokeColor(eyeInk)
        ctx.setLineWidth(4.5)
        ctx.setLineCap(.round)
        for ex in [44.0, 84.0] {
            ctx.move(to: CGPoint(x: ex - 8, y: ey + 3))
            ctx.addQuadCurve(to: CGPoint(x: ex + 8, y: ey + 3), control: CGPoint(x: ex, y: ey + 9))
            ctx.strokePath()
        }
        ctx.restoreGState()
    case "happy":
        ctx.saveGState()
        ctx.setStrokeColor(eyeInk)
        ctx.setLineWidth(4.8)
        ctx.setLineCap(.round)
        for ex in [44.0, 84.0] {
            ctx.move(to: CGPoint(x: ex - 8, y: ey + 4))
            ctx.addQuadCurve(to: CGPoint(x: ex + 8, y: ey + 4), control: CGPoint(x: ex, y: ey - 8))
            ctx.strokePath()
        }
        ctx.restoreGState()
    case "squint":
        ctx.saveGState()
        ctx.setStrokeColor(eyeInk)
        ctx.setLineWidth(4.5)
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)
        ctx.move(to: CGPoint(x: 37, y: ey - 5))
        ctx.addLine(to: CGPoint(x: 49, y: ey + 1))
        ctx.addLine(to: CGPoint(x: 37, y: ey + 7))
        ctx.move(to: CGPoint(x: 91, y: ey - 5))
        ctx.addLine(to: CGPoint(x: 79, y: ey + 1))
        ctx.addLine(to: CGPoint(x: 91, y: ey + 7))
        ctx.strokePath()
        ctx.restoreGState()
    default:
        break
    }

    // Minimalist tiny nose + w smile (or yawn mouth)
    if hideSmile {
        let mh: CGFloat = index == 14 ? 19 : 11
        let mw: CGFloat = index == 14 ? 18 : 12
        let mRect = CGRect(x: cx - mw / 2, y: headCenterY + 6 - (index == 14 ? 3 : 0), width: mw, height: mh)
        ctx.setFillColor(rgba(235, 92, 130))
        ctx.fillEllipse(in: mRect)
        ctx.setFillColor(rgba(255, 174, 194))
        ctx.fillEllipse(in: CGRect(x: mRect.minX + mw * 0.2, y: mRect.maxY - mh * 0.42, width: mw * 0.6, height: mh * 0.36))
    } else {
        ctx.setFillColor(rgba(244, 114, 160))
        ctx.fillEllipse(in: CGRect(x: cx - 4.2, y: headCenterY + 4, width: 8.4, height: 5.5))

        ctx.saveGState()
        ctx.setStrokeColor(rgba(74, 80, 96))
        ctx.setLineWidth(2.6)
        ctx.setLineCap(.round)
        ctx.move(to: CGPoint(x: cx - 7, y: headCenterY + 12))
        ctx.addQuadCurve(to: CGPoint(x: cx, y: headCenterY + 11.5), control: CGPoint(x: cx - 3.5, y: headCenterY + 16))
        ctx.addQuadCurve(to: CGPoint(x: cx + 7, y: headCenterY + 12), control: CGPoint(x: cx + 3.5, y: headCenterY + 16))
        ctx.strokePath()
        ctx.restoreGState()
    }

    // Clean cute rounded paws
    if showPaws {
        let pawY = headRect.maxY - 4
        let pawXOffsets: [CGFloat] = widePaws ? [20, 86] : [36, 72]
        for px in pawXOffsets {
            let pRect = CGRect(x: px, y: pawY, width: 20, height: 14)
            ctx.saveGState()
            let pp = CGPath(roundedRect: pRect, cornerWidth: 7, cornerHeight: 7, transform: nil)
            ctx.addPath(pp)
            ctx.clip()
            ctx.drawLinearGradient(
                makeLinearGradient([(rgba(245, 248, 252), 0.0), (rgba(212, 220, 232), 1.0)]),
                start: CGPoint(x: px, y: pRect.minY),
                end: CGPoint(x: px, y: pRect.maxY),
                options: []
            )
            ctx.restoreGState()
        }
    }

    ctx.restoreGState()

    // Crisp floating overlays
    if index == 8 {
        drawHeart(in: ctx, cx: 64, cy: 20, size: 17, glossy: false)
    } else if index == 9 {
        drawHeart(in: ctx, cx: 64, cy: 13, size: 18, glossy: false)
    } else if index == 10 {
        drawZ(in: ctx, x: 56, y: 24, size: 16, glossy: false)
    } else if index == 11 {
        drawZ(in: ctx, x: 60, y: 17, size: 18, glossy: false)
    } else if index == 12 {
        drawZ(in: ctx, x: 66, y: 11, size: 16, glossy: false)
    }
}

// MARK: - Pudding (3D Clay Squishy Mochi-Cat Blob)

func drawPuddingFrame(_ ctx: CGContext, _ index: Int) {
    var yOff: CGFloat = 0
    var scaleX: CGFloat = 1.0
    var scaleY: CGFloat = 1.0
    var earTilt: CGFloat = 0
    var brightBlush = false
    var hideSmile = false
    var eyeMode = "open"
    var gazeX: CGFloat = 0
    var gazeY: CGFloat = 0

    switch index {
    case 0: break
    case 1: yOff = 3; scaleX = 1.03; scaleY = 0.97
    case 2: eyeMode = "blink"
    case 3: gazeX = -5.5
    case 4: gazeX = 5.5
    case 5: gazeX = -4.5; gazeY = 4
    case 6: gazeY = 4.5
    case 7: gazeX = 4.5; gazeY = 4
    case 8: earTilt = -3; brightBlush = true; eyeMode = "happy"; scaleX = 1.03; scaleY = 0.97
    case 9: yOff = -4; earTilt = 3; brightBlush = true; eyeMode = "happy"; scaleX = 0.97; scaleY = 1.04
    case 10: yOff = 8; scaleX = 1.06; scaleY = 0.92; eyeMode = "sleep"
    case 11: yOff = 11; scaleX = 1.09; scaleY = 0.89; eyeMode = "sleep"
    case 12: yOff = 8; scaleX = 1.06; scaleY = 0.92; eyeMode = "sleep"
    case 13: brightBlush = true; eyeMode = "blink"; hideSmile = true
    case 14: yOff = -3; scaleY = 1.05; scaleX = 0.96; brightBlush = true; eyeMode = "squint"; hideSmile = true
    case 15: yOff = 10; scaleX = 1.13; scaleY = 0.85; eyeMode = "happy"
    case 16: yOff = 13; scaleX = 1.16; scaleY = 0.82; earTilt = -4; eyeMode = "blink"
    case 17: yOff = 24
    case 18: yOff = 38; gazeY = -3
    default: break
    }

    let cx: CGFloat = 64
    let bodyCenterY: CGFloat = 80 + yOff

    ctx.saveGState()
    ctx.translateBy(x: cx, y: bodyCenterY)
    ctx.scaleBy(x: scaleX, y: scaleY)
    ctx.translateBy(x: -cx, y: -bodyCenterY)

    // Soft ambient warm aura so the 3D clay volume lifts richly off pure #000000 notch black.
    let auraGrad = makeLinearGradient([
        (rgba(255, 198, 152, 0.22), 0.0),
        (rgba(255, 160, 120, 0.0), 1.0)
    ])
    ctx.drawRadialGradient(
        auraGrad,
        startCenter: CGPoint(x: cx, y: bodyCenterY + 2),
        startRadius: 20,
        endCenter: CGPoint(x: cx, y: bodyCenterY + 2),
        endRadius: 62,
        options: [.drawsBeforeStartLocation]
    )

    // Unified plump clay silhouette (body dome + two soft rounded nub ears)
    let bodyGrad = makeLinearGradient([
        (rgba(255, 252, 245), 0.0),
        (rgba(255, 234, 208), 0.42),
        (rgba(240, 192, 154), 0.78),
        (rgba(206, 146, 114), 1.0)
    ])

    let leftEarRect = CGRect(x: 24, y: bodyCenterY - 46 + earTilt, width: 30, height: 34)
    let rightEarRect = CGRect(x: 74, y: bodyCenterY - 46 - earTilt, width: 30, height: 34)

    for (rect, angle) in [(leftEarRect, -0.22), (rightEarRect, 0.22)] {
        ctx.saveGState()
        let ecx = rect.midX
        let ecy = rect.midY
        ctx.translateBy(x: ecx, y: ecy)
        ctx.rotate(by: angle)
        ctx.translateBy(x: -ecx, y: -ecy)
        ctx.addEllipse(in: rect)
        ctx.clip()
        ctx.drawRadialGradient(
            bodyGrad,
            startCenter: CGPoint(x: ecx - 6, y: ecy - 10),
            startRadius: 0,
            endCenter: CGPoint(x: ecx, y: ecy + 4),
            endRadius: 26,
            options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
        )
        // Soft clay peach ear dimple
        let dimple = makeLinearGradient([
            (rgba(232, 134, 150, 0.85), 0.0),
            (rgba(248, 178, 188, 0.2), 1.0)
        ])
        ctx.drawRadialGradient(
            dimple,
            startCenter: CGPoint(x: ecx, y: ecy + 2),
            startRadius: 0,
            endCenter: CGPoint(x: ecx, y: ecy + 2),
            endRadius: 9,
            options: [.drawsBeforeStartLocation]
        )
        ctx.restoreGState()
    }

    // Main squishy 3D mochi dome (wider bottom base rests softly on the notch rim)
    let domePath = CGMutablePath()
    let topY = bodyCenterY - 34
    let botY = bodyCenterY + 34
    domePath.move(to: CGPoint(x: cx, y: topY))
    domePath.addCurve(
        to: CGPoint(x: 112, y: bodyCenterY + 8),
        control1: CGPoint(x: 92, y: topY),
        control2: CGPoint(x: 112, y: bodyCenterY - 18)
    )
    domePath.addCurve(
        to: CGPoint(x: cx, y: botY),
        control1: CGPoint(x: 112, y: botY + 2),
        control2: CGPoint(x: 92, y: botY)
    )
    domePath.addCurve(
        to: CGPoint(x: 16, y: bodyCenterY + 8),
        control1: CGPoint(x: 36, y: botY),
        control2: CGPoint(x: 16, y: botY + 2)
    )
    domePath.addCurve(
        to: CGPoint(x: cx, y: topY),
        control1: CGPoint(x: 16, y: bodyCenterY - 18),
        control2: CGPoint(x: 36, y: topY)
    )
    domePath.closeSubpath()

    ctx.saveGState()
    ctx.addPath(domePath)
    ctx.clip()

    // Studio key light from upper-left
    ctx.drawRadialGradient(
        bodyGrad,
        startCenter: CGPoint(x: cx - 18, y: bodyCenterY - 22),
        startRadius: 0,
        endCenter: CGPoint(x: cx + 6, y: bodyCenterY + 6),
        endRadius: 68,
        options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
    )

    // Caramel pudding cap glaze subtly along top dome
    let capGrad = makeLinearGradient([
        (rgba(218, 152, 92, 0.34), 0.0),
        (rgba(218, 152, 92, 0.0), 1.0)
    ])
    ctx.drawRadialGradient(
        capGrad,
        startCenter: CGPoint(x: cx, y: topY - 4),
        startRadius: 0,
        endCenter: CGPoint(x: cx, y: topY + 20),
        endRadius: 42,
        options: [.drawsBeforeStartLocation]
    )

    // Warm subsurface coral bounce rim on bottom edge (makes 3D form pop on pure black!)
    let bounceGrad = makeLinearGradient([
        (rgba(255, 174, 132, 0.45), 0.0),
        (rgba(255, 174, 132, 0.0), 1.0)
    ])
    ctx.drawLinearGradient(
        bounceGrad,
        start: CGPoint(x: cx, y: botY + 2),
        end: CGPoint(x: cx, y: botY - 18),
        options: []
    )

    // Glossy clay top-left specular oval
    ctx.saveGState()
    ctx.translateBy(x: cx - 20, y: bodyCenterY - 18)
    ctx.rotate(by: -0.35)
    let specGrad = makeLinearGradient([
        (rgba(255, 255, 255, 0.72), 0.0),
        (rgba(255, 255, 255, 0.0), 1.0)
    ])
    ctx.drawRadialGradient(
        specGrad,
        startCenter: .zero,
        startRadius: 0,
        endCenter: .zero,
        endRadius: 16,
        options: [.drawsBeforeStartLocation]
    )
    ctx.restoreGState()

    ctx.restoreGState()

    // Soft airbrushed clay blush cheeks
    let blushPeak: CGFloat = brightBlush ? 0.65 : 0.42
    let blushGrad = makeLinearGradient([
        (rgba(255, 128, 152, blushPeak), 0.0),
        (rgba(255, 128, 152, 0.0), 1.0)
    ])
    for bx in [35.0, 93.0] {
        ctx.drawRadialGradient(
            blushGrad,
            startCenter: CGPoint(x: bx, y: bodyCenterY + 11),
            startRadius: 0,
            endCenter: CGPoint(x: bx, y: bodyCenterY + 11),
            endRadius: 13,
            options: [.drawsBeforeStartLocation]
        )
    }

    // 3D glossy dark espresso marble eyes
    let ey = bodyCenterY - 1
    switch eyeMode {
    case "open":
        let marbleGrad = makeLinearGradient([
            (rgba(68, 48, 44), 0.0),
            (rgba(28, 18, 16), 0.55),
            (rgba(10, 6, 6), 1.0)
        ])
        for ex in [45.0, 83.0] {
            let er: CGFloat = 8.2
            let eCenter = CGPoint(x: ex + gazeX, y: ey + gazeY)
            ctx.saveGState()
            ctx.addEllipse(in: CGRect(x: eCenter.x - er, y: eCenter.y - er, width: er * 2, height: er * 2))
            ctx.clip()
            ctx.drawRadialGradient(
                marbleGrad,
                startCenter: CGPoint(x: eCenter.x - 2.5, y: eCenter.y - 3),
                startRadius: 0,
                endCenter: eCenter,
                endRadius: er * 1.15,
                options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
            )
            ctx.restoreGState()
            // Dual specular catchlights for unmistakable 3D marble depth
            ctx.setFillColor(rgba(255, 255, 255, 0.96))
            ctx.fillEllipse(in: CGRect(x: eCenter.x - 4.2, y: eCenter.y - 5.2, width: 4.8, height: 4.2))
            ctx.setFillColor(rgba(255, 232, 210, 0.65))
            ctx.fillEllipse(in: CGRect(x: eCenter.x + 1.8, y: eCenter.y + 2.4, width: 2.5, height: 2.5))
        }
    case "blink", "sleep":
        ctx.saveGState()
        ctx.setStrokeColor(rgba(74, 48, 38))
        ctx.setLineWidth(4.5)
        ctx.setLineCap(.round)
        for ex in [45.0, 83.0] {
            ctx.move(to: CGPoint(x: ex - 8, y: ey + 2))
            ctx.addQuadCurve(to: CGPoint(x: ex + 8, y: ey + 2), control: CGPoint(x: ex, y: ey + 8.5))
            ctx.strokePath()
        }
        ctx.restoreGState()
    case "happy":
        ctx.saveGState()
        ctx.setStrokeColor(rgba(74, 48, 38))
        ctx.setLineWidth(4.8)
        ctx.setLineCap(.round)
        for ex in [45.0, 83.0] {
            ctx.move(to: CGPoint(x: ex - 8, y: ey + 4))
            ctx.addQuadCurve(to: CGPoint(x: ex + 8, y: ey + 4), control: CGPoint(x: ex, y: ey - 8))
            ctx.strokePath()
        }
        ctx.restoreGState()
    case "squint":
        ctx.saveGState()
        ctx.setStrokeColor(rgba(74, 48, 38))
        ctx.setLineWidth(4.4)
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)
        ctx.move(to: CGPoint(x: 38, y: ey - 5))
        ctx.addLine(to: CGPoint(x: 50, y: ey + 1))
        ctx.addLine(to: CGPoint(x: 38, y: ey + 7))
        ctx.move(to: CGPoint(x: 90, y: ey - 5))
        ctx.addLine(to: CGPoint(x: 78, y: ey + 1))
        ctx.addLine(to: CGPoint(x: 90, y: ey + 7))
        ctx.strokePath()
        ctx.restoreGState()
    default:
        break
    }

    // Plump tiny nose & mouth (or soft 3D yawn)
    if hideSmile {
        let mh: CGFloat = index == 14 ? 20 : 12
        let mw: CGFloat = index == 14 ? 19 : 12
        let mRect = CGRect(x: cx - mw / 2, y: bodyCenterY + 9 - (index == 14 ? 2 : 0), width: mw, height: mh)
        ctx.saveGState()
        ctx.addEllipse(in: mRect)
        ctx.clip()
        ctx.drawRadialGradient(
            makeLinearGradient([(rgba(255, 134, 158), 0.0), (rgba(196, 62, 92), 1.0)]),
            startCenter: CGPoint(x: mRect.midX, y: mRect.maxY - 3),
            startRadius: 0,
            endCenter: CGPoint(x: mRect.midX, y: mRect.midY),
            endRadius: mw * 0.8,
            options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
        )
        ctx.restoreGState()
    } else {
        ctx.setFillColor(rgba(232, 110, 128))
        ctx.fillEllipse(in: CGRect(x: cx - 4.4, y: bodyCenterY + 7, width: 8.8, height: 5.8))
        ctx.setFillColor(rgba(255, 224, 230, 0.72))
        ctx.fillEllipse(in: CGRect(x: cx - 2.4, y: bodyCenterY + 7.8, width: 3.0, height: 1.8))

        ctx.saveGState()
        ctx.setStrokeColor(rgba(104, 68, 52))
        ctx.setLineWidth(2.6)
        ctx.setLineCap(.round)
        ctx.move(to: CGPoint(x: cx - 6.5, y: bodyCenterY + 15))
        ctx.addQuadCurve(to: CGPoint(x: cx, y: bodyCenterY + 14), control: CGPoint(x: cx - 3.2, y: bodyCenterY + 18.5))
        ctx.addQuadCurve(to: CGPoint(x: cx + 6.5, y: bodyCenterY + 15), control: CGPoint(x: cx + 3.2, y: bodyCenterY + 18.5))
        ctx.strokePath()
        ctx.restoreGState()
    }

    ctx.restoreGState()

    // Glossy 3D heart & Z overlays
    if index == 8 {
        drawHeart(in: ctx, cx: 64, cy: 20, size: 19, glossy: true)
    } else if index == 9 {
        drawHeart(in: ctx, cx: 64, cy: 13, size: 20, glossy: true)
    } else if index == 10 {
        drawZ(in: ctx, x: 56, y: 24, size: 16, glossy: true)
    } else if index == 11 {
        drawZ(in: ctx, x: 60, y: 17, size: 18, glossy: true)
    } else if index == 12 {
        drawZ(in: ctx, x: 66, y: 11, size: 16, glossy: true)
    }
}

try renderSheet(id: "neko", name: "Neko", drawFrame: drawNekoFrame)
try renderSheet(id: "pudding", name: "Pudding", drawFrame: drawPuddingFrame)

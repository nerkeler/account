import AppKit
import CoreGraphics

let output = CommandLine.arguments[1]
let size: CGFloat = 1024

guard let rep = NSBitmapImageRep(
    bitmapDataPlanes: nil,
    pixelsWide: Int(size),
    pixelsHigh: Int(size),
    bitsPerSample: 8,
    samplesPerPixel: 4,
    hasAlpha: true,
    isPlanar: false,
    colorSpaceName: .deviceRGB,
    bytesPerRow: 0,
    bitsPerPixel: 0
), let ctx = NSGraphicsContext(bitmapImageRep: rep)?.cgContext else {
    fatalError("Failed to create graphics context")
}

NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)

let colorSpace = CGColorSpaceCreateDeviceRGB()

func cgColor(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor {
    CGColor(colorSpace: colorSpace, components: [r, g, b, a])!
}

// 1. Apple macOS Squircle Canvas (824x824 centered in 1024x1024 with soft drop shadow)
let inset: CGFloat = 96
let tileRect = CGRect(x: inset, y: inset, width: size - inset * 2, height: size - inset * 2)
let tilePath = NSBezierPath(roundedRect: tileRect, xRadius: 192, yRadius: 192)

ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -22), blur: 48, color: cgColor(0.02, 0.16, 0.13, 0.38))
ctx.setFillColor(cgColor(0.05, 0.34, 0.28, 1))
tilePath.fill()
ctx.restoreGState()

// Clip to squircle for rich layered background
ctx.saveGState()
tilePath.addClip()

// Deep obsidian-emerald diagonal gradient base
let bgGrad = CGGradient(
    colorsSpace: colorSpace,
    colors: [
        cgColor(0.07, 0.54, 0.44, 1.0), // Top-left luminous jade
        cgColor(0.04, 0.32, 0.28, 1.0), // Mid rich emerald
        cgColor(0.03, 0.15, 0.17, 1.0)  // Bottom-right deep obsidian teal
    ] as CFArray,
    locations: [0.0, 0.52, 1.0]
)!
ctx.drawLinearGradient(
    bgGrad,
    start: CGPoint(x: tileRect.minX, y: tileRect.maxY),
    end: CGPoint(x: tileRect.maxX, y: tileRect.minY),
    options: []
)

// Ambient top-left mint glow orb
let topGlow = CGGradient(
    colorsSpace: colorSpace,
    colors: [cgColor(0.32, 0.95, 0.75, 0.42), cgColor(0.32, 0.95, 0.75, 0.0)] as CFArray,
    locations: [0.0, 1.0]
)!
ctx.drawRadialGradient(
    topGlow,
    startCenter: CGPoint(x: 310, y: 780),
    startRadius: 0,
    endCenter: CGPoint(x: 310, y: 780),
    endRadius: 420,
    options: [.drawsBeforeStartLocation]
)

// Subtle bottom-right cyan depth glow
let bottomGlow = CGGradient(
    colorsSpace: colorSpace,
    colors: [cgColor(0.10, 0.75, 0.85, 0.26), cgColor(0.10, 0.75, 0.85, 0.0)] as CFArray,
    locations: [0.0, 1.0]
)!
ctx.drawRadialGradient(
    bottomGlow,
    startCenter: CGPoint(x: 750, y: 240),
    startRadius: 0,
    endCenter: CGPoint(x: 750, y: 240),
    endRadius: 360,
    options: [.drawsBeforeStartLocation]
)

// Subtle glass inner rim highlight
let rimPath = NSBezierPath(roundedRect: tileRect.insetBy(dx: 3, dy: 3), xRadius: 189, yRadius: 189)
rimPath.lineWidth = 6
NSColor(calibratedWhite: 1.0, alpha: 0.22).setStroke()
rimPath.stroke()

// 2. Sculpted Metallic Shackle (top arch of the vault lock)
let shacklePath = NSBezierPath()
shacklePath.lineWidth = 52
shacklePath.lineCapStyle = .round
shacklePath.move(to: NSPoint(x: 382, y: 530))
shacklePath.line(to: NSPoint(x: 382, y: 632))
shacklePath.curve(
    to: NSPoint(x: 642, y: 632),
    controlPoint1: NSPoint(x: 382, y: 790),
    controlPoint2: NSPoint(x: 642, y: 790)
)
shacklePath.line(to: NSPoint(x: 642, y: 530))

ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -14), blur: 26, color: cgColor(0.0, 0.08, 0.07, 0.42))
NSColor(calibratedWhite: 0.96, alpha: 0.92).setStroke()
shacklePath.stroke()
ctx.restoreGState()

// Inner highlight on shackle
let shackleHighlight = NSBezierPath()
shackleHighlight.lineWidth = 14
shackleHighlight.lineCapStyle = .round
shackleHighlight.move(to: NSPoint(x: 382, y: 560))
shackleHighlight.line(to: NSPoint(x: 382, y: 632))
shackleHighlight.curve(
    to: NSPoint(x: 642, y: 632),
    controlPoint1: NSPoint(x: 382, y: 778),
    controlPoint2: NSPoint(x: 642, y: 778)
)
shackleHighlight.line(to: NSPoint(x: 642, y: 560))
NSColor(calibratedWhite: 1.0, alpha: 0.65).setStroke()
shackleHighlight.stroke()

// 3. Frosted 3D Vault Shield Body
let bodyRect = CGRect(x: 286, y: 244, width: 452, height: 344)
let bodyPath = NSBezierPath(roundedRect: bodyRect, xRadius: 84, yRadius: 84)

ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -24), blur: 42, color: cgColor(0.01, 0.10, 0.09, 0.48))
ctx.setFillColor(cgColor(0.95, 0.99, 0.98, 1.0))
bodyPath.fill()
ctx.restoreGState()

ctx.saveGState()
bodyPath.addClip()
let bodyGrad = CGGradient(
    colorsSpace: colorSpace,
    colors: [
        cgColor(1.0, 1.0, 1.0, 1.0),
        cgColor(0.90, 0.97, 0.95, 1.0),
        cgColor(0.80, 0.91, 0.88, 1.0)
    ] as CFArray,
    locations: [0.0, 0.58, 1.0]
)!
ctx.drawLinearGradient(
    bodyGrad,
    start: CGPoint(x: bodyRect.midX, y: bodyRect.maxY),
    end: CGPoint(x: bodyRect.midX, y: bodyRect.minY),
    options: []
)
// Top specular reflection strip on lock body
let specRect = CGRect(x: bodyRect.minX + 18, y: bodyRect.maxY - 58, width: bodyRect.width - 36, height: 48)
let specPath = NSBezierPath(roundedRect: specRect, xRadius: 24, yRadius: 24)
NSColor(calibratedWhite: 1.0, alpha: 0.65).setFill()
specPath.fill()
ctx.restoreGState()

// Crisp metallic border on lock body
bodyPath.lineWidth = 4
NSColor(calibratedWhite: 1.0, alpha: 0.85).setStroke()
bodyPath.stroke()

// 4. Precision Emerald Keyhole Medallion
let ringRect = CGRect(x: 428, y: 332, width: 168, height: 168)
let ringPath = NSBezierPath(ovalIn: ringRect)
ctx.saveGState()
ringPath.addClip()
let ringGrad = CGGradient(
    colorsSpace: colorSpace,
    colors: [
        cgColor(0.08, 0.64, 0.51, 1.0),
        cgColor(0.03, 0.34, 0.29, 1.0)
    ] as CFArray,
    locations: [0.0, 1.0]
)!
ctx.drawLinearGradient(
    ringGrad,
    start: CGPoint(x: ringRect.minX, y: ringRect.maxY),
    end: CGPoint(x: ringRect.maxX, y: ringRect.minY),
    options: []
)
ctx.restoreGState()

// Inner keyhole glyph (clean white cutout)
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -4), blur: 10, color: cgColor(0.01, 0.14, 0.11, 0.35))
NSColor.white.setFill()
NSBezierPath(ovalIn: CGRect(x: 484, y: 408, width: 56, height: 56)).fill()
let stem = NSBezierPath(roundedRect: CGRect(x: 499, y: 362, width: 26, height: 64), xRadius: 13, yRadius: 13)
stem.fill()
ctx.restoreGState()

ctx.restoreGState() // End squircle clip
NSGraphicsContext.restoreGraphicsState()

guard let png = rep.representation(using: .png, properties: [:]) else {
    fatalError("Failed to encode PNG")
}
try png.write(to: URL(fileURLWithPath: output))

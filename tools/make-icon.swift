// Renders the app icon and writes an .iconset folder. Usage: make-icon <output.iconset>
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
}

func rounded(_ r: CGRect, _ radius: CGFloat) -> CGPath {
    CGPath(roundedRect: r, cornerWidth: radius, cornerHeight: radius, transform: nil)
}

/// Draws on a 1024×1024 design grid (origin bottom-left), following the macOS icon template:
/// an 824pt rounded square with a soft drop shadow.
func draw(in ctx: CGContext) {
    let space = CGColorSpace(name: CGColorSpace.sRGB)!
    let body = rounded(CGRect(x: 100, y: 100, width: 824, height: 824), 186)

    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -12), blur: 28, color: color(0x000000, 0.35))
    // Slightly inset so this shadow-casting shape never peeks out from under the gradient's antialiased edge.
    ctx.addPath(rounded(CGRect(x: 104, y: 104, width: 816, height: 816), 182))
    ctx.setFillColor(color(0xC8407A))
    ctx.fillPath()
    ctx.restoreGState()

    // Background: warm orange into violet.
    ctx.saveGState()
    ctx.addPath(body)
    ctx.clip()
    let gradient = CGGradient(colorsSpace: space,
                              colors: [color(0xFFB02E), color(0xFF4F5E), color(0x8A2BE2)] as CFArray,
                              locations: [0, 0.5, 1])!
    ctx.drawLinearGradient(gradient, start: CGPoint(x: 250, y: 924), end: CGPoint(x: 780, y: 100),
                           options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    // Gentle top highlight.
    let gloss = CGGradient(colorsSpace: space, colors: [color(0xFFFFFF, 0.22), color(0xFFFFFF, 0)] as CFArray,
                           locations: [0, 1])!
    ctx.drawLinearGradient(gloss, start: CGPoint(x: 512, y: 924), end: CGPoint(x: 512, y: 560), options: [])
    ctx.restoreGState()

    // The "screen".
    let screen = CGRect(x: 214, y: 302, width: 596, height: 420)
    ctx.addPath(rounded(screen, 64))
    ctx.setFillColor(color(0xFFFFFF, 0.2))
    ctx.fillPath()
    ctx.addPath(rounded(screen.insetBy(dx: 15, dy: 15), 50))
    ctx.setStrokeColor(color(0xFFFFFF))
    ctx.setLineWidth(30)
    ctx.strokePath()

    // The picture-in-picture window, tucked into the bottom-right corner.
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -6), blur: 22, color: color(0x3A0A6B, 0.45))
    ctx.addPath(rounded(CGRect(x: 498, y: 362, width: 252, height: 166), 34))
    ctx.setFillColor(color(0xFFFFFF))
    ctx.fillPath()
    ctx.restoreGState()
}

func png(pixels: Int, to url: URL) {
    let ctx = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0,
                        space: CGColorSpace(name: CGColorSpace.sRGB)!,
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.interpolationQuality = .high
    ctx.scaleBy(x: CGFloat(pixels) / 1024, y: CGFloat(pixels) / 1024)
    draw(in: ctx)
    let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, ctx.makeImage()!, nil)
    CGImageDestinationFinalize(dest)
}

let out = URL(fileURLWithPath: CommandLine.arguments[1])
try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
for size in [16, 32, 128, 256, 512] {
    png(pixels: size, to: out.appendingPathComponent("icon_\(size)x\(size).png"))
    png(pixels: size * 2, to: out.appendingPathComponent("icon_\(size)x\(size)@2x.png"))
}

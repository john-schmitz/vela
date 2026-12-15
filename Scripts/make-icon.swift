import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

func makeIcon() -> CGImage {
    let side = 1024
    let space = CGColorSpace(name: CGColorSpace.sRGB)!
    let context = CGContext(
        data: nil,
        width: side,
        height: side,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: space,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )!

    let tile = CGRect(x: 100, y: 100, width: 824, height: 824)
    let tilePath = CGPath(roundedRect: tile, cornerWidth: 186, cornerHeight: 186, transform: nil)

    context.saveGState()
    context.addPath(tilePath)
    context.clip()
    let gradient = CGGradient(
        colorsSpace: space,
        colors: [
            CGColor(red: 0.38, green: 0.64, blue: 1.0, alpha: 1),
            CGColor(red: 0.31, green: 0.31, blue: 0.88, alpha: 1),
        ] as CFArray,
        locations: [0, 1]
    )!
    context.drawLinearGradient(
        gradient,
        start: CGPoint(x: 190, y: 880),
        end: CGPoint(x: 840, y: 130),
        options: []
    )
    context.restoreGState()

    let glow = CGGradient(
        colorsSpace: space,
        colors: [
            CGColor(red: 1, green: 1, blue: 1, alpha: 0.18),
            CGColor(red: 1, green: 1, blue: 1, alpha: 0),
        ] as CFArray,
        locations: [0, 1]
    )!
    context.saveGState()
    context.addPath(tilePath)
    context.clip()
    context.drawRadialGradient(
        glow,
        startCenter: CGPoint(x: 310, y: 830),
        startRadius: 20,
        endCenter: CGPoint(x: 310, y: 830),
        endRadius: 520,
        options: []
    )
    context.restoreGState()

    context.saveGState()
    context.addPath(tilePath)
    context.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.22))
    context.setLineWidth(10)
    context.strokePath()
    context.restoreGState()

    let paneY: CGFloat = 322
    let paneHeight: CGFloat = 380
    let gap: CGFloat = 30
    let paneWidth: CGFloat = 218
    let totalWidth = paneWidth * 2 + gap
    let leftX = (1024 - totalWidth) / 2

    let shadow = CGColor(red: 0.06, green: 0.08, blue: 0.30, alpha: 0.28)
    context.setShadow(offset: CGSize(width: 0, height: -14), blur: 30, color: shadow)
    context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.97))

    let leftPane = CGPath(
        roundedRect: CGRect(x: leftX, y: paneY, width: paneWidth, height: paneHeight),
        cornerWidth: 40,
        cornerHeight: 40,
        transform: nil
    )
    let rightPane = CGPath(
        roundedRect: CGRect(x: leftX + paneWidth + gap, y: paneY, width: paneWidth, height: paneHeight),
        cornerWidth: 40,
        cornerHeight: 40,
        transform: nil
    )
    context.addPath(leftPane)
    context.fillPath()
    context.addPath(rightPane)
    context.fillPath()

    return context.makeImage()!
}

func writePNG(_ image: CGImage, size: Int, to url: URL) {
    let space = CGColorSpace(name: CGColorSpace.sRGB)!
    let context = CGContext(
        data: nil,
        width: size,
        height: size,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: space,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )!
    context.interpolationQuality = .high
    context.draw(image, in: CGRect(x: 0, y: 0, width: size, height: size))
    let scaled = context.makeImage()!
    let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(destination, scaled, nil)
    CGImageDestinationFinalize(destination)
}

let arguments = CommandLine.arguments
guard arguments.count == 2 else {
    fputs("usage: make-icon.swift <output.iconset directory>\n", stderr)
    exit(64)
}

let output = URL(fileURLWithPath: arguments[1], isDirectory: true)
try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
let base = makeIcon()
let entries: [(String, Int)] = [
    ("icon_16x16.png", 16),
    ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32),
    ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128),
    ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256),
    ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512),
    ("icon_512x512@2x.png", 1024),
]
for (name, size) in entries {
    writePNG(base, size: size, to: output.appendingPathComponent(name))
}

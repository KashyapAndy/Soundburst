// Regenerates Soundburst's macOS app icon set from the square artwork, following Apple's
// macOS icon grid: on a 1024 canvas the icon body is 824x824, centered (100px margin),
// with rounded corners, transparent surroundings and a soft drop shadow.
//
// Usage (from the repo root):
//   swift AppStore/IconSource/make_icons.swift \
//     AppStore/IconSource/soundburst-artwork-1024.png Soundburst/Assets.xcassets/AppIcon.appiconset
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

let args = CommandLine.arguments
guard args.count == 3 else { fatalError("usage: make_icons <artwork.png> <AppIcon.appiconset>") }
guard let src = CGImageSourceCreateWithURL(URL(fileURLWithPath: args[1]) as CFURL, nil),
      let art = CGImageSourceCreateImageAtIndex(src, 0, nil) else { fatalError("can't read artwork") }

// (filename, pixel size) for every slot in Contents.json
let outputs: [(String, Int)] = [
    ("icon_16x16.png", 16), ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32), ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128), ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256), ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512), ("icon_512x512@2x.png", 1024),
]

for (name, size) in outputs {
    let s = CGFloat(size)
    let scale = s / 1024
    let body = CGRect(x: 100 * scale, y: 100 * scale, width: 824 * scale, height: 824 * scale)
    // Slightly larger than Apple's ~22.5% so the artwork's own dark corners are fully clipped.
    let radius = body.width * 0.23
    let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
                        space: CGColorSpace(name: CGColorSpace.sRGB)!,
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.interpolationQuality = .high
    let shape = CGPath(roundedRect: body, cornerWidth: radius, cornerHeight: radius, transform: nil)

    // Soft shadow under the body (y is up in Core Graphics, so a negative offset falls downward).
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -10 * scale), blur: 22 * scale,
                  color: CGColor(gray: 0, alpha: 0.35))
    ctx.addPath(shape)
    ctx.setFillColor(CGColor(gray: 0.1, alpha: 1))
    ctx.fillPath()
    ctx.restoreGState()

    // Artwork clipped to the rounded body. The artwork's own rounded square has much rounder
    // corners (~35% radius) with gray outside them, so draw it 12% larger than the body: its
    // corners then fall outside the clip and no gray shows. The rays stay well inside.
    let zoom: CGFloat = 1.12
    let artRect = body.insetBy(dx: -body.width * (zoom - 1) / 2, dy: -body.height * (zoom - 1) / 2)
    ctx.saveGState()
    ctx.addPath(shape)
    ctx.clip()
    ctx.draw(art, in: artRect)
    ctx.restoreGState()

    let out = URL(fileURLWithPath: args[2]).appendingPathComponent(name)
    let dest = CGImageDestinationCreateWithURL(out as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, ctx.makeImage()!, nil)
    guard CGImageDestinationFinalize(dest) else { fatalError("can't write \(name)") }
    print("wrote \(name) (\(size)px)")
}

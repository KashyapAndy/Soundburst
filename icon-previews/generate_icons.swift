import AppKit

enum IconState: String, CaseIterable {
    case green
    case orange
    case red
}

struct Palette {
    let inner: NSColor
    let mid: NSColor
    let outer: NSColor
    let background: NSColor
}

func palette(for state: IconState) -> Palette {
    switch state {
    case .green:
        // Mostly green/yellow, minimal warm edge
        return Palette(
            inner: NSColor(calibratedRed: 0.27, green: 0.92, blue: 0.43, alpha: 1),
            mid: NSColor(calibratedRed: 0.70, green: 0.86, blue: 0.18, alpha: 1),
            outer: NSColor(calibratedRed: 0.95, green: 0.72, blue: 0.15, alpha: 1),
            background: NSColor(calibratedRed: 0.10, green: 0.06, blue: 0.11, alpha: 1)
        )
    case .orange:
        // Balanced green->orange->red
        return Palette(
            inner: NSColor(calibratedRed: 0.38, green: 0.90, blue: 0.34, alpha: 1),
            mid: NSColor(calibratedRed: 0.98, green: 0.62, blue: 0.12, alpha: 1),
            outer: NSColor(calibratedRed: 0.95, green: 0.26, blue: 0.16, alpha: 1),
            background: NSColor(calibratedRed: 0.12, green: 0.07, blue: 0.11, alpha: 1)
        )
    case .red:
        // Hotter map: orange near center, red edges
        return Palette(
            inner: NSColor(calibratedRed: 0.96, green: 0.60, blue: 0.12, alpha: 1),
            mid: NSColor(calibratedRed: 0.95, green: 0.34, blue: 0.17, alpha: 1),
            outer: NSColor(calibratedRed: 0.88, green: 0.16, blue: 0.16, alpha: 1),
            background: NSColor(calibratedRed: 0.13, green: 0.06, blue: 0.09, alpha: 1)
        )
    }
}

func blend(_ a: NSColor, _ b: NSColor, t: CGFloat) -> NSColor {
    let t = max(0, min(1, t))
    guard let a = a.usingColorSpace(.deviceRGB), let b = b.usingColorSpace(.deviceRGB) else { return a }
    return NSColor(
        calibratedRed: a.redComponent + (b.redComponent - a.redComponent) * t,
        green: a.greenComponent + (b.greenComponent - a.greenComponent) * t,
        blue: a.blueComponent + (b.blueComponent - a.blueComponent) * t,
        alpha: a.alphaComponent + (b.alphaComponent - a.alphaComponent) * t
    )
}

func gradientColor(progress: CGFloat, palette: Palette) -> NSColor {
    let p = max(0, min(1, progress))
    if p < 0.55 {
        return blend(palette.inner, palette.mid, t: p / 0.55)
    }
    return blend(palette.mid, palette.outer, t: (p - 0.55) / 0.45)
}

func drawIcon(state: IconState, size: CGFloat = 256) -> NSImage {
    let palette = palette(for: state)
    let image = NSImage(size: NSSize(width: size, height: size))
    image.lockFocus()

    // Rounded square background like your sample icon
    let inset: CGFloat = 8
    let rect = NSRect(x: inset, y: inset, width: size - inset * 2, height: size - inset * 2)
    let bgPath = NSBezierPath(roundedRect: rect, xRadius: 38, yRadius: 38)
    palette.background.setFill()
    bgPath.fill()

    // Soft vignette
    NSColor.black.withAlphaComponent(0.28).setStroke()
    bgPath.lineWidth = 2
    bgPath.stroke()

    let c = CGPoint(x: size / 2, y: size / 2)
    let rayCount = 14
    let innerR: CGFloat = 20
    let longR: CGFloat = 86
    let shortR: CGFloat = 62

    for i in 0..<rayCount {
        let a = (2 * CGFloat.pi * CGFloat(i) / CGFloat(rayCount)) - (.pi / 2)
        let d = CGPoint(x: cos(a), y: sin(a))
        let outer = (i % 2 == 0) ? longR : shortR
        let segs = 10

        for s in 0..<segs {
            let t0 = CGFloat(s) / CGFloat(segs)
            let t1 = CGFloat(s + 1) / CGFloat(segs)
            let r0 = innerR + (outer - innerR) * t0
            let r1 = innerR + (outer - innerR) * t1

            let p0 = CGPoint(x: c.x + d.x * r0, y: c.y + d.y * r0)
            let p1 = CGPoint(x: c.x + d.x * r1, y: c.y + d.y * r1)

            let col = gradientColor(progress: (t0 + t1) * 0.5, palette: palette)
            col.withAlphaComponent(0.98).setStroke()

            let w = max(4.0, 13.0 - t0 * 8.5)
            let path = NSBezierPath()
            path.lineCapStyle = .round
            path.lineWidth = w
            path.move(to: p0)
            path.line(to: p1)
            path.stroke()
        }
    }

    NSColor.white.withAlphaComponent(0.95).setFill()
    NSBezierPath(ovalIn: NSRect(x: c.x - 11, y: c.y - 11, width: 22, height: 22)).fill()

    image.unlockFocus()
    return image
}

func writePNG(_ image: NSImage, path: String) {
    guard
        let tiff = image.tiffRepresentation,
        let rep = NSBitmapImageRep(data: tiff),
        let data = rep.representation(using: .png, properties: [:])
    else {
        fputs("encode failed: \(path)\n", stderr)
        return
    }
    try? data.write(to: URL(fileURLWithPath: path))
}

let out = "/Users/anirudhkashyap/Documents/Projects/Soundburst/icon-previews"
for state in IconState.allCases {
    let img = drawIcon(state: state)
    writePNG(img, path: "\(out)/burst-\(state.rawValue).png")
}
print("Wrote distinct state icons to \(out)")

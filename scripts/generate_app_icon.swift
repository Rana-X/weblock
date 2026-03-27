import AppKit

struct IconSpec {
    let filename: String
    let pixels: Int
}

let specs: [IconSpec] = [
    .init(filename: "icon-20@2x.png", pixels: 40),
    .init(filename: "icon-20@3x.png", pixels: 60),
    .init(filename: "icon-29@2x.png", pixels: 58),
    .init(filename: "icon-29@3x.png", pixels: 87),
    .init(filename: "icon-40@2x.png", pixels: 80),
    .init(filename: "icon-40@3x.png", pixels: 120),
    .init(filename: "icon-60@2x.png", pixels: 120),
    .init(filename: "icon-60@3x.png", pixels: 180),
    .init(filename: "icon-20@1x-ipad.png", pixels: 20),
    .init(filename: "icon-20@2x-ipad.png", pixels: 40),
    .init(filename: "icon-29@1x-ipad.png", pixels: 29),
    .init(filename: "icon-29@2x-ipad.png", pixels: 58),
    .init(filename: "icon-40@1x-ipad.png", pixels: 40),
    .init(filename: "icon-40@2x-ipad.png", pixels: 80),
    .init(filename: "icon-76@1x.png", pixels: 76),
    .init(filename: "icon-76@2x.png", pixels: 152),
    .init(filename: "icon-83.5@2x.png", pixels: 167),
    .init(filename: "icon-1024.png", pixels: 1024),
]

let outputPath = CommandLine.arguments.dropFirst().first
    ?? "KeywordBlockerApp/Assets.xcassets/AppIcon.appiconset"
let outputURL = URL(fileURLWithPath: outputPath, isDirectory: true)

let fileManager = FileManager.default
try fileManager.createDirectory(at: outputURL, withIntermediateDirectories: true)

func makeIcon(size: CGFloat) -> NSImage {
    let image = NSImage(size: NSSize(width: size, height: size))

    image.lockFocus()
    defer { image.unlockFocus() }

    let rect = NSRect(x: 0, y: 0, width: size, height: size)
    NSColor.clear.setFill()
    rect.fill()

    let inset = size * 0.032
    let backgroundRect = rect.insetBy(dx: inset, dy: inset)
    let backgroundRadius = size * 0.23
    let backgroundPath = NSBezierPath(
        roundedRect: backgroundRect,
        xRadius: backgroundRadius,
        yRadius: backgroundRadius
    )

    let backgroundGradient = NSGradient(
        colors: [
            NSColor(calibratedRed: 0.05, green: 0.17, blue: 0.29, alpha: 1),
            NSColor(calibratedRed: 0.08, green: 0.33, blue: 0.43, alpha: 1),
            NSColor(calibratedRed: 0.13, green: 0.43, blue: 0.56, alpha: 1),
        ]
    )!
    backgroundGradient.draw(in: backgroundPath, angle: -90)

    let glowPath = NSBezierPath(ovalIn: NSRect(
        x: size * 0.14,
        y: size * 0.60,
        width: size * 0.72,
        height: size * 0.30
    ))
    NSColor(calibratedWhite: 1, alpha: 0.12).setFill()
    glowPath.fill()

    let shield = NSBezierPath()
    shield.move(to: NSPoint(x: size * 0.50, y: size * 0.78))
    shield.line(to: NSPoint(x: size * 0.72, y: size * 0.69))
    shield.curve(
        to: NSPoint(x: size * 0.66, y: size * 0.33),
        controlPoint1: NSPoint(x: size * 0.74, y: size * 0.55),
        controlPoint2: NSPoint(x: size * 0.73, y: size * 0.41)
    )
    shield.curve(
        to: NSPoint(x: size * 0.50, y: size * 0.20),
        controlPoint1: NSPoint(x: size * 0.63, y: size * 0.27),
        controlPoint2: NSPoint(x: size * 0.56, y: size * 0.22)
    )
    shield.curve(
        to: NSPoint(x: size * 0.34, y: size * 0.33),
        controlPoint1: NSPoint(x: size * 0.44, y: size * 0.22),
        controlPoint2: NSPoint(x: size * 0.37, y: size * 0.27)
    )
    shield.curve(
        to: NSPoint(x: size * 0.28, y: size * 0.69),
        controlPoint1: NSPoint(x: size * 0.27, y: size * 0.41),
        controlPoint2: NSPoint(x: size * 0.26, y: size * 0.55)
    )
    shield.close()

    NSColor(calibratedRed: 0.98, green: 0.99, blue: 0.96, alpha: 1).setFill()
    shield.fill()

    let slash = NSBezierPath(roundedRect: NSRect(
        x: size * 0.33,
        y: size * 0.44,
        width: size * 0.34,
        height: size * 0.10
    ), xRadius: size * 0.05, yRadius: size * 0.05)
    var transform = AffineTransform()
    transform.translate(x: size * 0.50, y: size * 0.49)
    transform.rotate(byDegrees: -18)
    transform.translate(x: -size * 0.50, y: -size * 0.49)
    slash.transform(using: transform)
    NSColor(calibratedRed: 0.10, green: 0.34, blue: 0.43, alpha: 1).setFill()
    slash.fill()

    let trim = NSBezierPath(roundedRect: NSRect(
        x: size * 0.40,
        y: size * 0.60,
        width: size * 0.20,
        height: size * 0.025
    ), xRadius: size * 0.012, yRadius: size * 0.012)
    NSColor(calibratedRed: 0.10, green: 0.34, blue: 0.43, alpha: 0.55).setFill()
    trim.fill()

    return image
}

func pngData(from image: NSImage) -> Data? {
    guard let tiff = image.tiffRepresentation,
          let bitmap = NSBitmapImageRep(data: tiff) else {
        return nil
    }

    return bitmap.representation(using: .png, properties: [:])
}

for spec in specs {
    let icon = makeIcon(size: CGFloat(spec.pixels))
    guard let data = pngData(from: icon) else {
        fatalError("Could not generate PNG for \(spec.filename)")
    }

    try data.write(to: outputURL.appendingPathComponent(spec.filename), options: .atomic)
}

print("Generated \(specs.count) app icon files in \(outputURL.path)")

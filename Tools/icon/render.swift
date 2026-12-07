// Renders Design/AppIcon/AppIcon.svg into every size of the macOS app icon set, using the SVG
// support built into AppKit (no other tools needed). Run with `just icon`.
import AppKit

let root = URL(fileURLWithPath: CommandLine.arguments[1])
let svg = root.appendingPathComponent("Design/AppIcon/AppIcon.svg")
let set = root.appendingPathComponent("MenuBar/Assets.xcassets/AppIcon.appiconset")

guard let image = NSImage(contentsOf: svg) else {
    FileHandle.standardError.write("Couldn't read \(svg.path)\n".data(using: .utf8)!)
    exit(1)
}
try FileManager.default.createDirectory(at: set, withIntermediateDirectories: true)

struct Entry: Encodable { let idiom = "mac"; let size: String; let scale: String; let filename: String }
var entries: [Entry] = []

for points in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let pixels = points * scale
        let name = "icon_\(points)x\(points)\(scale == 2 ? "@2x" : "").png"
        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8,
            samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
            bytesPerRow: 0, bitsPerPixel: 0
        ) else { exit(1) }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        NSGraphicsContext.current?.imageInterpolation = .high
        image.draw(in: NSRect(x: 0, y: 0, width: pixels, height: pixels))
        NSGraphicsContext.restoreGraphicsState()
        try rep.representation(using: .png, properties: [:])!.write(to: set.appendingPathComponent(name))
        entries.append(Entry(size: "\(points)x\(points)", scale: "\(scale)x", filename: name))
    }
}

struct Contents: Encodable {
    struct Info: Encodable { let version = 1; let author = "xcode" }
    let images: [Entry]
    let info = Info()
}
let encoder = JSONEncoder()
encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
try encoder.encode(Contents(images: entries)).write(to: set.appendingPathComponent("Contents.json"))
try #"{ "info" : { "author" : "xcode", "version" : 1 } }"#.write(
    to: set.deletingLastPathComponent().appendingPathComponent("Contents.json"), atomically: true, encoding: .utf8
)
print("Wrote \(entries.count) images to \(set.path)")

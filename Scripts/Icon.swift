// Run with swift -swift-version 6 Scripts/Icon.swift from the repository root.
import AppKit

let catalog = URL(filePath: "Assets.xcassets", directoryHint: .isDirectory)
let folder = catalog.appending(path: "AppIcon.appiconset")
try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
func write(_ object: Any, at url: URL) throws {
    try JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted,.sortedKeys]).write(to: url)
}
let info: [String: Any] = ["version":1, "author":"xcode"]
try write(["info":info], at: catalog.appending(path: "Contents.json"))

let artwork = URL(filePath: "Docs/Beebo.png")
let src = CGImageSourceCreateWithURL(artwork as CFURL, nil)!

// Render once at full size. Downsample with ImageIO for the small Dock sizes.
@MainActor func icon() -> Data {
    let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 1024, pixelsHigh: 1024,
                                  bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                  colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    let context = NSGraphicsContext(bitmapImageRep: bitmap)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = context
    defer { NSGraphicsContext.restoreGraphicsState() }
    let canvas = context.cgContext
    let tile = NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824),
                            xRadius: 191, yRadius: 191)
    canvas.saveGState()
    canvas.setShadow(offset: CGSize(width: 0, height: -12), blur: 17,
                     color: NSColor.black.withAlphaComponent(0.24).cgColor)
    NSColor.orange.setFill()
    tile.fill()
    canvas.restoreGState()
    let gradient = NSGradient(colors: [
        NSColor(srgbRed: 1, green: 0.43, blue: 0.10, alpha: 1),
        NSColor(srgbRed: 1, green: 0.69, blue: 0.16, alpha: 1),
        NSColor(srgbRed: 1, green: 0.88, blue: 0.48, alpha: 1)
    ])!
    gradient.draw(in: tile, angle: 80)
    canvas.interpolationQuality = .high
    canvas.setShadow(offset: CGSize(width: 0, height: -9), blur: 13,
                     color: NSColor.brown.withAlphaComponent(0.3).cgColor)
    canvas.draw(CGImageSourceCreateImageAtIndex(src, 0, nil)!,
                in: CGRect(x: 107, y: 109, width: 826, height: 826))
    context.flushGraphics()
    return bitmap.representation(using: .png, properties: [:])!
}

func png(_ source: CGImageSource, size: Int) -> Data {
    let options: [CFString: Any] = [
        kCGImageSourceCreateThumbnailFromImageAlways: true,
        kCGImageSourceThumbnailMaxPixelSize: size
    ]
    let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)!
    return NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])!
}

let tile = CGImageSourceCreateWithData(icon() as CFData, nil)!
var entries = [[String:String]]()
for point in [16,32,128,256,512] {
    for scale in [1,2] {
        let name = "Beebo-\(point)@\(scale)x.png"
        try png(tile, size: point * scale).write(to:folder.appending(path:name))
        entries.append(["size":"\(point)x\(point)","scale":"\(scale)x","idiom":"mac","filename":name])
    }
}
try write(["info":info,"images":entries], at:folder.appending(path:"Contents.json"))
// Compile a single small sidebar asset. The full artwork stays in Docs.
let mascot = catalog.appending(path:"Mascot.imageset")
try FileManager.default.createDirectory(at: mascot, withIntermediateDirectories: true)
try png(src, size: 144).write(to: mascot.appending(path: "Mascot.png"))
try write(["info":info,"images":[["idiom":"universal","filename":"Mascot.png","scale":"1x"]]],at:mascot.appending(path:"Contents.json"))

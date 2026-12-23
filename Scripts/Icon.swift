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

@MainActor func logo(_ size: Int, tile: Bool) throws -> Data {
    let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size,
                                 bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                 colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    let ctx = NSGraphicsContext(bitmapImageRep: bitmap)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = ctx
    defer { NSGraphicsContext.restoreGraphicsState() }
    let g = ctx.cgContext
    g.scaleBy(x: CGFloat(size)/1024, y: CGFloat(size)/1024)
    func color(_ n: Int) -> NSColor {
        NSColor(srgbRed: CGFloat(n >> 16)/255, green: CGFloat((n>>8) & 255)/255, blue: CGFloat(n&255)/255, alpha: 1)
    }
    let black = color(0x231d22)
    let gold = color(0xffc12f)
    func capsule(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat, _ fill: NSColor) {
        fill.setFill()
        NSBezierPath(roundedRect: NSRect(x:x,y:y,width:w,height:h), xRadius:r,yRadius:r).fill()
    }
    if tile {
        g.saveGState()
        g.setShadow(offset: CGSize(width:0,height:-12), blur: 17, color: NSColor.black.withAlphaComponent(0.24).cgColor)
        capsule(100,100,824,824,191,gold)
        g.restoreGState()
        let shape = NSBezierPath(roundedRect: NSRect(x:100,y:100,width:824,height:824), xRadius:191,yRadius:191)
        NSGradient(colors:[color(0xffad1d),color(0xffce3a),color(0xffe890)])!.draw(in: shape, angle: 83)
    } else {
        g.translateBy(x:-195, y:-193)
        g.scaleBy(x:1.38, y:1.38)
    }
    for side: CGFloat in [-1,1] {
        g.saveGState()
        g.translateBy(x:512,y:512)
        g.scaleBy(x:side,y:1)
        g.saveGState()
        g.translateBy(x:200,y:-30)
        g.rotate(by:-0.56)
        capsule(-80,-105,173,265,86, tile ? color(0xfff9e5) : gold)
        g.restoreGState()
        let a = NSBezierPath()
        a.move(to: NSPoint(x:54,y:136))
        a.curve(to: NSPoint(x:156,y:252),controlPoint1: NSPoint(x:64,y:210),controlPoint2: NSPoint(x:112,y:250))
        a.lineWidth = 31
        black.setStroke()
        a.stroke()
        capsule(125,219,69,69,35,black)
        g.restoreGState()
    }
    capsule(336,283,352,438,176,black)
    for x in [423,550] { capsule(CGFloat(x),540,51,82,26,color(0xfff8d9)) }
    let smile = NSBezierPath()
    smile.move(to: .init(x:468,y:512))
    smile.curve(to: .init(x:556,y:512),controlPoint1:.init(x:486,y:478),controlPoint2:.init(x:538,y:478))
    smile.lineWidth=21
    smile.lineCapStyle = .round
    gold.setStroke()
    smile.stroke()
    capsule(333,405,358,40,20,gold)
    capsule(383,333,258,32,16,gold)
    capsule(485,206,54,100,27,black)
    capsule(398,191,228,46,23,black)
    ctx.flushGraphics()
    return bitmap.representation(using:.png,properties:[:])!
}
var entries = [[String:String]]()
for point in [16,32,128,256,512] {
    for scale in [1,2] {
        let name = "Beebo-\(point)@\(scale)x.png"
        try logo(point*scale,tile:true).write(to:folder.appending(path:name))
        entries.append(["size":"\(point)x\(point)","scale":"\(scale)x","idiom":"mac","filename":name])
    }
}
try write(["info":info,"images":entries], at:folder.appending(path:"Contents.json"))
let brand = catalog.appending(path:"Brand.imageset")
try FileManager.default.createDirectory(at: brand, withIntermediateDirectories:true)
try logo(256,tile:false).write(to:brand.appending(path:"Bee.png"))
try write(["info":info,"images":[["idiom":"universal","filename":"Bee.png","scale":"1x"]]],at:brand.appending(path:"Contents.json"))

// Compile a single small sidebar asset. The full artwork stays in Docs.
let mascot = catalog.appending(path:"Mascot.imageset")
try FileManager.default.createDirectory(at: mascot, withIntermediateDirectories: true)
let src = CGImageSourceCreateWithURL(URL(filePath:"Docs/Beebo.png") as CFURL, nil)!
let properties: [CFString:Any] = [kCGImageSourceCreateThumbnailFromImageAlways:true, kCGImageSourceThumbnailMaxPixelSize:144]
let thumb = CGImageSourceCreateThumbnailAtIndex(src,0,properties as CFDictionary)!
try NSBitmapImageRep(cgImage:thumb).representation(using:.png,properties:[:])!.write(to:mascot.appending(path:"Mascot.png"))
try write(["info":info,"images":[["idiom":"universal","filename":"Mascot.png","scale":"1x"]]],at:mascot.appending(path:"Contents.json"))

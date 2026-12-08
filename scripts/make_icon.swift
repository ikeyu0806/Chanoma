// Draws the Chanoma app icon (a raku tea bowl seen from the side) and writes
// every size into the macOS AppIcon set.
//
//   swift scripts/make_icon.swift [output-dir]
//
// The artwork is defined on a 120×120 tile and scaled onto the standard
// macOS 1024 canvas (824 px body, 100 px margin).
import AppKit
import CoreGraphics

let outDir = CommandLine.arguments.count > 1
    ? CommandLine.arguments[1]
    : "macos/Runner/Assets.xcassets/AppIcon.appiconset"

func color(_ hex: UInt32) -> CGColor {
    CGColor(
        srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
        green: CGFloat((hex >> 8) & 0xFF) / 255,
        blue: CGFloat(hex & 0xFF) / 255,
        alpha: 1)
}

let paper = color(0xF3EEE4)
let paperEdge = color(0xD9CFBF)
let clay = color(0x5E4D3D)
let matcha = color(0x8FA37A)

func render(size: Int) -> Data {
    let ctx = CGContext(
        data: nil, width: size, height: size, bitsPerComponent: 8,
        bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    let s = CGFloat(size) / 1024
    // Flip to a top-left origin and map the 120-unit tile onto the body.
    ctx.translateBy(x: 0, y: CGFloat(size))
    ctx.scaleBy(x: 1, y: -1)
    ctx.translateBy(x: 100 * s, y: 100 * s)
    let k = 824 * s / 120
    ctx.scaleBy(x: k, y: k)

    let tile = CGPath(
        roundedRect: CGRect(x: 0, y: 0, width: 120, height: 120),
        cornerWidth: 28, cornerHeight: 28, transform: nil)
    ctx.addPath(tile)
    ctx.setFillColor(paper)
    ctx.fillPath()
    ctx.addPath(tile)
    ctx.setStrokeColor(paperEdge)
    ctx.setLineWidth(max(0.5, 1 / k))
    ctx.strokePath()

    // Bowl body.
    let bowl = CGMutablePath()
    bowl.move(to: CGPoint(x: 28, y: 40))
    bowl.addLine(to: CGPoint(x: 92, y: 40))
    bowl.addQuadCurve(to: CGPoint(x: 60, y: 86), control: CGPoint(x: 90, y: 84))
    bowl.addQuadCurve(to: CGPoint(x: 28, y: 40), control: CGPoint(x: 30, y: 84))
    bowl.closeSubpath()
    ctx.addPath(bowl)
    ctx.setFillColor(clay)
    ctx.fillPath()

    // Matcha-green glaze running down from the rim.
    let glaze = CGMutablePath()
    glaze.move(to: CGPoint(x: 29, y: 40))
    glaze.addLine(to: CGPoint(x: 91, y: 40))
    glaze.addLine(to: CGPoint(x: 90, y: 52))
    glaze.addQuadCurve(to: CGPoint(x: 60, y: 54), control: CGPoint(x: 76, y: 58))
    glaze.addQuadCurve(to: CGPoint(x: 30, y: 56), control: CGPoint(x: 44, y: 50))
    glaze.closeSubpath()
    ctx.addPath(glaze)
    ctx.setFillColor(matcha)
    ctx.fillPath()

    // Foot ring.
    ctx.addPath(CGPath(
        roundedRect: CGRect(x: 48, y: 86, width: 24, height: 6),
        cornerWidth: 2, cornerHeight: 2, transform: nil))
    ctx.setFillColor(clay)
    ctx.fillPath()

    let rep = NSBitmapImageRep(cgImage: ctx.makeImage()!)
    return rep.representation(using: .png, properties: [:])!
}

for size in [16, 32, 64, 128, 256, 512, 1024] {
    let url = URL(fileURLWithPath: outDir).appendingPathComponent("app_icon_\(size).png")
    try! render(size: size).write(to: url)
    print("wrote \(url.path)")
}

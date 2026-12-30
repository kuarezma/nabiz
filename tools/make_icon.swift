// Uygulama ikonunu çizer: swift tools/make_icon.swift <cikti.png>
import AppKit

let size = 1024
let space = CGColorSpace(name: CGColorSpace.sRGB)!
let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
                    space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!

func color(_ r: Int, _ g: Int, _ b: Int, _ a: CGFloat = 1) -> CGColor {
    CGColor(colorSpace: space, components: [CGFloat(r) / 255, CGFloat(g) / 255, CGFloat(b) / 255, a])!
}
func gradient(_ colors: [CGColor]) -> CGGradient {
    CGGradient(colorsSpace: space, colors: colors as CFArray, locations: nil)!
}

// macOS ikon ızgarası: 824'lük yuvarlak köşeli kare
let tile = CGRect(x: 100, y: 100, width: 824, height: 824)
let shape = CGPath(roundedRect: tile, cornerWidth: 186, cornerHeight: 186, transform: nil)

ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -14), blur: 30, color: color(0, 0, 0, 0.35))
ctx.addPath(shape)
ctx.setFillColor(color(30, 27, 75))
ctx.fillPath()
ctx.restoreGState()

ctx.saveGState()
ctx.addPath(shape)
ctx.clip()
ctx.drawLinearGradient(gradient([color(67, 56, 202), color(30, 27, 75), color(12, 10, 34)]),
                       start: CGPoint(x: 100, y: 924), end: CGPoint(x: 924, y: 100), options: [])
ctx.drawRadialGradient(gradient([color(168, 85, 247, 0.55), color(168, 85, 247, 0)]),
                       startCenter: CGPoint(x: 760, y: 800), startRadius: 0,
                       endCenter: CGPoint(x: 760, y: 800), endRadius: 520, options: [])

// Alt kısımda kaynak çubukları
let heights: [CGFloat] = [110, 180, 140, 250, 200]
let tints = [color(99, 102, 241), color(168, 85, 247), color(245, 148, 28), color(20, 184, 166), color(34, 197, 94)]
for (index, height) in heights.enumerated() {
    let bar = CGRect(x: 232 + CGFloat(index) * 120, y: 206, width: 80, height: height)
    ctx.addPath(CGPath(roundedRect: bar, cornerWidth: 26, cornerHeight: 26, transform: nil))
    ctx.setFillColor(tints[index].copy(alpha: 0.9)!)
    ctx.fillPath()
}

// Nabız çizgisi
let points: [CGPoint] = [(150, 610), (330, 610), (388, 690), (470, 500), (548, 800), (626, 560), (676, 610), (874, 610)]
    .map { CGPoint(x: $0.0, y: $0.1) }
let pulse = CGMutablePath()
pulse.addLines(between: points)

ctx.setLineCap(.round)
ctx.setLineJoin(.round)
ctx.saveGState()
ctx.setShadow(offset: .zero, blur: 44, color: color(103, 232, 249, 0.95))
ctx.addPath(pulse)
ctx.setStrokeColor(color(103, 232, 249))
ctx.setLineWidth(46)
ctx.strokePath()
ctx.restoreGState()

ctx.saveGState()
ctx.addPath(pulse)
ctx.setLineWidth(46)
ctx.replacePathWithStrokedPath()
ctx.clip()
ctx.drawLinearGradient(gradient([color(103, 232, 249), color(255, 255, 255), color(216, 180, 254)]),
                       start: CGPoint(x: 150, y: 0), end: CGPoint(x: 874, y: 0), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
ctx.restoreGState()
ctx.restoreGState()

ctx.addPath(shape)
ctx.setStrokeColor(color(255, 255, 255, 0.14))
ctx.setLineWidth(3)
ctx.strokePath()

let rep = NSBitmapImageRep(cgImage: ctx.makeImage()!)
try rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))

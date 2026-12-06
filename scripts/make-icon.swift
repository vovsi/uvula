// Renders the 1024×1024 app icon master. Usage: swift scripts/make-icon.swift <out.png>
// Uvula: a black notch at the top of the icon with a glowing drop hanging from it.
import AppKit

let size: CGFloat = 1024
let out = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "AppIcon.png"

func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(
        srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
        green: CGFloat((hex >> 8) & 0xFF) / 255,
        blue: CGFloat(hex & 0xFF) / 255,
        alpha: alpha
    )
}

let space = CGColorSpace(name: CGColorSpace.sRGB)!
let ctx = CGContext(
    data: nil, width: Int(size), height: Int(size), bitsPerComponent: 8, bytesPerRow: 0,
    space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
)!

func gradient(_ colors: [CGColor], _ locations: [CGFloat]) -> CGGradient {
    CGGradient(colorsSpace: space, colors: colors as CFArray, locations: locations)!
}

func glow(_ center: CGPoint, _ radius: CGFloat, _ hex: UInt32, _ alpha: CGFloat) {
    ctx.drawRadialGradient(
        gradient([color(hex, alpha), color(hex, 0)], [0, 1]),
        startCenter: center, startRadius: 0, endCenter: center, endRadius: radius, options: []
    )
}

// macOS icon grid: 824pt body centred on a 1024 canvas, leaving room for the drop shadow.
let body = CGRect(x: 100, y: 100, width: 824, height: 824)
let bodyPath = CGPath(roundedRect: body, cornerWidth: 185, cornerHeight: 185, transform: nil)

// Drop shadow under the body.
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -12), blur: 28, color: color(0x000000, 0.45))
ctx.addPath(bodyPath)
ctx.setFillColor(color(0x0B0D1F))
ctx.fillPath()
ctx.restoreGState()

// Everything else stays inside the body.
ctx.saveGState()
ctx.addPath(bodyPath)
ctx.clip()

// Body: deep night gradient with soft glows.
ctx.drawLinearGradient(
    gradient([color(0x1E2156), color(0x12122E), color(0x07080F)], [0, 0.5, 1]),
    start: CGPoint(x: 512, y: 924), end: CGPoint(x: 512, y: 100), options: []
)
glow(CGPoint(x: 230, y: 300), 420, 0x8B5CF6, 0.40)
glow(CGPoint(x: 830, y: 260), 380, 0x22D3EE, 0.22)
glow(CGPoint(x: 512, y: 520), 330, 0xFB7185, 0.30)

// The notch: flush with the top edge, concave shoulders, rounded bottom corners.
let top = body.maxY
let notchBottom = top - 168
let notchHalf: CGFloat = 210
let shoulder: CGFloat = 34
let corner: CGFloat = 64
let notch = CGMutablePath()
notch.move(to: CGPoint(x: 512 - notchHalf - shoulder, y: top + 2))
notch.addQuadCurve(to: CGPoint(x: 512 - notchHalf, y: top - shoulder), control: CGPoint(x: 512 - notchHalf, y: top))
notch.addLine(to: CGPoint(x: 512 - notchHalf, y: notchBottom + corner))
notch.addQuadCurve(to: CGPoint(x: 512 - notchHalf + corner, y: notchBottom), control: CGPoint(x: 512 - notchHalf, y: notchBottom))
notch.addLine(to: CGPoint(x: 512 + notchHalf - corner, y: notchBottom))
notch.addQuadCurve(to: CGPoint(x: 512 + notchHalf, y: notchBottom + corner), control: CGPoint(x: 512 + notchHalf, y: notchBottom))
notch.addLine(to: CGPoint(x: 512 + notchHalf, y: top - shoulder))
notch.addQuadCurve(to: CGPoint(x: 512 + notchHalf + shoulder, y: top + 2), control: CGPoint(x: 512 + notchHalf, y: top))
notch.closeSubpath()

// The uvula: a drop hanging from the middle of the notch, with fillets where it joins it.
let neckTop = notchBottom
let neckHalf: CGFloat = 30
let fillet: CGFloat = 30
let bulbCenter = CGPoint(x: 512, y: notchBottom - 228)
let bulbRadius: CGFloat = 92
let drop = CGMutablePath()
drop.move(to: CGPoint(x: 512 - neckHalf - fillet, y: neckTop + 4))
drop.addLine(to: CGPoint(x: 512 - neckHalf - fillet, y: neckTop))
drop.addQuadCurve(to: CGPoint(x: 512 - neckHalf, y: neckTop - fillet), control: CGPoint(x: 512 - neckHalf, y: neckTop))
drop.addCurve(
    to: CGPoint(x: bulbCenter.x - bulbRadius, y: bulbCenter.y),
    control1: CGPoint(x: 512 - neckHalf, y: bulbCenter.y + 90),
    control2: CGPoint(x: bulbCenter.x - bulbRadius, y: bulbCenter.y + 70)
)
drop.addArc(center: bulbCenter, radius: bulbRadius, startAngle: .pi, endAngle: 2 * .pi, clockwise: false)
drop.addCurve(
    to: CGPoint(x: 512 + neckHalf, y: neckTop - fillet),
    control1: CGPoint(x: bulbCenter.x + bulbRadius, y: bulbCenter.y + 70),
    control2: CGPoint(x: 512 + neckHalf, y: bulbCenter.y + 90)
)
drop.addQuadCurve(to: CGPoint(x: 512 + neckHalf + fillet, y: neckTop), control: CGPoint(x: 512 + neckHalf, y: neckTop))
drop.addLine(to: CGPoint(x: 512 + neckHalf + fillet, y: neckTop + 4))
drop.closeSubpath()

// Glow of the drop on the background.
ctx.saveGState()
ctx.setShadow(offset: .zero, blur: 90, color: color(0xFB7185, 0.85))
ctx.addPath(drop)
ctx.setFillColor(color(0xF43F5E))
ctx.fillPath()
ctx.restoreGState()

// Drop body: grows out of the black notch and lights up towards the tip.
ctx.saveGState()
ctx.addPath(drop)
ctx.clip()
ctx.drawLinearGradient(
    gradient([color(0x000000), color(0x3B0A2A), color(0xE11D74), color(0xFB7185), color(0xFDBA74)],
             [0, 0.18, 0.55, 0.82, 1]),
    start: CGPoint(x: 512, y: neckTop), end: CGPoint(x: 512, y: bulbCenter.y - bulbRadius), options: []
)
// Inner light near the tip.
glow(CGPoint(x: bulbCenter.x + 18, y: bulbCenter.y - 34), 80, 0xFFE4D6, 0.55)
ctx.restoreGState()

// Specular highlight on the bulb.
ctx.saveGState()
ctx.addEllipse(in: CGRect(x: bulbCenter.x - 56, y: bulbCenter.y + 8, width: 34, height: 52))
ctx.setFillColor(color(0xFFFFFF, 0.55))
ctx.setShadow(offset: .zero, blur: 10, color: color(0xFFFFFF, 0.4))
ctx.fillPath()
ctx.restoreGState()

// Notch on top of the drop's root, with a soft shadow below.
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -14), blur: 36, color: color(0x000000, 0.7))
ctx.addPath(notch)
ctx.setFillColor(color(0x000000))
ctx.fillPath()
ctx.restoreGState()

// Camera lens in the notch.
let lens = CGRect(x: 512 - 20, y: notchBottom + 62, width: 40, height: 40)
ctx.saveGState()
ctx.addEllipse(in: lens)
ctx.clip()
ctx.drawRadialGradient(
    gradient([color(0x3B4A8C), color(0x0E1330), color(0x050608)], [0, 0.45, 1]),
    startCenter: CGPoint(x: lens.midX - 6, y: lens.midY + 6), startRadius: 0,
    endCenter: CGPoint(x: lens.midX, y: lens.midY), endRadius: 20, options: []
)
ctx.restoreGState()
ctx.addEllipse(in: CGRect(x: lens.midX - 9, y: lens.midY + 3, width: 7, height: 7))
ctx.setFillColor(color(0xFFFFFF, 0.5))
ctx.fillPath()

// Top sheen.
ctx.drawLinearGradient(
    gradient([color(0xFFFFFF, 0.08), color(0xFFFFFF, 0)], [0, 1]),
    start: CGPoint(x: 512, y: 924), end: CGPoint(x: 512, y: 600), options: []
)
ctx.restoreGState()

// Hairline rim.
ctx.saveGState()
ctx.addPath(CGPath(roundedRect: body.insetBy(dx: 1.5, dy: 1.5), cornerWidth: 183, cornerHeight: 183, transform: nil))
ctx.setStrokeColor(color(0xFFFFFF, 0.12))
ctx.setLineWidth(3)
ctx.strokePath()
ctx.restoreGState()

let image = ctx.makeImage()!
let rep = NSBitmapImageRep(cgImage: image)
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out))
print("Wrote \(out)")

// Draws Bullpen's app icon: an aubergine tile holding one message card, with three agents' avatar
// squares (Claude rust, Codex charcoal, Copilot indigo) lined up like a channel's messages.
// Usage: swift scripts/icon.swift out.png [size]
import AppKit

let args = CommandLine.arguments
let out = args.count > 1 ? args[1] : "Bullpen-1024.png"
let size = args.count > 2 ? CGFloat(Double(args[2]) ?? 1024) : 1024
let s = size / 1024

func hex(_ v: UInt32, _ a: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat((v >> 16) & 0xff) / 255, green: CGFloat((v >> 8) & 0xff) / 255, blue: CGFloat(v & 0xff) / 255, alpha: a)
}

let cs = CGColorSpace(name: CGColorSpace.sRGB)!
let ctx = CGContext(data: nil, width: Int(size), height: Int(size), bitsPerComponent: 8, bytesPerRow: 0,
                    space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
ctx.translateBy(x: 0, y: size)
ctx.scaleBy(x: 1, y: -1)

// macOS icon grid: an 824pt body inset 100pt, corner radius ~185.
let body = CGRect(x: 100 * s, y: 100 * s, width: 824 * s, height: 824 * s)
let tile = CGPath(roundedRect: body, cornerWidth: 185 * s, cornerHeight: 185 * s, transform: nil)

ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: 10 * s), blur: 28 * s, color: hex(0x000000, 0.35))
ctx.addPath(tile)
ctx.setFillColor(hex(0x3d1d3e))
ctx.fillPath()
ctx.restoreGState()

ctx.saveGState()
ctx.addPath(tile)
ctx.clip()
let grad = CGGradient(colorsSpace: cs, colors: [hex(0x55275a), hex(0x2f1730)] as CFArray, locations: [0, 1])!
ctx.drawLinearGradient(grad, start: CGPoint(x: 0, y: body.minY), end: CGPoint(x: 0, y: body.maxY), options: [])

// The card: the pane colour, with a tail at the lower left like a chat bubble.
let card = CGRect(x: 214 * s, y: 236 * s, width: 596 * s, height: 500 * s)
let bubble = CGMutablePath()
bubble.addRoundedRect(in: card, cornerWidth: 72 * s, cornerHeight: 72 * s)
bubble.move(to: CGPoint(x: card.minX + 120 * s, y: card.maxY - 4 * s))
bubble.addQuadCurve(to: CGPoint(x: card.minX + 84 * s, y: card.maxY + 84 * s), control: CGPoint(x: card.minX + 124 * s, y: card.maxY + 50 * s))
bubble.addQuadCurve(to: CGPoint(x: card.minX + 220 * s, y: card.maxY - 4 * s), control: CGPoint(x: card.minX + 170 * s, y: card.maxY + 60 * s))
bubble.closeSubpath()
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: 8 * s), blur: 24 * s, color: hex(0x1a0a1b, 0.45))
ctx.addPath(bubble)
ctx.setFillColor(hex(0xfdfcfd))
ctx.fillPath()
ctx.restoreGState()

// Three messages: avatar square, bold name bar, a line of text.
let colors: [UInt32] = [0xa04218, 0x3b363b, 0x5850bc]
let lines: [CGFloat] = [300, 236, 268]
for (i, c) in colors.enumerated() {
    let y = card.minY + 74 * s + CGFloat(i) * 128 * s
    let a = 88 * s
    ctx.addPath(CGPath(roundedRect: CGRect(x: card.minX + 64 * s, y: y, width: a, height: a), cornerWidth: 20 * s, cornerHeight: 20 * s, transform: nil))
    ctx.setFillColor(hex(c))
    ctx.fillPath()
    let x = card.minX + 64 * s + a + 32 * s
    ctx.addPath(CGPath(roundedRect: CGRect(x: x, y: y + 8 * s, width: 128 * s, height: 26 * s), cornerWidth: 13 * s, cornerHeight: 13 * s, transform: nil))
    ctx.setFillColor(hex(0x232123))
    ctx.fillPath()
    ctx.addPath(CGPath(roundedRect: CGRect(x: x, y: y + 52 * s, width: lines[i] * s, height: 22 * s), cornerWidth: 11 * s, cornerHeight: 11 * s, transform: nil))
    ctx.setFillColor(hex(0xc9c3c9))
    ctx.fillPath()
}

// The approve tick on the newest message: #review's green.
let tick = CGPoint(x: card.maxX - 92 * s, y: card.minY + 74 * s + 2 * 128 * s + 44 * s)
ctx.setFillColor(hex(0x007650))
ctx.fillEllipse(in: CGRect(x: tick.x - 44 * s, y: tick.y - 44 * s, width: 88 * s, height: 88 * s))
ctx.setStrokeColor(hex(0xfdfcfd))
ctx.setLineWidth(14 * s)
ctx.setLineCap(.round)
ctx.setLineJoin(.round)
ctx.move(to: CGPoint(x: tick.x - 20 * s, y: tick.y + 1 * s))
ctx.addLine(to: CGPoint(x: tick.x - 5 * s, y: tick.y + 16 * s))
ctx.addLine(to: CGPoint(x: tick.x + 21 * s, y: tick.y - 14 * s))
ctx.strokePath()
ctx.restoreGState()

let rep = NSBitmapImageRep(cgImage: ctx.makeImage()!)
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out))

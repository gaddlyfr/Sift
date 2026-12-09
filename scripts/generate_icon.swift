#!/usr/bin/env swift
// Generuje ikonę aplikacji MacSweep (czarne tło, fioletowy kryształ z iskrami).
// Użycie: swift scripts/generate_icon.swift MacSweep/Resources/Assets.xcassets/AppIcon.appiconset
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

let outputDirectory = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : ".")
let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!

func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(
        srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
        green: CGFloat((hex >> 8) & 0xFF) / 255,
        blue: CGFloat(hex & 0xFF) / 255,
        alpha: alpha
    )
}

let violetLight = color(0xB79CFF)
let violetDeep = color(0x6A3CF0)
let accent = CGGradient(colorsSpace: colorSpace, colors: [violetLight, violetDeep] as CFArray, locations: [0, 1])!

/// Czteroramienna iskra.
func sparklePath(center: CGPoint, radius: CGFloat) -> CGPath {
    let path = CGMutablePath()
    let inner = radius * 0.18
    let points = [
        CGPoint(x: center.x, y: center.y + radius),
        CGPoint(x: center.x + radius, y: center.y),
        CGPoint(x: center.x, y: center.y - radius),
        CGPoint(x: center.x - radius, y: center.y),
    ]
    path.move(to: points[0])
    for index in 1...4 {
        let point = points[index % 4]
        path.addQuadCurve(to: point, control: CGPoint(
            x: center.x + (index % 2 == 1 ? inner : -inner) * (index <= 2 ? 1 : -1),
            y: center.y + (index <= 2 ? inner : -inner) * (index % 2 == 1 ? 1 : -1)
        ))
    }
    path.closeSubpath()
    return path
}

func drawIcon(size: Int) -> CGImage? {
    guard let context = CGContext(
        data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
        space: colorSpace, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ) else { return nil }

    let scale = CGFloat(size) / 1024
    context.scaleBy(x: scale, y: scale)
    context.setShouldAntialias(true)
    context.interpolationQuality = .high

    // Kształt ikony wg siatki macOS: 824×824 z marginesem 100 pt.
    let tile = CGRect(x: 100, y: 100, width: 824, height: 824)
    let tilePath = CGPath(roundedRect: tile, cornerWidth: 185, cornerHeight: 185, transform: nil)

    // Cień pod ikoną.
    context.saveGState()
    context.setShadow(offset: CGSize(width: 0, height: -10), blur: 30, color: color(0x000000, 0.5))
    context.addPath(tilePath)
    context.setFillColor(color(0x000000))
    context.fillPath()
    context.restoreGState()

    // Tło: czerń z delikatnym gradientem.
    context.saveGState()
    context.addPath(tilePath)
    context.clip()
    let background = CGGradient(colorsSpace: colorSpace, colors: [color(0x0E0B14), color(0x000000)] as CFArray, locations: [0, 1])!
    context.drawLinearGradient(background, start: CGPoint(x: 512, y: 924), end: CGPoint(x: 512, y: 100), options: [])

    // Poświata akcentu.
    let glow = CGGradient(colorsSpace: colorSpace, colors: [color(0x7C3CFF, 0.5), color(0x4B1FA8, 0.0)] as CFArray, locations: [0, 1])!
    context.drawRadialGradient(glow, startCenter: CGPoint(x: 512, y: 512), startRadius: 0, endCenter: CGPoint(x: 512, y: 512), endRadius: 430, options: [])
    context.restoreGState()

    // Obramowanie 1 px (w skali ikony).
    context.addPath(CGPath(roundedRect: tile.insetBy(dx: 2, dy: 2), cornerWidth: 183, cornerHeight: 183, transform: nil))
    context.setStrokeColor(color(0x2A1F45))
    context.setLineWidth(4)
    context.strokePath()

    // Kryształ: heksagonalny kwarc z ostrymi końcami, fasety w odcieniach fioletu.
    let top = CGPoint(x: 512, y: 850)
    let bottom = CGPoint(x: 512, y: 175)
    let a = CGPoint(x: 330, y: 650), b = CGPoint(x: 445, y: 615), c = CGPoint(x: 579, y: 615), d = CGPoint(x: 694, y: 650)
    let e = CGPoint(x: 330, y: 385), f = CGPoint(x: 445, y: 350), g = CGPoint(x: 579, y: 350), h = CGPoint(x: 694, y: 385)

    func facet(_ points: [CGPoint], _ from: UInt32, _ to: UInt32, start: CGPoint, end: CGPoint) {
        let path = CGMutablePath()
        path.addLines(between: points)
        path.closeSubpath()
        context.saveGState()
        context.addPath(path)
        context.clip()
        let gradient = CGGradient(colorsSpace: colorSpace, colors: [color(from), color(to)] as CFArray, locations: [0, 1])!
        context.drawLinearGradient(gradient, start: start, end: end, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        context.restoreGState()
    }

    // Poświata pod kryształem.
    context.saveGState()
    context.setShadow(offset: .zero, blur: 90, color: color(0x8B5CF6, 0.85))
    let silhouette = CGMutablePath()
    silhouette.addLines(between: [top, d, h, bottom, e, a])
    silhouette.closeSubpath()
    context.addPath(silhouette)
    context.setFillColor(color(0x6A3CF0))
    context.fillPath()
    context.restoreGState()

    // Korona (górne fasety).
    facet([top, a, b], 0xC9B3FF, 0x9B72FF, start: top, end: a)
    facet([top, b, c], 0xF0E8FF, 0xB79CFF, start: top, end: CGPoint(x: 512, y: 615))
    facet([top, c, d], 0xA582FF, 0x7442F0, start: top, end: d)
    // Korpus.
    facet([a, b, f, e], 0x8D5EFA, 0x6230E0, start: a, end: f)
    facet([b, c, g, f], 0xB497FF, 0x7D4DF5, start: CGPoint(x: 512, y: 615), end: CGPoint(x: 512, y: 350))
    facet([c, d, h, g], 0x5A2BD0, 0x3B1896, start: c, end: h)
    // Spód.
    facet([e, f, bottom], 0x5226C2, 0x2E1275, start: e, end: bottom)
    facet([f, g, bottom], 0x7A48F2, 0x3D1A9C, start: CGPoint(x: 512, y: 350), end: bottom)
    facet([g, h, bottom], 0x34148A, 0x1C0A4D, start: h, end: bottom)

    // Krawędzie.
    context.setLineJoin(.round)
    context.setLineCap(.round)
    context.setStrokeColor(color(0xEDE4FF, 0.45))
    context.setLineWidth(4)
    for segment in [[top, b], [top, c], [a, b], [b, c], [c, d], [b, f], [c, g], [e, f], [f, g], [g, h], [f, bottom], [g, bottom]] {
        context.move(to: segment[0])
        context.addLine(to: segment[1])
    }
    context.strokePath()
    context.addPath(silhouette)
    context.setStrokeColor(color(0xD9C8FF, 0.6))
    context.setLineWidth(5)
    context.strokePath()

    // Odblask na środkowej fasecie.
    let shine = CGMutablePath()
    shine.addLines(between: [CGPoint(x: 470, y: 590), CGPoint(x: 500, y: 590), CGPoint(x: 482, y: 380), CGPoint(x: 462, y: 380)])
    shine.closeSubpath()
    context.addPath(shine)
    context.setFillColor(color(0xFFFFFF, 0.28))
    context.fillPath()

    // Iskry.
    func sparkle(_ center: CGPoint, _ radius: CGFloat, _ alpha: CGFloat) {
        context.saveGState()
        context.setShadow(offset: .zero, blur: radius * 0.7, color: color(0xA98BFF, 0.95))
        context.addPath(sparklePath(center: center, radius: radius))
        context.setFillColor(color(0xF6F0FF, alpha))
        context.fillPath()
        context.restoreGState()
    }
    sparkle(CGPoint(x: 735, y: 760), 70, 1)
    sparkle(CGPoint(x: 290, y: 290), 46, 0.9)
    sparkle(CGPoint(x: 790, y: 610), 26, 0.8)

    return context.makeImage()
}

let entries: [(points: Int, scale: Int)] = [(16, 1), (16, 2), (32, 1), (32, 2), (128, 1), (128, 2), (256, 1), (256, 2), (512, 1), (512, 2)]
var images: [[String: String]] = []

for entry in entries {
    let pixels = entry.points * entry.scale
    let name = "icon_\(entry.points)x\(entry.points)\(entry.scale == 2 ? "@2x" : "").png"
    let url = outputDirectory.appending(path: name)
    guard let image = drawIcon(size: pixels),
          let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else {
        fatalError("Nie udało się wygenerować \(name)")
    }
    CGImageDestinationAddImage(destination, image, nil)
    guard CGImageDestinationFinalize(destination) else { fatalError("Zapis \(name) nie powiódł się") }
    images.append(["idiom": "mac", "scale": "\(entry.scale)x", "size": "\(entry.points)x\(entry.points)", "filename": name])
}

let contents: [String: Any] = ["images": images, "info": ["author": "xcode", "version": 1]]
let json = try JSONSerialization.data(withJSONObject: contents, options: [.prettyPrinted, .sortedKeys])
try json.write(to: outputDirectory.appending(path: "Contents.json"))
print("Wygenerowano \(images.count) plików ikony w \(outputDirectory.path)")

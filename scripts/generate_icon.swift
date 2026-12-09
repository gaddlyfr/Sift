#!/usr/bin/env swift
// Generuje ikonę aplikacji MacSweep (czarne tło, fioletowa miotła z iskrami).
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
    context.drawRadialGradient(glow, startCenter: CGPoint(x: 470, y: 430), startRadius: 0, endCenter: CGPoint(x: 470, y: 430), endRadius: 420, options: [])
    context.restoreGState()

    // Obramowanie 1 px (w skali ikony).
    context.addPath(CGPath(roundedRect: tile.insetBy(dx: 2, dy: 2), cornerWidth: 183, cornerHeight: 183, transform: nil))
    context.setStrokeColor(color(0x2A1F45))
    context.setLineWidth(4)
    context.strokePath()

    // Miotła obrócona o 35°.
    context.saveGState()
    context.translateBy(x: 540, y: 470)
    context.rotate(by: .pi * 35 / 180)

    // Trzonek.
    let handle = CGPath(roundedRect: CGRect(x: -22, y: 60, width: 44, height: 360), cornerWidth: 22, cornerHeight: 22, transform: nil)
    context.saveGState()
    context.addPath(handle)
    context.clip()
    context.drawLinearGradient(accent, start: CGPoint(x: 0, y: 420), end: CGPoint(x: 0, y: 60), options: [])
    context.restoreGState()

    // Opaska.
    let band = CGPath(roundedRect: CGRect(x: -70, y: 20, width: 140, height: 56), cornerWidth: 16, cornerHeight: 16, transform: nil)
    context.addPath(band)
    context.setFillColor(color(0xE9E0FF))
    context.fillPath()

    // Włosie: trapez rozszerzający się ku dołowi.
    let bristles = CGMutablePath()
    bristles.move(to: CGPoint(x: -66, y: 24))
    bristles.addLine(to: CGPoint(x: 66, y: 24))
    bristles.addQuadCurve(to: CGPoint(x: 150, y: -250), control: CGPoint(x: 120, y: -100))
    bristles.addQuadCurve(to: CGPoint(x: -150, y: -250), control: CGPoint(x: 0, y: -280))
    bristles.addQuadCurve(to: CGPoint(x: -66, y: 24), control: CGPoint(x: -120, y: -100))
    bristles.closeSubpath()
    context.saveGState()
    context.addPath(bristles)
    context.clip()
    context.drawLinearGradient(accent, start: CGPoint(x: -150, y: 24), end: CGPoint(x: 150, y: -260), options: [])
    // Linie włosia.
    context.setStrokeColor(color(0x000000, 0.28))
    context.setLineWidth(7)
    context.setLineCap(.round)
    for index in -4...4 {
        let x = CGFloat(index) * 28
        context.move(to: CGPoint(x: x * 0.55, y: 0))
        context.addLine(to: CGPoint(x: x * 1.05, y: -270))
    }
    context.strokePath()
    context.restoreGState()
    context.restoreGState()

    // Iskry.
    func sparkle(_ center: CGPoint, _ radius: CGFloat, _ alpha: CGFloat) {
        context.saveGState()
        context.setShadow(offset: .zero, blur: radius * 0.6, color: color(0x9D6BFF, 0.95))
        context.addPath(sparklePath(center: center, radius: radius))
        context.setFillColor(color(0xF1EAFF, alpha))
        context.fillPath()
        context.restoreGState()
    }
    sparkle(CGPoint(x: 300, y: 330), 95, 1)
    sparkle(CGPoint(x: 420, y: 215), 44, 0.9)
    sparkle(CGPoint(x: 225, y: 470), 30, 0.8)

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

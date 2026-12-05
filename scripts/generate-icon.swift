#!/usr/bin/env swift
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

// Generates a crisp macOS squircle AppIcon.iconset (16px..1024px) for MacPet using CoreGraphics.
let args = CommandLine.arguments
guard args.count >= 2 else {
    fputs("Usage: generate-icon.swift <output-AppIcon.icns>\n", stderr)
    exit(1)
}

let outURL = URL(fileURLWithPath: args[1])
try FileManager.default.createDirectory(at: outURL.deletingLastPathComponent(), withIntermediateDirectories: true)

func renderIcon(pixelSize: Int) -> Data? {
    let s = CGFloat(pixelSize)
    guard let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
          let ctx = CGContext(
              data: nil,
              width: pixelSize,
              height: pixelSize,
              bitsPerComponent: 8,
              bytesPerRow: pixelSize * 4,
              space: colorSpace,
              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
          )
    else { return nil }

    let inset = s * 0.08
    let cardRect = CGRect(x: inset, y: inset, width: s - inset * 2, height: s - inset * 2)
    let cornerRadius = cardRect.width * 0.225
    let cardPath = CGPath(roundedRect: cardRect, cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil)

    // Warm sunset-amber macOS icon gradient
    ctx.saveGState()
    ctx.addPath(cardPath)
    ctx.clip()

    let colors = [
        CGColor(srgbRed: 1.0, green: 0.62, blue: 0.28, alpha: 1.0),
        CGColor(srgbRed: 0.92, green: 0.36, blue: 0.42, alpha: 1.0)
    ] as CFArray
    if let gradient = CGGradient(colorsSpace: colorSpace, colors: colors, locations: [0.0, 1.0]) {
        ctx.drawLinearGradient(
            gradient,
            start: CGPoint(x: s * 0.2, y: s * 0.92),
            end: CGPoint(x: s * 0.8, y: s * 0.08),
            options: []
        )
    }

    // Soft top gloss highlight
    let glossColors = [
        CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.28),
        CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.0)
    ] as CFArray
    if let gloss = CGGradient(colorsSpace: colorSpace, colors: glossColors, locations: [0.0, 1.0]) {
        ctx.drawRadialGradient(
            gloss,
            startCenter: CGPoint(x: s * 0.5, y: s * 0.88),
            startRadius: 0,
            endCenter: CGPoint(x: s * 0.5, y: s * 0.88),
            endRadius: s * 0.55,
            options: []
        )
    }

    // Crisp white paw print emblem in center
    ctx.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.96))

    // Main paw pad
    let padRect = CGRect(x: s * 0.31, y: s * 0.24, width: s * 0.38, height: s * 0.30)
    ctx.fillEllipse(in: padRect)

    // Four toe beans
    let toes: [(CGFloat, CGFloat, CGFloat, CGFloat, CGFloat)] = [
        (0.28, 0.58, 0.13, 0.17, 0.24),
        (0.42, 0.68, 0.13, 0.18, 0.08),
        (0.58, 0.68, 0.13, 0.18, -0.08),
        (0.72, 0.58, 0.13, 0.17, -0.24)
    ]
    for (cx, cy, w, h, angle) in toes {
        ctx.saveGState()
        ctx.translateBy(x: s * cx, y: s * cy)
        ctx.rotate(by: angle)
        ctx.fillEllipse(in: CGRect(x: -s * w / 2, y: -s * h / 2, width: s * w, height: s * h))
        ctx.restoreGState()
    }
    ctx.restoreGState()

    // Subtle border stroke
    ctx.addPath(cardPath)
    ctx.setStrokeColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.25))
    ctx.setLineWidth(max(1, s * 0.012))
    ctx.strokePath()

    guard let cgImage = ctx.makeImage() else { return nil }
    let mutableData = NSMutableData()
    guard let dest = CGImageDestinationCreateWithData(
        mutableData,
        UTType.png.identifier as CFString,
        1,
        nil
    ) else { return nil }
    CGImageDestinationAddImage(dest, cgImage, nil)
    guard CGImageDestinationFinalize(dest) else { return nil }
    return mutableData as Data
}

let chunks: [(String, Int)] = [
    ("icp4", 16),
    ("icp5", 32),
    ("icp6", 64),
    ("ic07", 128),
    ("ic08", 256),
    ("ic09", 512),
    ("ic10", 1024)
]

var body = Data()
for (ostype, px) in chunks {
    guard let png = renderIcon(pixelSize: px) else {
        fputs("Failed to render \(px)x\(px)\n", stderr)
        exit(1)
    }
    body.append(contentsOf: ostype.utf8)
    var chunkLen = UInt32(8 + png.count).bigEndian
    withUnsafeBytes(of: &chunkLen) { body.append(contentsOf: $0) }
    body.append(png)
}

var icns = Data()
icns.append(contentsOf: "icns".utf8)
var totalLen = UInt32(8 + body.count).bigEndian
withUnsafeBytes(of: &totalLen) { icns.append(contentsOf: $0) }
icns.append(body)

try icns.write(to: outURL, options: .atomic)

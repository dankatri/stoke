#!/usr/bin/env swift
import AppKit
import CoreGraphics
import Foundation

// Generates a crisp 1024x1024 macOS app icon for Stoke USB and converts it to AppIcon.icns.
// Usage: swift scripts/generate-icon.swift <output-dir>

let args = CommandLine.arguments
let outputDir = args.count > 1 ? URL(fileURLWithPath: args[1]) : URL(fileURLWithPath: "Resources")
try FileManager.default.createDirectory(at: outputDir, withIntermediateDirectories: true)

func renderIcon(size: CGFloat) -> NSImage {
    let image = NSImage(size: NSSize(width: size, height: size))
    image.lockFocus()

    guard let ctx = NSGraphicsContext.current?.cgContext else {
        image.unlockFocus()
        return image
    }

    ctx.setAllowsAntialiasing(true)
    ctx.setShouldAntialias(true)

    // macOS Big Sur+ icon inset (~824/1024 canvas inside 1024x1024)
    let inset = size * 0.098
    let iconRect = CGRect(x: inset, y: inset, width: size - inset * 2, height: size - inset * 2)
    let cornerRadius = iconRect.width * 0.225
    let squircle = CGPath(roundedRect: iconRect, cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil)

    // Subtle outer drop shadow
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -size * 0.018), blur: size * 0.032, color: NSColor.black.withAlphaComponent(0.32).cgColor)
    ctx.addPath(squircle)
    ctx.setFillColor(NSColor(calibratedRed: 0.12, green: 0.11, blue: 0.14, alpha: 1).cgColor)
    ctx.fillPath()
    ctx.restoreGState()

    // Clip to squircle for background gradient
    ctx.saveGState()
    ctx.addPath(squircle)
    ctx.clip()

    let colorSpace = CGColorSpaceCreateDeviceRGB()
    // Deep warm slate-to-ember background gradient
    let bgColors = [
        NSColor(calibratedRed: 0.17, green: 0.13, blue: 0.16, alpha: 1).cgColor,
        NSColor(calibratedRed: 0.10, green: 0.09, blue: 0.13, alpha: 1).cgColor
    ] as CFArray
    if let bgGradient = CGGradient(colorsSpace: colorSpace, colors: bgColors, locations: [0.0, 1.0]) {
        ctx.drawLinearGradient(
            bgGradient,
            start: CGPoint(x: iconRect.midX, y: iconRect.maxY),
            end: CGPoint(x: iconRect.midX, y: iconRect.minY),
            options: []
        )
    }

    // Warm ember glow behind the e-reader
    let glowColors = [
        NSColor(calibratedRed: 1.0, green: 0.45, blue: 0.14, alpha: 0.42).cgColor,
        NSColor(calibratedRed: 0.95, green: 0.28, blue: 0.10, alpha: 0.12).cgColor,
        NSColor(calibratedRed: 0.95, green: 0.28, blue: 0.10, alpha: 0.0).cgColor
    ] as CFArray
    if let glowGradient = CGGradient(colorsSpace: colorSpace, colors: glowColors, locations: [0.0, 0.55, 1.0]) {
        let glowCenter = CGPoint(x: iconRect.midX, y: iconRect.midY + iconRect.height * 0.04)
        ctx.drawRadialGradient(
            glowGradient,
            startCenter: glowCenter,
            startRadius: 0,
            endCenter: glowCenter,
            endRadius: iconRect.width * 0.58,
            options: []
        )
    }

    // Subtle top rim highlight
    ctx.addPath(squircle)
    ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.14).cgColor)
    ctx.setLineWidth(size * 0.004)
    ctx.strokePath()

    // USB-C cable stem entering bottom of the e-reader
    let cableWidth = iconRect.width * 0.068
    let cableX = iconRect.midX - cableWidth / 2
    let cableRect = CGRect(x: cableX, y: iconRect.minY - size * 0.02, width: cableWidth, height: iconRect.height * 0.17)
    let plugWidth = iconRect.width * 0.135
    let plugHeight = iconRect.height * 0.085
    let plugRect = CGRect(x: iconRect.midX - plugWidth / 2, y: iconRect.minY + iconRect.height * 0.10, width: plugWidth, height: plugHeight)

    let cablePath = CGPath(roundedRect: cableRect, cornerWidth: cableWidth * 0.3, cornerHeight: cableWidth * 0.3, transform: nil)
    ctx.addPath(cablePath)
    ctx.setFillColor(NSColor(calibratedRed: 0.52, green: 0.54, blue: 0.60, alpha: 1).cgColor)
    ctx.fillPath()

    let plugPath = CGPath(roundedRect: plugRect, cornerWidth: plugWidth * 0.22, cornerHeight: plugWidth * 0.22, transform: nil)
    ctx.addPath(plugPath)
    ctx.setFillColor(NSColor(calibratedRed: 0.78, green: 0.80, blue: 0.85, alpha: 1).cgColor)
    ctx.fillPath()

    // E-reader body (sleek matte charcoal tablet)
    let readerW = iconRect.width * 0.54
    let readerH = iconRect.height * 0.69
    let readerRect = CGRect(
        x: iconRect.midX - readerW / 2,
        y: iconRect.minY + iconRect.height * 0.17,
        width: readerW,
        height: readerH
    )
    let readerRadius = readerW * 0.115
    let readerPath = CGPath(roundedRect: readerRect, cornerWidth: readerRadius, cornerHeight: readerRadius, transform: nil)

    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -size * 0.015), blur: size * 0.03, color: NSColor.black.withAlphaComponent(0.45).cgColor)
    ctx.addPath(readerPath)
    ctx.setFillColor(NSColor(calibratedRed: 0.15, green: 0.16, blue: 0.19, alpha: 1).cgColor)
    ctx.fillPath()
    ctx.restoreGState()

    // Subtle bezel border
    ctx.addPath(readerPath)
    ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.18).cgColor)
    ctx.setLineWidth(size * 0.0045)
    ctx.strokePath()

    // Warm e-ink screen
    let bezelSide = readerW * 0.09
    let bezelTop = readerH * 0.075
    let bezelBottom = readerH * 0.145
    let screenRect = CGRect(
        x: readerRect.minX + bezelSide,
        y: readerRect.minY + bezelBottom,
        width: readerRect.width - bezelSide * 2,
        height: readerRect.height - bezelTop - bezelBottom
    )
    let screenPath = CGPath(roundedRect: screenRect, cornerWidth: readerRadius * 0.42, cornerHeight: readerRadius * 0.42, transform: nil)

    ctx.saveGState()
    ctx.addPath(screenPath)
    ctx.clip()
    let screenColors = [
        NSColor(calibratedRed: 0.99, green: 0.97, blue: 0.93, alpha: 1).cgColor,
        NSColor(calibratedRed: 0.94, green: 0.90, blue: 0.83, alpha: 1).cgColor
    ] as CFArray
    if let screenGrad = CGGradient(colorsSpace: colorSpace, colors: screenColors, locations: [0.0, 1.0]) {
        ctx.drawLinearGradient(
            screenGrad,
            start: CGPoint(x: screenRect.midX, y: screenRect.maxY),
            end: CGPoint(x: screenRect.midX, y: screenRect.minY),
            options: []
        )
    }

    // Subtle book text lines at the bottom of the e-ink screen
    let lineColor = NSColor(calibratedRed: 0.45, green: 0.40, blue: 0.36, alpha: 0.28).cgColor
    ctx.setFillColor(lineColor)
    let lineH = screenRect.height * 0.024
    let lineWidths: [CGFloat] = [0.68, 0.78, 0.52]
    for (idx, frac) in lineWidths.enumerated() {
        let lw = screenRect.width * frac
        let lx = screenRect.midX - lw / 2
        let ly = screenRect.minY + screenRect.height * (0.20 - CGFloat(idx) * 0.055)
        let lr = CGRect(x: lx, y: ly, width: lw, height: lineH)
        ctx.addPath(CGPath(roundedRect: lr, cornerWidth: lineH / 2, cornerHeight: lineH / 2, transform: nil))
        ctx.fillPath()
    }

    // Stylized Stoke flame emblem centered on the screen
    let flameW = screenRect.width * 0.46
    let flameH = screenRect.height * 0.46
    let fx = screenRect.midX
    let fy = screenRect.minY + screenRect.height * 0.34

    let outerFlame = CGMutablePath()
    outerFlame.move(to: CGPoint(x: fx, y: fy))
    outerFlame.addCurve(
        to: CGPoint(x: fx + flameW * 0.50, y: fy + flameH * 0.38),
        control1: CGPoint(x: fx + flameW * 0.36, y: fy + flameH * 0.02),
        control2: CGPoint(x: fx + flameW * 0.52, y: fy + flameH * 0.18)
    )
    outerFlame.addCurve(
        to: CGPoint(x: fx + flameW * 0.04, y: fy + flameH),
        control1: CGPoint(x: fx + flameW * 0.48, y: fy + flameH * 0.66),
        control2: CGPoint(x: fx + flameW * 0.18, y: fy + flameH * 0.80)
    )
    outerFlame.addCurve(
        to: CGPoint(x: fx - flameW * 0.16, y: fy + flameH * 0.62),
        control1: CGPoint(x: fx - flameW * 0.02, y: fy + flameH * 0.84),
        control2: CGPoint(x: fx - flameW * 0.12, y: fy + flameH * 0.74)
    )
    outerFlame.addCurve(
        to: CGPoint(x: fx - flameW * 0.28, y: fy + flameH * 0.76),
        control1: CGPoint(x: fx - flameW * 0.22, y: fy + flameH * 0.68),
        control2: CGPoint(x: fx - flameW * 0.26, y: fy + flameH * 0.72)
    )
    outerFlame.addCurve(
        to: CGPoint(x: fx - flameW * 0.48, y: fy + flameH * 0.36),
        control1: CGPoint(x: fx - flameW * 0.44, y: fy + flameH * 0.64),
        control2: CGPoint(x: fx - flameW * 0.50, y: fy + flameH * 0.50)
    )
    outerFlame.addCurve(
        to: CGPoint(x: fx, y: fy),
        control1: CGPoint(x: fx - flameW * 0.46, y: fy + flameH * 0.14),
        control2: CGPoint(x: fx - flameW * 0.28, y: fy + flameH * 0.0)
    )
    outerFlame.closeSubpath()

    ctx.saveGState()
    ctx.addPath(outerFlame)
    ctx.clip()
    let flameColors = [
        NSColor(calibratedRed: 1.0, green: 0.68, blue: 0.18, alpha: 1).cgColor,
        NSColor(calibratedRed: 0.96, green: 0.36, blue: 0.12, alpha: 1).cgColor,
        NSColor(calibratedRed: 0.82, green: 0.18, blue: 0.10, alpha: 1).cgColor
    ] as CFArray
    if let flameGrad = CGGradient(colorsSpace: colorSpace, colors: flameColors, locations: [0.0, 0.52, 1.0]) {
        ctx.drawLinearGradient(
            flameGrad,
            start: CGPoint(x: fx, y: fy + flameH),
            end: CGPoint(x: fx, y: fy),
            options: []
        )
    }
    ctx.restoreGState()

    // Inner golden core of the flame
    let innerW = flameW * 0.46
    let innerH = flameH * 0.48
    let innerFlame = CGMutablePath()
    innerFlame.move(to: CGPoint(x: fx, y: fy + flameH * 0.05))
    innerFlame.addCurve(
        to: CGPoint(x: fx + innerW * 0.5, y: fy + innerH * 0.45),
        control1: CGPoint(x: fx + innerW * 0.35, y: fy + flameH * 0.07),
        control2: CGPoint(x: fx + innerW * 0.52, y: fy + innerH * 0.24)
    )
    innerFlame.addCurve(
        to: CGPoint(x: fx, y: fy + innerH + flameH * 0.06),
        control1: CGPoint(x: fx + innerW * 0.45, y: fy + innerH * 0.72),
        control2: CGPoint(x: fx + innerW * 0.15, y: fy + innerH * 0.92)
    )
    innerFlame.addCurve(
        to: CGPoint(x: fx - innerW * 0.48, y: fy + innerH * 0.45),
        control1: CGPoint(x: fx - innerW * 0.18, y: fy + innerH * 0.88),
        control2: CGPoint(x: fx - innerW * 0.46, y: fy + innerH * 0.68)
    )
    innerFlame.addCurve(
        to: CGPoint(x: fx, y: fy + flameH * 0.05),
        control1: CGPoint(x: fx - innerW * 0.48, y: fy + innerH * 0.22),
        control2: CGPoint(x: fx - innerW * 0.30, y: fy + flameH * 0.06)
    )
    innerFlame.closeSubpath()

    ctx.addPath(innerFlame)
    ctx.setFillColor(NSColor(calibratedRed: 1.0, green: 0.91, blue: 0.58, alpha: 0.92).cgColor)
    ctx.fillPath()

    ctx.restoreGState() // end screen clip

    // Subtle home/USB indicator pill on bottom chin of e-reader
    let chinW = readerW * 0.18
    let chinH = readerH * 0.018
    let chinRect = CGRect(
        x: readerRect.midX - chinW / 2,
        y: readerRect.minY + bezelBottom * 0.44,
        width: chinW,
        height: chinH
    )
    ctx.addPath(CGPath(roundedRect: chinRect, cornerWidth: chinH / 2, cornerHeight: chinH / 2, transform: nil))
    ctx.setFillColor(NSColor.white.withAlphaComponent(0.28).cgColor)
    ctx.fillPath()

    ctx.restoreGState() // end squircle clip

    image.unlockFocus()
    return image
}

func savePNG(_ image: NSImage, to url: URL, pixelSize: Int) throws {
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: pixelSize,
        pixelsHigh: pixelSize,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    )!
    rep.size = NSSize(width: pixelSize, height: pixelSize)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    image.draw(in: NSRect(x: 0, y: 0, width: pixelSize, height: pixelSize))
    NSGraphicsContext.restoreGraphicsState()

    guard let data = rep.representation(using: .png, properties: [:]) else {
        throw NSError(domain: "IconGen", code: 1, userInfo: [NSLocalizedDescriptionKey: "Failed to encode PNG"])
    }
    try data.write(to: url)
}

let master = renderIcon(size: 1024)
let previewURL = outputDir.appendingPathComponent("AppIcon-1024.png")
try savePNG(master, to: previewURL, pixelSize: 1024)

let iconsetDir = outputDir.appendingPathComponent("AppIcon.iconset")
try? FileManager.default.removeItem(at: iconsetDir)
try FileManager.default.createDirectory(at: iconsetDir, withIntermediateDirectories: true)

let sizes: [(String, Int)] = [
    ("icon_16x16.png", 16),
    ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32),
    ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128),
    ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256),
    ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512),
    ("icon_512x512@2x.png", 1024)
]

for (filename, px) in sizes {
    try savePNG(master, to: iconsetDir.appendingPathComponent(filename), pixelSize: px)
}

let icnsURL = outputDir.appendingPathComponent("AppIcon.icns")
let proc = Process()
proc.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
proc.arguments = ["-c", "icns", iconsetDir.path, "-o", icnsURL.path]
try proc.run()
proc.waitUntilExit()
guard proc.terminationStatus == 0 else {
    throw NSError(domain: "IconGen", code: 2, userInfo: [NSLocalizedDescriptionKey: "iconutil failed"])
}
try? FileManager.default.removeItem(at: iconsetDir)
print("Generated \(icnsURL.path) and \(previewURL.path)")

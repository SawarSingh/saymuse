// Renders Saymuse's app icon (Resources/AppIcon.icns). Run: swift scripts/make-icon.swift
import AppKit

let bars: [CGFloat] = [0.42, 0.78, 1.0, 0.55, 0.92, 0.7, 0.36]   // keep in sync with Brand.markBars
let ink = NSColor(srgbRed: 0.086, green: 0.078, blue: 0.122, alpha: 1)
let inkTop = NSColor(srgbRed: 0.16, green: 0.14, blue: 0.23, alpha: 1)
let lilac = NSColor(srgbRed: 0.545, green: 0.486, blue: 0.965, alpha: 1)
let coral = NSColor(srgbRed: 0.961, green: 0.62, blue: 0.545, alpha: 1)

func render(_ px: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let s = CGFloat(px)
    // macOS icon grid: ~10% margin, continuous-corner square.
    let inset = s * 0.1
    let tile = NSRect(x: inset, y: inset, width: s - inset * 2, height: s - inset * 2)
    let radius = tile.width * 0.225

    let shadow = NSShadow()
    shadow.shadowColor = NSColor.black.withAlphaComponent(0.35)
    shadow.shadowBlurRadius = s * 0.025
    shadow.shadowOffset = NSSize(width: 0, height: -s * 0.01)
    NSGraphicsContext.saveGraphicsState()
    shadow.set()
    let path = NSBezierPath(roundedRect: tile, xRadius: radius, yRadius: radius)
    NSGradient(starting: inkTop, ending: ink)!.draw(in: path, angle: -90)
    NSGraphicsContext.restoreGraphicsState()

    // Soft glow behind the waveform.
    let glow = NSGradient(colors: [lilac.withAlphaComponent(0.28), lilac.withAlphaComponent(0)])!
    NSGraphicsContext.saveGraphicsState()
    path.addClip()
    glow.draw(fromCenter: NSPoint(x: tile.midX, y: tile.midY), radius: 0,
              toCenter: NSPoint(x: tile.midX, y: tile.midY), radius: tile.width * 0.55, options: [])
    NSGraphicsContext.restoreGraphicsState()

    // Waveform "m".
    let barW = tile.width * 0.072
    let gap = tile.width * 0.05
    let total = CGFloat(bars.count) * barW + CGFloat(bars.count - 1) * gap
    let maxH = tile.height * 0.56
    let gradient = NSGradient(starting: lilac, ending: coral)!
    for (i, h) in bars.enumerated() {
        let height = maxH * h
        let x = tile.midX - total / 2 + CGFloat(i) * (barW + gap)
        let rect = NSRect(x: x, y: tile.midY - height / 2, width: barW, height: height)
        let bar = NSBezierPath(roundedRect: rect, xRadius: barW / 2, yRadius: barW / 2)
        NSGraphicsContext.saveGraphicsState()
        bar.addClip()
        // Horizontal gradient across the whole mark so the bars share one sweep of colour.
        gradient.draw(in: NSRect(x: tile.midX - total / 2, y: rect.minY, width: total, height: height), angle: 0)
        NSGraphicsContext.restoreGraphicsState()
    }
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

let fm = FileManager.default
let root = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : ".")
let iconset = fm.temporaryDirectory.appendingPathComponent("Saymuse.iconset")
try? fm.removeItem(at: iconset)
try! fm.createDirectory(at: iconset, withIntermediateDirectories: true)
for base in [16, 32, 128, 256, 512] {
    try! render(base).write(to: iconset.appendingPathComponent("icon_\(base)x\(base).png"))
    try! render(base * 2).write(to: iconset.appendingPathComponent("icon_\(base)x\(base)@2x.png"))
}
try! render(1024).write(to: root.appendingPathComponent("Resources/AppIcon.png"))
let task = Process()
task.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
task.arguments = ["-c", "icns", iconset.path, "-o", root.appendingPathComponent("Resources/AppIcon.icns").path]
try! task.run()
task.waitUntilExit()
print(task.terminationStatus == 0 ? "Wrote Resources/AppIcon.icns" : "iconutil failed")

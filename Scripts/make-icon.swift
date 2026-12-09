// Macht aus Design/Logo.jpg (quadratisch, randlos) ein macOS-Icon:
// abgerundetes Quadrat mit Rand, wie bei Apple-Apps.
//   swift Scripts/make-icon.swift   → Design/AppIcon-1024.png und Resources/AppIcon.icns
import AppKit

let root = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : ".")
guard let logo = NSImage(contentsOf: root.appendingPathComponent("Design/Logo.jpg")) else {
    fatalError("Design/Logo.jpg fehlt")
}

let px = 1024
let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8,
                           samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                           colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
rep.size = NSSize(width: px, height: px)
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
NSGraphicsContext.current?.imageInterpolation = .high

// Apple-Raster: 824 × 824 im 1024er Bild, Eckradius ca. 185
let rect = NSRect(x: 100, y: 100, width: 824, height: 824)
let shape = NSBezierPath(roundedRect: rect, xRadius: 185, yRadius: 185)

// leichter Schatten wie bei Systemsymbolen
let shadow = NSShadow()
shadow.shadowColor = NSColor.black.withAlphaComponent(0.25)
shadow.shadowOffset = NSSize(width: 0, height: -10)
shadow.shadowBlurRadius = 20
NSGraphicsContext.saveGraphicsState()
shadow.set()
NSColor.white.setFill()
shape.fill()
NSGraphicsContext.restoreGraphicsState()

shape.addClip()
logo.draw(in: rect, from: .zero, operation: .copy, fraction: 1)
NSGraphicsContext.restoreGraphicsState()

let png = rep.representation(using: .png, properties: [:])!
try png.write(to: root.appendingPathComponent("Design/AppIcon-1024.png"))

// .icns erzeugen
let iconset = FileManager.default.temporaryDirectory.appendingPathComponent("AppIcon.iconset")
try? FileManager.default.removeItem(at: iconset)
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)
func run(_ args: [String]) {
    let p = Process()
    p.executableURL = URL(fileURLWithPath: "/usr/bin/env")
    p.arguments = args
    p.standardOutput = FileHandle.nullDevice
    try! p.run(); p.waitUntilExit()
}
let src = root.appendingPathComponent("Design/AppIcon-1024.png").path
for s in [16, 32, 128, 256, 512] {
    run(["sips", "-z", "\(s)", "\(s)", src, "--out", iconset.appendingPathComponent("icon_\(s)x\(s).png").path])
    run(["sips", "-z", "\(s * 2)", "\(s * 2)", src, "--out", iconset.appendingPathComponent("icon_\(s)x\(s)@2x.png").path])
}
run(["iconutil", "-c", "icns", iconset.path, "-o", root.appendingPathComponent("Resources/AppIcon.icns").path])
print("Icon erzeugt: Design/AppIcon-1024.png, Resources/AppIcon.icns")

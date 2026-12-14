import AppKit
// Disegna l'icona di DockPlus: griglia 2x2 con un "+" in basso a destra
let cartella = "dist/AppIcon.iconset"
try FileManager.default.createDirectory(atPath: cartella, withIntermediateDirectories: true)
for base in [16, 32, 128, 256, 512] {
    for scala in [1, 2] {
        let lato = base * scala
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: lato, pixelsHigh: lato,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        let u = CGFloat(lato) / 1024
        func rett(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat) -> NSBezierPath {
            NSBezierPath(roundedRect: NSRect(x: x * u, y: y * u, width: w * u, height: h * u), xRadius: r * u, yRadius: r * u)
        }
        NSGradient(starting: NSColor(red: 0.12, green: 0.35, blue: 0.85, alpha: 1),
                   ending: NSColor(red: 0.35, green: 0.7, blue: 1, alpha: 1))!
            .draw(in: rett(100, 100, 824, 824, 185), angle: 90)
        NSColor.white.setFill()
        for (x, y) in [(232.0, 532.0), (532.0, 532.0), (232.0, 232.0)] { rett(x, y, 260, 260, 60).fill() }
        rett(632, 242, 60, 240, 30).fill()
        rett(542, 332, 240, 60, 30).fill()
        NSGraphicsContext.restoreGraphicsState()
        let nome = "icon_\(base)x\(base)" + (scala == 2 ? "@2x" : "") + ".png"
        try rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: cartella + "/" + nome))
    }
}

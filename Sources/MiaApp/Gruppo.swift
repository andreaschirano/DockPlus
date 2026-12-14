import AppKit

struct Gruppo: Codable, Identifiable, Hashable {
    var id = UUID()
    var nome: String
    var app: [String]
}

func icona(_ path: String) -> NSImage { NSWorkspace.shared.icon(forFile: path) }
func nomeApp(_ path: String) -> String {
    FileManager.default.displayName(atPath: path).replacingOccurrences(of: ".app", with: "")
}

enum Archivio {
    static let cartella = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Applications/Gruppi Dock")

    static func url(_ nome: String) -> URL { cartella.appendingPathComponent(nome + ".app") }

    static func carica() -> [Gruppo] {
        let trovati = (try? FileManager.default.contentsOfDirectory(at: cartella, includingPropertiesForKeys: nil)) ?? []
        return trovati.compactMap { bundle in
            guard let data = try? Data(contentsOf: bundle.appendingPathComponent("Contents/Resources/group.json")) else { return nil }
            return try? JSONDecoder().decode(Gruppo.self, from: data)
        }.sorted { $0.nome < $1.nome }
    }

    static func salva(_ g: Gruppo, vecchioNome: String?) throws {
        let fm = FileManager.default
        let dest = url(g.nome)
        if vecchioNome?.lowercased() != g.nome.lowercased(), fm.fileExists(atPath: dest.path) {
            throw errore("Esiste già un gruppo con questo nome.")
        }
        if let v = vecchioNome { chiudiAttivo(v); try? fm.removeItem(at: url(v)) }

        let contents = dest.appendingPathComponent("Contents")
        let macos = contents.appendingPathComponent("MacOS")
        let risorse = contents.appendingPathComponent("Resources")
        try fm.createDirectory(at: macos, withIntermediateDirectories: true)
        try fm.createDirectory(at: risorse, withIntermediateDirectories: true)
        try fm.copyItem(at: Bundle.main.executableURL!, to: macos.appendingPathComponent("MiaApp"))
        try JSONEncoder().encode(g).write(to: risorse.appendingPathComponent("group.json"))

        let info: [String: Any] = [
            "CFBundleExecutable": "MiaApp",
            "CFBundleIdentifier": "com.andrea.gruppo.\(g.id.uuidString)",
            "CFBundleName": g.nome,
            "CFBundlePackageType": "APPL",
            "CFBundleIconFile": "icona",
            "NSHighResolutionCapable": true,
            "CFBundleDocumentTypes": [[
                "CFBundleTypeRole": "Viewer",
                "LSHandlerRank": "Alternate",
                "LSItemContentTypes": ["com.apple.application-bundle"]
            ]]
        ]
        try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
            .write(to: contents.appendingPathComponent("Info.plist"))

        try creaIcona(g, in: risorse)
        try esegui("/usr/bin/codesign", ["--force", "--sign", "-", dest.path])
        fissaIcona(g, in: dest)
    }

    // Salva le app aggiunte trascinando, senza ricreare il gruppo
    static func aggiorna(_ g: Gruppo) throws {
        let bundle = url(g.nome)
        let risorse = bundle.appendingPathComponent("Contents/Resources")
        try JSONEncoder().encode(g).write(to: risorse.appendingPathComponent("group.json"))
        try creaIcona(g, in: risorse)
        NSWorkspace.shared.setIcon(nil, forFile: bundle.path, options: [])
        try esegui("/usr/bin/codesign", ["--force", "--sign", "-", bundle.path])
        fissaIcona(g, in: bundle)
    }

    static func elimina(_ nome: String) { chiudiAttivo(nome); try? FileManager.default.removeItem(at: url(nome)) }

    // Riquadro arrotondato con le prime 4 icone, come su iPhone
    static func creaIcona(_ g: Gruppo, in risorse: URL) throws {
        let set = risorse.appendingPathComponent("icona.iconset")
        try FileManager.default.createDirectory(at: set, withIntermediateDirectories: true)
        for (lato, file) in [(128, "icon_128x128"), (256, "icon_256x256"), (512, "icon_512x512"), (1024, "icon_512x512@2x")] {
            let rep = disegnaIcona(g, lato: lato)
            try rep.representation(using: .png, properties: [:])!.write(to: set.appendingPathComponent(file + ".png"))
        }
        try esegui("/usr/bin/iconutil", ["-c", "icns", set.path, "-o", risorse.appendingPathComponent("icona.icns").path])
        try FileManager.default.removeItem(at: set)
    }

    static func immagine(_ g: Gruppo) -> NSImage {
        let img = NSImage(size: NSSize(width: 512, height: 512))
        img.addRepresentation(disegnaIcona(g, lato: 512))
        return img
    }

    // Icona che resta nel Dock anche a gruppo chiuso
    static func fissaIcona(_ g: Gruppo, in bundle: URL) {
        NSWorkspace.shared.setIcon(immagine(g), forFile: bundle.path, options: [])
    }

    static func disegnaIcona(_ g: Gruppo, lato: Int) -> NSBitmapImageRep {
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: lato, pixelsHigh: lato,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        let s = CGFloat(lato)
        let scuro = UserDefaults.standard.string(forKey: "AppleInterfaceStyle") == "Dark"
        NSColor(white: scuro ? 0.2 : 0.8, alpha: 0.7).setFill()
        NSBezierPath(roundedRect: NSRect(x: s * 0.1, y: s * 0.1, width: s * 0.8, height: s * 0.8),
                     xRadius: s * 0.18, yRadius: s * 0.18).fill()
        for (i, path) in g.app.prefix(4).enumerated() {
            let x = s * (0.16 + 0.35 * CGFloat(i % 2))
            let y = s * (0.51 - 0.35 * CGFloat(i / 2))
            icona(path).draw(in: NSRect(x: x, y: y, width: s * 0.33, height: s * 0.33))
        }
        NSGraphicsContext.restoreGraphicsState()
        return rep
    }

    // Chiude il gruppo se è attivo, così al prossimo clic usa la versione nuova
    static func chiudiAttivo(_ nome: String) {
        for app in NSWorkspace.shared.runningApplications where app.bundleURL?.lastPathComponent == nome + ".app" {
            app.forceTerminate()
        }
    }

    static func errore(_ testo: String) -> NSError {
        NSError(domain: "Gruppi", code: 1, userInfo: [NSLocalizedDescriptionKey: testo])
    }

    static func esegui(_ tool: String, _ argomenti: [String]) throws {
        let p = try Process.run(URL(fileURLWithPath: tool), arguments: argomenti)
        p.waitUntilExit()
        if p.terminationStatus != 0 { throw errore("Errore di \(tool)") }
    }
}

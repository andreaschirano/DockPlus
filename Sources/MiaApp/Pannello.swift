import SwiftUI

final class Pannello: NSPanel {
    var suAnnulla: () -> Void = {}
    override var canBecomeKey: Bool { true }
    override func cancelOperation(_ sender: Any?) { suAnnulla() }
}

// Accetta il primo clic anche se la finestra non è ancora attiva
final class VistaPrimoClic<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

@MainActor
final class Stato: ObservableObject {
    @Published var aperto = false
    @Published var gruppo: Gruppo
    init(_ gruppo: Gruppo) { self.gruppo = gruppo }
    private var inChiusura = false
    var allaFine: () -> Void = {}

    func apri() {
        withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) { aperto = true }
    }

    // Il riquadro rientra nell'icona, poi il gruppo si chiude
    func chiudi() {
        guard !inChiusura else { return }
        inChiusura = true
        withAnimation(.easeIn(duration: 0.22)) { aperto = false }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in self?.allaFine() }
    }
}

struct SchedaView: View {
    let gruppo: Gruppo
    var mostraNomi = true
    var apriApp: (String) -> Void = { _ in }
    var sposta: (String, Int) -> Void = { _, _ in }
    @State private var trascinata: String?
    @State private var spostamento = CGSize.zero

    private func riordina(_ path: String, _ t: CGSize, _ colonne: Int) {
        guard let i = gruppo.app.firstIndex(of: path) else { return }
        let colonna = min(max(i % colonne + Int((t.width / 92).rounded()), 0), colonne - 1)
        let riga = max(i / colonne + Int((t.height / 88).rounded()), 0)
        sposta(path, min(riga * colonne + colonna, gruppo.app.count - 1))
    }

    var body: some View {
        let colonne = min(4, max(2, gruppo.app.count))
        VStack(spacing: 12) {
            Text(gruppo.nome).font(.headline).opacity(mostraNomi ? 1 : 0)
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(84)), count: colonne), spacing: 12) {
                ForEach(gruppo.app, id: \.self) { path in
                    VStack(spacing: 4) {
                        Image(nsImage: icona(path)).resizable().frame(width: 56, height: 56)
                        Text(nomeApp(path)).font(.caption).lineLimit(1).opacity(mostraNomi ? 1 : 0)
                    }
                    .frame(width: 84, height: 76)
                    .contentShape(Rectangle())
                    .scaleEffect(trascinata == path ? 1.15 : 1)
                    .offset(trascinata == path ? spostamento : .zero)
                    .zIndex(trascinata == path ? 1 : 0)
                    .onTapGesture { apriApp(path) }
                    // Trascinamento interno: non passa dagli appunti, quindi non tocca i file
                    .gesture(DragGesture(minimumDistance: 6, coordinateSpace: .global)
                        .onChanged { v in trascinata = path; spostamento = v.translation }
                        .onEnded { v in
                            withAnimation(.spring(response: 0.3, dampingFraction: 0.82)) {
                                riordina(path, v.translation, colonne)
                                trascinata = nil
                                spostamento = .zero
                            }
                        })
                }
            }
        }
        .padding(18)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 28))
        .fixedSize()
    }
}

// Copre tutto lo schermo (trasparente) così il riquadro può partire dall'icona nel Dock
struct EspansioneView: View {
    @ObservedObject var stato: Stato
    let origine: CGPoint
    let destinazione: CGPoint
    let larghezza: CGFloat
    let aggiungi: ([URL]) -> Void
    let sposta: (String, Int) -> Void

    var body: some View {
        ZStack {
            Color.clear
            SchedaView(gruppo: stato.gruppo, mostraNomi: stato.aperto, apriApp: { path in
                NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: path), configuration: .init()) { _, _ in
                    DispatchQueue.main.async { stato.chiudi() }
                }
            }, sposta: sposta)
            .dropDestination(for: URL.self) { urls, _ in aggiungi(urls); return true }
            .shadow(color: .black.opacity(0.3), radius: 16, y: 8)
            .scaleEffect(stato.aperto ? 1 : 56 / larghezza)
            .opacity(stato.aperto ? 1 : 0)
            .position(stato.aperto ? destinazione : origine)
        }
        .ignoresSafeArea()
    }
}

// Il gruppo resta attivo: dal secondo clic il pannello è immediato e l'icona segue l'aspetto del Mac
@MainActor
final class GruppoDelegate: NSObject, NSApplicationDelegate {
    var gruppo: Gruppo
    var pannello: Pannello?
    var centro = CGPoint.zero
    var monitor: Any?
    var sorveglianza: Timer?
    var ultimoTrascinamento = NSPasteboard(name: .drag).changeCount
    var sosta = 0
    var stato: Stato?
    var timer: Timer?
    var aspetto = ""
    init(gruppo: Gruppo) { self.gruppo = gruppo }

    func applicationDidFinishLaunching(_ notification: Notification) {
        aggiornaIcona()
        timer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.aggiornaIcona() }
        }
        // All'avvio del Mac (elemento di login) non aprire il pannello
        let evento = NSAppleEventManager.shared().currentAppleEvent
        let alLogin = evento?.paramDescriptor(forKeyword: AEKeyword(keyAEPropData))?.enumCodeValue == OSType(keyAELaunchedAsLogInItem)
        if !alLogin && pannello == nil { mostra() }

        // Clic in altre app: al rilascio chiude solo se il puntatore è fuori dal riquadro
        monitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            MainActor.assumeIsolated { self?.chiudiSeFuori() }
        }
        sorveglianza = Timer.scheduledTimer(withTimeInterval: 0.15, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.controllaTrascinamento() }
        }
        if let s = sorveglianza { RunLoop.main.add(s, forMode: .common) }
    }

    func chiudiSeFuori() {
        guard pannello != nil else { return }
        if NSEvent.pressedMouseButtons != 0 {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self] in self?.chiudiSeFuori() }
        } else if !riquadro().contains(NSEvent.mouseLocation) {
            stato?.chiudi()
        }
    }

    func riquadro() -> NSRect {
        let dim = NSHostingView(rootView: SchedaView(gruppo: gruppo)).fittingSize
        return NSRect(x: centro.x - dim.width / 2, y: centro.y - dim.height / 2, width: dim.width, height: dim.height)
    }

    // Trascinando un'app e fermandosi sull'icona, il gruppo si apre e il trascinamento continua
    func controllaTrascinamento() {
        let appunti = NSPasteboard(name: .drag)
        guard NSEvent.pressedMouseButtons & 1 == 1 else {
            ultimoTrascinamento = appunti.changeCount
            sosta = 0
            return
        }
        guard pannello == nil, appunti.changeCount != ultimoTrascinamento,
              let salvato = UserDefaults.standard.string(forKey: "posizioneIcona") else { return }
        let icona = NSPointFromString(salvato)
        let mouse = NSEvent.mouseLocation
        sosta = hypot(mouse.x - icona.x, mouse.y - icona.y) < 36 ? sosta + 1 : 0
        let urls = appunti.readObjects(forClasses: [NSURL.self]) as? [URL] ?? []
        if sosta >= 3 && urls.contains(where: { $0.pathExtension == "app" }) { mostra() }
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        aggiungi(urls)
        if pannello == nil { mostra() }
    }

    func sposta(_ path: String, _ indice: Int) {
        guard let i = gruppo.app.firstIndex(of: path), i != indice else { return }
        gruppo.app.remove(at: i)
        gruppo.app.insert(path, at: indice)
        stato?.gruppo = gruppo
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { [weak self] in
            guard let self else { return }
            do { try Archivio.aggiorna(self.gruppo) } catch { NSSound.beep() }
            self.aspetto = ""
            self.aggiornaIcona()
        }
    }

    func aggiungi(_ urls: [URL]) {
        let nuove = urls.filter { $0.pathExtension == "app" && !gruppo.app.contains($0.path)
            && $0.lastPathComponent != gruppo.nome + ".app" }
        guard !nuove.isEmpty else { return }
        gruppo.app += nuove.map { $0.path }
        stato?.gruppo = gruppo
        do { try Archivio.aggiorna(gruppo) } catch { NSSound.beep() }
        aspetto = ""
        aggiornaIcona()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        UserDefaults.standard.set(NSStringFromPoint(NSEvent.mouseLocation), forKey: "posizioneIcona")
        if pannello == nil { mostra() } else { stato?.chiudi() }
        return false
    }

    func aggiornaIcona() {
        let preferenze = UserDefaults.standard
        preferenze.synchronize()
        let chiavi = ["AppleInterfaceStyle", "AppleIconAppearanceTheme", "AppleIconAppearanceTintColor",
                      "AppleIconAppearanceCustomTintColor", "AppleAccentColor"]
        let attuale = chiavi.map { String(describing: preferenze.object(forKey: $0)) }.joined()
            + NSApp.effectiveAppearance.name.rawValue
        guard attuale != aspetto else { return }
        aspetto = attuale
        NSApp.applicationIconImage = Archivio.immagine(gruppo)
        Archivio.fissaIcona(gruppo, in: Bundle.main.bundleURL)
    }

    func mostra() {
        aggiornaIcona()
        let mouse = NSEvent.mouseLocation
        guard let schermo = NSScreen.screens.first(where: { $0.frame.contains(mouse) }) ?? NSScreen.main else { return }
        let tutto = schermo.frame
        let area = schermo.visibleFrame
        let dim = NSHostingView(rootView: SchedaView(gruppo: gruppo)).fittingSize

        // Coordinate AppKit (dal basso) convertite in coordinate SwiftUI (dall'alto)
        let x = min(max(mouse.x, area.minX + dim.width / 2 + 8), area.maxX - dim.width / 2 - 8)
        let basso = min(max(mouse.y + 12, area.minY + 10), area.maxY - dim.height - 8)
        let destinazione = CGPoint(x: x - tutto.minX, y: tutto.maxY - basso - dim.height / 2)
        let origine = CGPoint(x: mouse.x - tutto.minX, y: tutto.maxY - mouse.y)

        let nuovoStato = Stato(gruppo)
        centro = CGPoint(x: x, y: basso + dim.height / 2)
        let p = Pannello(contentRect: tutto, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.isReleasedWhenClosed = false
        p.contentView = VistaPrimoClic(rootView: EspansioneView(
            stato: nuovoStato, origine: origine, destinazione: destinazione, larghezza: dim.width,
            aggiungi: { [weak self] urls in self?.aggiungi(urls) },
            sposta: { [weak self] path, i in self?.sposta(path, i) }))
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = false
        p.level = .popUpMenu
        p.suAnnulla = { [weak nuovoStato] in nuovoStato?.chiudi() }
        nuovoStato.allaFine = { [weak self, weak p] in
            p?.orderOut(nil)
            if self?.pannello === p { self?.pannello = nil; self?.stato = nil }
        }
        p.setFrame(tutto, display: true)
        pannello = p
        stato = nuovoStato
        if NSEvent.pressedMouseButtons == 0 {
            NSApp.activate(ignoringOtherApps: true)
            p.makeKeyAndOrderFront(nil)
        } else {
            p.orderFrontRegardless()
        }
        DispatchQueue.main.async { nuovoStato.apri() }
    }

    // Cambio app da tastiera
    func applicationDidResignActive(_ notification: Notification) {
        if NSEvent.pressedMouseButtons == 0 { stato?.chiudi() }
    }
}

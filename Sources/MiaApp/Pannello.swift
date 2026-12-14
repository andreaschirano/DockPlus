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

    var body: some View {
        let colonne = min(4, max(2, gruppo.app.count))
        VStack(spacing: 12) {
            Text(gruppo.nome).font(.headline).opacity(mostraNomi ? 1 : 0)
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(84)), count: colonne), spacing: 12) {
                ForEach(gruppo.app, id: \.self) { path in
                    Button { apriApp(path) } label: {
                        VStack(spacing: 4) {
                            Image(nsImage: icona(path)).resizable().frame(width: 56, height: 56)
                            Text(nomeApp(path)).font(.caption).lineLimit(1).opacity(mostraNomi ? 1 : 0)
                        }
                        .frame(width: 84)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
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
    let gruppo: Gruppo
    @ObservedObject var stato: Stato
    let origine: CGPoint
    let destinazione: CGPoint
    let larghezza: CGFloat

    var body: some View {
        ZStack {
            Color.black.opacity(0.01).onTapGesture { stato.chiudi() }
            SchedaView(gruppo: gruppo, mostraNomi: stato.aperto) { path in
                NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: path), configuration: .init()) { _, _ in
                    DispatchQueue.main.async { stato.chiudi() }
                }
            }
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
final class GruppoDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    let gruppo: Gruppo
    var pannello: Pannello?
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
        if !alLogin { mostra() }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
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
        let immagine = NSImage(size: NSSize(width: 512, height: 512))
        immagine.addRepresentation(Archivio.disegnaIcona(gruppo, lato: 512))
        NSApp.applicationIconImage = immagine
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

        let nuovoStato = Stato()
        let p = Pannello(contentRect: tutto, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.isReleasedWhenClosed = false
        p.contentView = VistaPrimoClic(rootView: EspansioneView(
            gruppo: gruppo, stato: nuovoStato, origine: origine, destinazione: destinazione, larghezza: dim.width))
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = false
        p.level = .popUpMenu
        p.delegate = self
        p.suAnnulla = { [weak nuovoStato] in nuovoStato?.chiudi() }
        nuovoStato.allaFine = { [weak self, weak p] in
            p?.orderOut(nil)
            if self?.pannello === p { self?.pannello = nil; self?.stato = nil }
        }
        p.setFrame(tutto, display: true)
        pannello = p
        stato = nuovoStato
        NSApp.activate(ignoringOtherApps: true)
        p.makeKeyAndOrderFront(nil)
        DispatchQueue.main.async { nuovoStato.apri() }
    }

    func windowDidResignKey(_ notification: Notification) { stato?.chiudi() }
}

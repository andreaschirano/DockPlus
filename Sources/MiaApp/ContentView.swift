import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    @State private var gruppi = Archivio.carica()
    @State private var bozza = Gruppo(nome: "", app: [])
    @State private var vecchioNome: String?
    @State private var messaggio = ""

    var body: some View {
        HStack(spacing: 0) {
            VStack {
                ScrollView {
                    VStack(spacing: 4) {
                        ForEach(gruppi) { g in
                            Button { bozza = g; vecchioNome = g.nome; messaggio = "" } label: {
                                Insegna(testo: g.nome)
                                    .padding(.horizontal, 8)
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 28)
                                    .background(bozza.id == g.id ? Color.accentColor.opacity(0.35) : Color.primary.opacity(0.07),
                                                in: RoundedRectangle(cornerRadius: 7))
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(8)
                }
                Button("Nuovo gruppo") { nuovo() }.padding(.bottom)
            }
            .frame(width: 180)
            Divider()
            VStack(alignment: .leading, spacing: 12) {
                TextField("Nome del gruppo", text: $bozza.nome)
                List(bozza.app, id: \.self) { path in
                    HStack {
                        Image(nsImage: icona(path)).resizable().frame(width: 24, height: 24)
                        Text(nomeApp(path))
                        Spacer()
                        Button("Togli") { bozza.app.removeAll { $0 == path } }
                    }
                }
                HStack {
                    Button("Aggiungi app…") { aggiungi() }
                    Spacer()
                    if vecchioNome != nil { Button("Elimina", role: .destructive) { elimina() } }
                    Button("Salva gruppo") { salva() }
                        .buttonStyle(.borderedProminent)
                        .disabled(bozza.app.count < 2 || bozza.nome.trimmingCharacters(in: .whitespaces).isEmpty)
                }
                Text("Versione 1.7").font(.caption2).foregroundStyle(.tertiary)
                Text(messaggio.isEmpty ? "Servono un nome e almeno 2 app." : messaggio)
                    .font(.caption).foregroundStyle(.secondary)
            }
            .padding()
        }
        .frame(minWidth: 640, minHeight: 420)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            gruppi = Archivio.carica()
            if let g = gruppi.first(where: { $0.id == bozza.id }), g.app.count >= bozza.app.count { bozza = g }
        }
    }

    func nuovo() { bozza = Gruppo(nome: "", app: []); vecchioNome = nil; messaggio = "" }

    func aggiungi() {
        let panel = NSOpenPanel()
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.allowedContentTypes = [.application]
        panel.allowsMultipleSelection = true
        guard panel.runModal() == .OK else { return }
        for url in panel.urls where !bozza.app.contains(url.path) { bozza.app.append(url.path) }
    }

    func salva() {
        var g = bozza
        g.nome = g.nome.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "/", with: "-")
        do {
            try Archivio.salva(g, vecchioNome: vecchioNome)
            let nuovoGruppo = vecchioNome == nil
            bozza = g; vecchioNome = g.nome; gruppi = Archivio.carica()
            messaggio = nuovoGruppo ? "Creato. Trascina l'icona dal Finder nel Dock." : "Modifiche salvate."
            if nuovoGruppo { NSWorkspace.shared.activateFileViewerSelecting([Archivio.url(g.nome)]) }
        } catch { messaggio = error.localizedDescription }
    }

    func elimina() {
        if let v = vecchioNome { Archivio.elimina(v) }
        gruppi = Archivio.carica(); nuovo()
    }
}

// Nome che scorre in loop se non entra nel pulsante
struct Insegna: View {
    let testo: String
    var body: some View {
        GeometryReader { geo in
            let larghezza = ceil((testo as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: 13)]).width)
            if larghezza <= geo.size.width {
                Text(testo).font(.system(size: 13)).frame(width: geo.size.width, height: geo.size.height)
            } else {
                TimelineView(.animation) { t in
                    let passo = larghezza + 40
                    let x = CGFloat((t.date.timeIntervalSinceReferenceDate * 30).truncatingRemainder(dividingBy: Double(passo)))
                    HStack(spacing: 40) {
                        Text(testo).fixedSize()
                        Text(testo).fixedSize()
                    }
                    .font(.system(size: 13))
                    .offset(x: -x)
                    .frame(width: geo.size.width, height: geo.size.height, alignment: .leading)
                    .clipped()
                }
            }
        }
    }
}

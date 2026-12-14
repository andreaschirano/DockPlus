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
                List(gruppi) { g in
                    Button(g.nome) { bozza = g; vecchioNome = g.nome; messaggio = "" }
                        .buttonStyle(.plain)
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
                Text("Versione 1.6").font(.caption2).foregroundStyle(.tertiary)
                Text(messaggio.isEmpty ? "Servono un nome e almeno 2 app." : messaggio)
                    .font(.caption).foregroundStyle(.secondary)
            }
            .padding()
        }
        .frame(minWidth: 640, minHeight: 420)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            gruppi = Archivio.carica()
            if let g = gruppi.first(where: { $0.id == bozza.id }), g.app.count > bozza.app.count { bozza = g }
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
            bozza = g; vecchioNome = g.nome; gruppi = Archivio.carica()
            messaggio = "Salvato. Trascina l'icona dal Finder nel Dock."
            NSWorkspace.shared.activateFileViewerSelecting([Archivio.url(g.nome)])
        } catch { messaggio = error.localizedDescription }
    }

    func elimina() {
        if let v = vecchioNome { Archivio.elimina(v) }
        gruppi = Archivio.carica(); nuovo()
    }
}

import SwiftUI

final class Pannello: NSPanel {
    override var canBecomeKey: Bool { true }
    override func cancelOperation(_ sender: Any?) { NSApp.terminate(nil) }
}

struct GrigliaView: View {
    let gruppo: Gruppo
    @State private var aperto = false
    var body: some View {
        let colonne = min(4, max(2, gruppo.app.count))
        VStack(spacing: 12) {
            Text(gruppo.nome).font(.headline)
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(84)), count: colonne), spacing: 12) {
                ForEach(gruppo.app, id: \.self) { path in
                    Button {
                        NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: path), configuration: .init()) { _, _ in
                            DispatchQueue.main.async { NSApp.terminate(nil) }
                        }
                    } label: {
                        VStack(spacing: 4) {
                            Image(nsImage: icona(path)).resizable().frame(width: 56, height: 56)
                            Text(nomeApp(path)).font(.caption).lineLimit(1)
                        }
                        .frame(width: 84)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(18)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 22))
        .shadow(color: .black.opacity(0.3), radius: 12, y: 6)
        .padding(24)
        .fixedSize()
        // Il riquadro "cresce" dal Dock con un piccolo rimbalzo
        .scaleEffect(aperto ? 1 : 0.2, anchor: .bottom)
        .opacity(aperto ? 1 : 0)
        .onAppear {
            DispatchQueue.main.async {
                withAnimation(.spring(response: 0.35, dampingFraction: 0.72)) { aperto = true }
            }
        }
    }
}

@MainActor
final class GruppoDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    let gruppo: Gruppo
    var pannello: Pannello?
    init(gruppo: Gruppo) { self.gruppo = gruppo }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let vista = NSHostingView(rootView: GrigliaView(gruppo: gruppo))
        let dimensioni = vista.fittingSize
        let p = Pannello(contentRect: NSRect(origin: .zero, size: dimensioni),
                         styleMask: [.borderless], backing: .buffered, defer: false)
        p.contentView = vista
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = false
        p.level = .popUpMenu
        p.delegate = self

        let mouse = NSEvent.mouseLocation
        if let area = (NSScreen.screens.first { $0.frame.contains(mouse) } ?? NSScreen.main)?.visibleFrame {
            let x = min(max(mouse.x - dimensioni.width / 2, area.minX + 8), area.maxX - dimensioni.width - 8)
            let y = min(max(mouse.y - 24, area.minY - 16), area.maxY - dimensioni.height - 8)
            p.setFrameOrigin(NSPoint(x: x, y: y))
        }
        pannello = p
        NSApp.activate(ignoringOtherApps: true)
        p.makeKeyAndOrderFront(nil)
    }

    func windowDidResignKey(_ notification: Notification) { NSApp.terminate(nil) }
}

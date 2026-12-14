import SwiftUI

// La stessa app fa due cose: editor dei gruppi, oppure (se contiene group.json) gruppo nel Dock.
@main
enum Avvio {
    @MainActor static func main() {
        if let url = Bundle.main.url(forResource: "group", withExtension: "json"),
           let data = try? Data(contentsOf: url),
           let gruppo = try? JSONDecoder().decode(Gruppo.self, from: data) {
            let app = NSApplication.shared
            let delegate = GruppoDelegate(gruppo: gruppo)
            app.delegate = delegate
            withExtendedLifetime(delegate) { app.run() }
        } else {
            EditorApp.main()
        }
    }
}

struct EditorApp: App {
    var body: some Scene {
        WindowGroup("Gruppi nel Dock") { ContentView() }
    }
}

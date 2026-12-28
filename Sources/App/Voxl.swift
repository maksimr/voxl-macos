import SwiftUI

@main
struct Voxl: App {
    @NSApplicationDelegateAdaptor(Host.self) private var host
    @Environment(\.openSettings) private var openSettings
    @StateObject private var menu = MenuBar()

    var body: some Scene {
        Settings {
            SettingsView(menu: menu, host: host)
        }
        .onChange(of: host.running, initial: true) {
            host.openSettings = { [openSettings] in openSettings() }
            menu.update(host: host)
        }
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("New Connection…") { menu.showConnections(adding: true) }
                    .keyboardShortcut("n")
            }
        }
    }
}

// Use the property wrapper, since Command Line Tools don't ship the SwiftUI State macro.
typealias ViewState<Value> = SwiftUI.State<Value>

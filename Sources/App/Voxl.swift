import SwiftUI

@main
struct Voxl: App {
    @NSApplicationDelegateAdaptor(Host.self) private var host

    var body: some Scene {
        VoxlSettings(host: host)
    }
}

private struct VoxlSettings: Scene {
    @ObservedObject var host: Host
    @Environment(\.openSettings) private var openSettings
    @StateObject private var menu = MenuBar()

    var body: some Scene {
        let icon = MenuBarIcon(sharing: host.running, connected: menu.viewers.contains { $0.status == .connected })
        Settings {
            SettingsView(menu: menu, host: host)
        }
        .onChange(of: icon, initial: true) {
            host.openSettings = { [openSettings] in openSettings() }
            menu.update(host: host, icon: icon)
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

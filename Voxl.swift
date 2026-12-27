import ServiceManagement
import SwiftUI

@main
struct Voxl: App {
    @NSApplicationDelegateAdaptor(Host.self) private var host
    @Environment(\.openSettings) private var openSettings
    @Environment(\.scenePhase) private var phase
    @StateObject private var menu = MenuBar()

    var body: some Scene {
        Settings {
            VStack(spacing: 0) {
                HStack(spacing: 20) {
                    ForEach(SettingsTab.allCases, id: \.self) { tab in
                        Button {
                            menu.tab = tab
                        } label: {
                            VStack(spacing: 3) {
                                Image(systemName: tab == .general ? "gearshape" : sharingSymbol)
                                    .font(.title).frame(height: 24).accessibilityHidden(true)
                                Text(tab.rawValue).font(.subheadline)
                            }
                            .foregroundStyle(menu.tab == tab ? Color.primary : Color.secondary)
                            .contentShape(Rectangle())
                        }
                        .accessibilityAddTraits(menu.tab == tab ? .isSelected : [])
                    }
                }
                .buttonStyle(.plain).padding(.vertical, 8)
                Divider()
                switch menu.tab {
                case .general: LoginSettings()
                case .sharing: Sharing(host: host).frame(height: 350)
                }
            }
            .navigationTitle(menu.tab.rawValue)
            .toolbarBackground(.hidden, for: .windowToolbar)
            .frame(width: 520)
            .onAppear { host.refreshNetworks() }
            .onChange(of: phase) { _, value in if value == .active { host.refreshNetworks() } }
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

enum SettingsTab: String, CaseIterable {
    case general = "General"
    case sharing = "Screen Sharing"
}

struct NewConnection: View {
    let menu: MenuBar
    @Binding var adding: Bool
    @ViewState private var link = ""

    var body: some View {
        let connection = Connection(link)
        VStack(alignment: .leading, spacing: 12) {
            Text("New Connection").font(.title2.bold())
            TextField("Voxl link or host address", text: $link)
                .textFieldStyle(.roundedBorder).controlSize(.large).privacySensitive()
            if !link.isEmpty && connection == nil {
                Text("Enter a host or HTTPS address. HTTP only works on localhost.").foregroundStyle(.red)
            } else {
                Text("Paste the full private link. Voxl saves it on this Mac after you connect.").foregroundStyle(.secondary)
            }
            HStack {
                Spacer()
                Button("Cancel") { adding = false }.keyboardShortcut(.cancelAction)
                Button("Connect") {
                    guard let connection else { return }
                    adding = false
                    menu.connect(connection)
                }
                .keyboardShortcut(.defaultAction).disabled(connection == nil)
            }
            .padding(.top, 8)
        }
    }
}

struct CopyLinkButton: View {
    let url: String
    var title = "Copy"

    var body: some View {
        Button(title, systemImage: "link") {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(url, forType: .string)
        }
        .help("Copy private sharing link")
    }
}

private struct Sharing: View {
    @ObservedObject var host: Host
    @ViewState private var confirmRevocation = false

    var body: some View {
        Form {
            if host.running && host.link == nil {
                Text(host.message)
            } else if !host.message.isEmpty {
                Label {
                    Text(host.message).fixedSize(horizontal: false, vertical: true)
                } icon: {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                }
                .listRowBackground(Color.orange.opacity(0.15))
            }
            Section {
                Toggle("Start sharing when Voxl opens", isOn: $host.shareOnLaunch)
                    .disabled(host.address.isEmpty)
                    .help("Share this Mac whenever Voxl launches, including at login.")
            }
            Section {
                Picker("Address", selection: $host.address) {
                    if !host.networks.contains(host.address) {
                        Text("\(host.address) (offline)").tag(host.address)
                    }
                    ForEach(host.networks, id: \.self) { ip in
                        Text(ip == "127.0.0.1" ? "This Mac only" : ip).tag(ip)
                    }
                }
                Picker("Quality", selection: $host.highQualityRetina) {
                    Text("Standard").tag(false)
                    Text("High Quality Retina").tag(true)
                }
                .help("High Quality Retina targets up to 4K at 60 fps on fast connections. Choose Standard if scrolling lags. Stop sharing to change quality.")
                Toggle("Allow remote control", isOn: $host.control)
            }
            .disabled(host.running)
            Section("Private Link") {
                Text(host.control ? "Anyone with the link can see and control this Mac and hear system audio while you share."
                                  : "Anyone with the link can see your screen and hear system audio while you share.")
                    .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                if let link = host.link {
                    LabeledContent(host.address) { CopyLinkButton(url: link.url(for: host.address)) }
                    if let name = host.magicDNSName {
                        LabeledContent("Tailscale MagicDNS: \(name)") { CopyLinkButton(url: link.url(for: name)) }
                    }
                    Text("Verify this SHA-256 fingerprint in the browser:\n\(link.fingerprint)")
                        .font(.caption).foregroundStyle(.secondary).textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                } else if !host.running {
                    LabeledContent("Start sharing to copy a reusable link.") {
                        Button("Revoke Link…") { confirmRevocation = true }
                            .disabled(host.address.isEmpty)
                            .confirmationDialog("Revoke the \(host.control ? "remote-control" : "view-only") link for \(host.address)?",
                                                isPresented: $confirmRevocation, titleVisibility: .visible) {
                                Button("Revoke Link", role: .destructive) { host.revokeLink() }
                            } message: {
                                Text("Everyone using this link will need a new one next time you share.")
                            }
                    }
                }
            }
            .labelStyle(.titleOnly)
        }
        .formStyle(.grouped)
    }
}

private struct LoginSettings: View {
    @ViewState private var loginStatus = SMAppService.mainApp.status
    @Environment(\.scenePhase) private var phase

    var body: some View {
        Form {
            Toggle("Start at login", isOn: Binding(get: { loginStatus == .enabled }, set: setStartAtLogin))
                .help("Start Voxl in the menu bar when you sign in to macOS.")
            if loginStatus == .requiresApproval {
                Button("Allow in Login Items…") { SMAppService.openSystemSettingsLoginItems() }
            }
        }
        .formStyle(.grouped).frame(height: loginStatus == .requiresApproval ? 130 : 90)
        .onChange(of: phase, initial: true) { _, _ in loginStatus = SMAppService.mainApp.status }
    }

    private func setStartAtLogin(_ enabled: Bool) {
        let service = SMAppService.mainApp
        do {
            if !enabled {
                try service.unregister()
            } else if service.status == .requiresApproval {
                SMAppService.openSystemSettingsLoginItems()
            } else {
                try service.register()
            }
        } catch {
            NSAlert(error: error).runModal()
        }
        loginStatus = service.status
    }
}

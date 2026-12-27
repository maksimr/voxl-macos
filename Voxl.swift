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
            menu.update(host: host, openSettings: openSettings)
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

struct ComputerLabel: View {
    let address: String
    var connected = false
    let detail: String

    var body: some View {
        let device = SavedLinks.device(for: address)
        HStack(spacing: 14) {
            Image(systemName: device?.icon ?? "globe")
                .font(.system(size: 18))
                .foregroundStyle(connected ? Color.indigo : Color.primary)
                .frame(width: 36, height: 36)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(address).font(.headline).lineLimit(1).truncationMode(.middle)
                Text(detail).font(.subheadline).foregroundStyle(.secondary)
            }
            .help(address)
        }
    }
}

struct NewConnection: View {
    let menu: MenuBar
    @Binding var adding: Bool
    @ViewState private var link = ""

    var body: some View {
        let connection = Connection(link)
        VStack(alignment: .leading, spacing: 12) {
            Text("New Connection").font(.title2.bold())
            TextField("IP address or hostname, e.g. mac-mini", text: $link)
                .textFieldStyle(.roundedBorder).controlSize(.large).privacySensitive()
            if !link.isEmpty && connection == nil {
                Text("Enter a host or HTTPS address. HTTP only works on localhost.").foregroundStyle(.red)
            } else {
                Text("If the Mac requires a password, you’ll be asked to paste it after connecting.").foregroundStyle(.secondary)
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

private struct Sharing: View {
    @ObservedObject var host: Host
    @ViewState private var editingPassword = false
    @ViewState private var confirmOpenAccess = false
    @ViewState private var password = ""
    @ViewState private var confirmation = ""

    private var openAccessWarning: String {
        host.control ? "Anyone who can reach this address can see and control this Mac and hear system audio."
                     : "Anyone who can reach this address can see your screen and hear system audio."
    }

    var body: some View {
        Form {
            if !host.message.isEmpty {
                Text(host.message).fixedSize(horizontal: false, vertical: true)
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
            Section("Access") {
                Toggle("Require password", isOn: Binding(get: { host.requiresPassword }, set: { required in
                    if required { host.requiresPassword = true } else { confirmOpenAccess = true }
                }))
                .disabled(host.running)
                .confirmationDialog("Share without a password?", isPresented: $confirmOpenAccess, titleVisibility: .visible) {
                    Button("Allow Without Password", role: .destructive) { host.requiresPassword = false }
                } message: {
                    Text(openAccessWarning + " This also applies when Voxl starts sharing automatically.")
                }
                if !host.requiresPassword {
                    Text(openAccessWarning).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
                } else if !host.running {
                    LabeledContent(host.hasPassword ? "Password saved in Keychain" : "Set a password to start sharing") {
                        Button(host.hasPassword ? "Change Password…" : "Set Password…") { editingPassword = true }
                            .disabled(host.address.isEmpty)
                    }
                }
                if let fingerprint = host.fingerprint {
                    LabeledContent("Connect to") { Text("\(host.address):6901").textSelection(.enabled) }
                    if let name = host.magicDNSName {
                        LabeledContent("Tailscale MagicDNS") { Text(name).textSelection(.enabled) }
                    }
                    Text("Verify this SHA-256 fingerprint on the other Mac:\n\(fingerprint)")
                        .font(.caption).foregroundStyle(.secondary).textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .formStyle(.grouped)
        .sheet(isPresented: $editingPassword, onDismiss: { password = ""; confirmation = "" }) {
            VStack(alignment: .leading, spacing: 12) {
                Text(host.hasPassword ? "Change Password" : "Set Password").font(.title2.bold())
                Text("Voxl saves this password in Keychain for \(host.control ? "remote control" : "view only") at \(host.address).")
                    .foregroundStyle(.secondary)
                SecureField("New password", text: $password)
                SecureField("Confirm password", text: $confirmation)
                HStack {
                    Spacer()
                    Button("Cancel") { editingPassword = false }.keyboardShortcut(.cancelAction)
                    Button("Save") {
                        do {
                            try host.setPassword(password)
                            editingPassword = false
                        } catch { NSAlert(error: error).runModal() }
                    }
                    .keyboardShortcut(.defaultAction)
                    .disabled(!HostPassword.isValid(password) || password != confirmation)
                }
            }
            .padding(24).frame(width: 380)
        }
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

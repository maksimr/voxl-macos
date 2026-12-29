import ServiceManagement
import SwiftUI

struct SettingsView: View {
    @ObservedObject var menu: MenuBar
    @ObservedObject var host: Host
    @Environment(\.scenePhase) private var phase

    var body: some View {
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
            case .sharing: Sharing(host: host).frame(height: 430)
            }
        }
        .navigationTitle(menu.tab.rawValue)
        .toolbarBackground(.hidden, for: .windowToolbar)
        .frame(width: 520)
        .onAppear { host.refreshNetworks() }
        .onChange(of: phase) { _, value in if value == .active { host.refreshNetworks() } }
    }
}

enum SettingsTab: String, CaseIterable {
    case general = "General"
    case sharing = "Screen Sharing"
}

struct CopyLinkButton: View {
    var title = "Copy"
    let url: () throws -> String

    var body: some View {
        Button(title, systemImage: "link") {
            do {
                let link = try url()
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(link, forType: .string)
            } catch { NSAlert(error: error).runModal() }
        }
        .help("Copy private sharing link")
    }
}

private struct Sharing: View {
    @ObservedObject var host: Host
    @ViewState private var magicDNSName: String?
    @ViewState private var confirmRevocation = false
    @ViewState private var editingPassword = false
    @ViewState private var removingPassword = false
    @ViewState private var password = ""
    @ViewState private var confirmation = ""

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
                Picker("Link Address", selection: $host.address) {
                    if !host.networks.contains(host.address) {
                        Text("\(host.address) (offline)").tag(host.address)
                    }
                    ForEach(host.networks, id: \.self) { ip in
                        Text(ip).tag(ip)
                    }
                }
                Picker("Default Quality", selection: $host.highQualityRetina) {
                    Text("Standard").tag(false)
                    Text("High Quality Retina").tag(true)
                }
                .help("Viewers can override this default. High Quality Retina targets up to 4K at 60 fps. Stop sharing to change the default.")
                Toggle("Allow remote control", isOn: $host.control)
            } footer: {
                Text("Voxl listens on all IPv4 interfaces, regardless of the link address.")
            }
            .disabled(host.running)
            Section("Password Access") {
                LabeledContent(host.hasPassword ? "\(host.address):6901" : "Off") {
                    if host.hasPassword {
                        Button("Remove…") { removingPassword = true }
                            .confirmationDialog("Remove the sharing password for \(host.address)?",
                                                isPresented: $removingPassword, titleVisibility: .visible) {
                                Button("Remove Password", role: .destructive) {
                                    do { try host.setPassword(nil) }
                                    catch { NSAlert(error: error).runModal() }
                                }
                            } message: { Text("The private link will still work.") }
                    }
                    Button(host.hasPassword ? "Change Password…" : "Set Password…") { editingPassword = true }
                }
                .disabled(host.running || host.address.isEmpty)
            }
            Section("Private Link") {
                Text(host.control ? "Anyone with the link can see and control this Mac and hear system audio while you share."
                                  : "Anyone with the link can see your screen and hear system audio while you share.")
                    .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                if let link = host.link {
                    LabeledContent(host.address) { CopyLinkButton { link.url(for: host.address) } }
                        .onDisappear { magicDNSName = nil }
                        .task(id: host.networks) {
                            let address = host.address
                            let name = await Task.detached { Host.magicDNSName(for: address) }.value
                            if !Task.isCancelled { magicDNSName = name }
                        }
                    if let name = magicDNSName {
                        LabeledContent("Tailscale MagicDNS: \(name)") { CopyLinkButton { link.url(for: name) } }
                    }
                    Text("Verify this SHA-256 fingerprint with the viewer:\n\(link.fingerprint)")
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
        .sheet(isPresented: $editingPassword, onDismiss: { password = ""; confirmation = "" }) {
            VStack(alignment: .leading, spacing: 12) {
                Text(host.hasPassword ? "Change Password" : "Set Password").font(.title2.bold())
                Text("Voxl saves this password in Keychain for \(host.control ? "remote control" : "view only") at \(host.address). Private links still work without it.")
                    .foregroundStyle(.secondary)
                SecureField("New password (at least 12 characters)", text: $password)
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
                    .disabled(host.running || !HostPassword.isValid(password) || password != confirmation)
                }
            }
            .padding(20).frame(width: 380)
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

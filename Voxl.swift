import ServiceManagement
import SwiftUI
import UniformTypeIdentifiers

@main
struct Voxl: App {
    @NSApplicationDelegateAdaptor(Host.self) private var host
    @Environment(\.openWindow) private var openWindow

    var body: some Scene {
        Window("Voxl", id: "voxl") {
            Dashboard(host: host)
        }
        .defaultSize(width: 800, height: 500)
        .windowResizability(.contentMinSize)

        Settings { LoginSettings(host: host) }

        MenuBarExtra {
            Button("Open Voxl") {
                openWindow(id: "voxl")
                NSApp.activate(ignoringOtherApps: true)
            }
            if host.running {
                Button("Stop Sharing") { host.stop() }
            }
            Divider()
            Button("Quit Voxl") { NSApp.terminate(nil) }
                .keyboardShortcut("q")
        } label: {
            Label(host.running ? "Voxl is sharing" : "Voxl",
                  systemImage: host.running ? "rectangle.on.rectangle.fill" : "rectangle.on.rectangle")
        }
    }
}

// Use the property wrapper, since Command Line Tools don't ship the SwiftUI State macro.
private typealias ViewState<Value> = SwiftUI.State<Value>

private enum Page: String {
    case all = "All Connections"
    case sharing = "Share This Mac"
}

private struct ComputerIcon: View {
    var icon = "studio-display"

    var body: some View {
        let family = icon.prefix { $0 != "-" }
        if let type = UTType("com.apple.\(icon)") ?? UTType("com.apple.\(family)") {
            Image(nsImage: NSWorkspace.shared.icon(for: type))
                .resizable().scaledToFit().accessibilityHidden(true)
        } else {
            Image(systemName: "desktopcomputer").resizable().scaledToFit().accessibilityHidden(true)
        }
    }
}

struct Dashboard: View {
    @ObservedObject var host: Host
    private let savedLinks = SavedLinks()
    @ViewState private var savedNames: [String] = []
    @ViewState private var page: Page = .all
    @ViewState private var adding = false
    @ViewState private var link = ""
    @ViewState private var viewer: Viewer?
    @Environment(\.scenePhase) private var phase

    var body: some View {
        NavigationSplitView {
            List(selection: $page) {
                Section("Connections") {
                    Label(Page.all.rawValue, systemImage: "desktopcomputer").tag(Page.all)
                }
                Section("Sharing") {
                    Label(Page.sharing.rawValue, systemImage: "rectangle.on.rectangle")
                        .badge(host.fingerprint != nil ? Text("On") : nil)
                        .tag(Page.sharing)
                }
            }
            .safeAreaInset(edge: .bottom, alignment: .leading) {
                SettingsLink { Label("Settings…", systemImage: "gearshape") }
                    .buttonStyle(.plain).foregroundStyle(.secondary).padding()
            }
            .navigationSplitViewColumnWidth(min: 190, ideal: 205, max: 260)
        } detail: {
            Group {
                if page == .sharing {
                    Sharing(host: host)
                } else {
                    connections
                }
            }
            .frame(minWidth: 450, minHeight: 380)
            .navigationTitle(page.rawValue)
            .toolbar {
                Button("New Connection…", systemImage: "plus") { adding = true }
                    .keyboardShortcut("n")
                    .help("New Connection (⌘N)")
            }
        }
        .sheet(isPresented: $adding, onDismiss: { link = "" }) { newConnection }
        .onAppear {
            host.refreshNetworks()
            do { savedNames = try savedLinks.names() }
            catch { NSAlert(error: error).runModal() }
        }
        .onChange(of: phase) { _, value in if value == .active { host.refreshNetworks() } }
        .onDisappear { viewer?.close() }
    }

    private var connections: some View {
        List(savedNames, id: \.self) { name in
            let details = SavedLinks.details(name)
            let device = SavedLinks.device(for: details.address)
            HStack(spacing: 14) {
                ComputerIcon(icon: device?.icon ?? "studio-display").frame(width: 56, height: 56)
                VStack(alignment: .leading, spacing: 4) {
                    Text(device?.name ?? details.address).font(.headline).lineLimit(1).truncationMode(.middle)
                    HStack(spacing: 6) {
                        if device != nil {
                            Text(details.address).lineLimit(1).truncationMode(.middle)
                            Text("·")
                        }
                        Label(details.readOnly ? "View Only" : "Remote Control",
                              systemImage: details.readOnly ? "eye" : "cursorarrow").fixedSize()
                    }
                    .font(.subheadline).foregroundStyle(.secondary)
                }
                .alignmentGuide(.listRowSeparatorLeading) { $0[.leading] }
                .help(details.address)
                Spacer()
                Button("Connect") { reconnect(name) }
                    .fixedSize()
                    .accessibilityLabel("Connect to \(name)")
                Menu {
                    Button("Forget Connection…", role: .destructive) { forget(name) }
                } label: {
                    Label("More Options for \(name)", systemImage: "ellipsis.circle")
                        .labelStyle(.iconOnly).font(.title3)
                }
                .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
            }
            .padding(.horizontal, 10).padding(.vertical, 6)
        }
        .listStyle(.inset)
        .overlay {
            if savedNames.isEmpty {
                VStack(spacing: 10) {
                    ZStack(alignment: .bottomTrailing) {
                        ComputerIcon().frame(width: 152, height: 152).padding(.trailing, 52)
                        ComputerIcon(icon: "macbookpro").frame(width: 112, height: 112).offset(y: 8)
                    }
                    Text("Connect to a Computer")
                        .font(.title2.bold())
                    Text("Enter the network address of a Mac running Voxl.")
                        .foregroundStyle(.secondary).multilineTextAlignment(.center)
                        .frame(maxWidth: 290)
                    Button("New Connection…") { adding = true }
                        .buttonStyle(.borderedProminent).controlSize(.large).padding(.top, 8)
                }
            }
        }
    }

    private var newConnection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("New Connection").font(.title2.bold())
            TextField("IP address or hostname, e.g. mac-mini", text: $link)
                .textFieldStyle(.roundedBorder).controlSize(.large).privacySensitive()
            if !link.isEmpty && Connection(link) == nil {
                Text("Enter a host or HTTPS address. HTTP only works on localhost.").foregroundStyle(.red)
            } else {
                Text("If the Mac requires a password, you’ll be asked to paste it after connecting.").foregroundStyle(.secondary)
            }
            HStack {
                Spacer()
                Button("Cancel") { adding = false }.keyboardShortcut(.cancelAction)
                Button("Connect", action: connect)
                    .keyboardShortcut(.defaultAction).disabled(Connection(link) == nil)
            }
            .padding(.top, 8)
        }
        .padding(24).frame(width: 420)
    }

    private func connect() {
        let input = link.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let connection = Connection(input) else { return }
        adding = false
        viewer?.close()
        viewer = Viewer(connection) { readOnly, address in
            do {
                let name = try savedLinks.save(address, readOnly: readOnly)
                if !savedNames.contains(name) { savedNames.append(name); savedNames.sort() }
            } catch { NSAlert(error: error).runModal() }
        }
    }

    private func reconnect(_ name: String) {
        do {
            let connection = try savedLinks.load(name)
            viewer?.close()
            viewer = Viewer(connection)
        } catch { NSAlert(error: error).runModal() }
    }

    private func forget(_ name: String) {
        let prompt = NSAlert()
        prompt.messageText = "Forget \(name)?"
        prompt.informativeText = "This removes the saved address from this Mac’s Keychain."
        prompt.addButton(withTitle: "Forget").hasDestructiveAction = true
        prompt.addButton(withTitle: "Cancel")
        guard prompt.runModal() == .alertFirstButtonReturn else { return }
        do {
            try savedLinks.forget(name)
            savedNames.removeAll { $0 == name }
        } catch { NSAlert(error: error).runModal() }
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
            Section {
                HStack(spacing: 12) {
                    if let computer = NSImage(named: NSImage.computerName) {
                        Image(nsImage: computer).resizable().scaledToFit()
                            .frame(width: 64, height: 64).accessibilityHidden(true)
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Screen Sharing").font(.headline)
                        HStack(spacing: 5) {
                            Circle().fill(host.fingerprint != nil ? Color.green : .secondary).frame(width: 8, height: 8)
                            Text(host.fingerprint != nil ? "On" : host.running ? "Starting…" : "Off")
                                .foregroundStyle(.secondary)
                        }
                    }
                    Spacer()
                    if host.running {
                        Button("Stop Sharing", role: .destructive) { host.stop() }
                    } else {
                        Button("Start Sharing") { host.start() }
                            .buttonStyle(.borderedProminent)
                            .disabled(host.address.isEmpty || (host.requiresPassword && !host.hasPassword))
                    }
                }
                if !host.message.isEmpty {
                    Text(host.message).fixedSize(horizontal: false, vertical: true)
                }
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
                    Text(openAccessWarning + " This also applies when sharing starts at login.")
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
    @ObservedObject var host: Host
    @ViewState private var loginStatus = SMAppService.mainApp.status
    @Environment(\.scenePhase) private var phase

    var body: some View {
        Form {
            Toggle("Start at login", isOn: Binding(get: { loginStatus == .enabled }, set: setStartAtLogin))
                .help("Start Voxl in the menu bar when you sign in to macOS.")
            if loginStatus == .requiresApproval {
                Button("Allow in Login Items…") { SMAppService.openSystemSettingsLoginItems() }
            } else {
                Toggle("Start sharing at login", isOn: $host.shareAtLogin)
                    .disabled(loginStatus != .enabled || host.address.isEmpty)
                    .help("Automatically share this Mac using the selected address and remote control setting.")
            }
        }
        .formStyle(.grouped).frame(width: 380, height: 130)
        .onChange(of: phase, initial: true) { _, _ in loginStatus = SMAppService.mainApp.status }
    }

    private func setStartAtLogin(_ enabled: Bool) {
        let service = SMAppService.mainApp
        do {
            if !enabled {
                try service.unregister()
                host.shareAtLogin = false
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

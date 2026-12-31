import SwiftUI

let sharingSymbol = "rectangle.inset.filled.and.person.filled"

@MainActor
final class MenuBar: NSObject, ObservableObject {
    @Published var tab: SettingsTab = .general
    @Published var adding = false
    @Published private(set) var updateStatus: String?
    @Published private(set) var savedNames: [String] = []
    @Published private(set) var viewers: [Viewer] = []
    fileprivate let links = SavedLinks()
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let popover = NSPopover()
    private weak var host: Host?

    override init() {
        super.init()
        // A transient popover ignores clicks in other apps while Voxl is inactive.
        NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]) { [weak self] _ in
            guard let self, popover.isShown else { return }
            // Leave clicks on the menu bar icon to click(), or it would reopen the popover.
            if let icon = item.button?.window?.frame, NSMouseInRect(NSEvent.mouseLocation, icon, false) { return }
            popover.close()
        }
    }

    func update(host: Host, icon: MenuBarIcon) {
        self.host = host
        guard let button = item.button else { return }
        button.image = icon.image
        button.setAccessibilityLabel(icon.title)
        button.toolTip = icon.title
        button.target = self
        button.action = #selector(click)
        button.sendAction(on: [.leftMouseUp, .rightMouseUp])
    }

    @objc private func click() {
        if popover.isShown {
            popover.close()
        } else {
            showConnections()
        }
    }

    func showConnections(adding: Bool = false) {
        guard let button = item.button, let host else { return }
        self.adding = adding
        guard !popover.isShown else { return }
        reload()
        popover.behavior = .transient
        // AppKit doesn't expose a public switch for the popover arrow.
        if popover.responds(to: NSSelectorFromString("setShouldHideAnchor:")) {
            popover.setValue(true, forKey: "shouldHideAnchor")
        }
        let controller = NSHostingController(rootView: ConnectionsPanel(menu: self, host: host))
        controller.sizingOptions = [.preferredContentSize, .intrinsicContentSize]
        popover.contentViewController = controller
        popover.contentSize = controller.view.fittingSize
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
    }

    private func activate() {
        popover.close()
        NSApp.unhide(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func showSettings(_ tab: SettingsTab) {
        self.tab = tab
        activate()
        host?.openSettings?()
    }

    func checkForUpdates() {
        guard updateStatus == nil else { return }
        updateStatus = "Checking for Updates…"
        Task {
            defer { updateStatus = nil }
            let alert = NSAlert()
            do {
                guard let current = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
                else { throw CocoaError(.fileReadCorruptFile) }
                let update = try await GitHubUpdate.check(current: current)
                activate()
                guard let update else {
                    alert.messageText = "Voxl is up to date"
                    alert.informativeText = "You’re running Voxl \(current)."
                    alert.runModal()
                    return
                }
                alert.messageText = "Voxl \(update.version) is available"
                alert.informativeText = "Replace Voxl \(current) with the ad hoc signed build from GitHub? Restarting ends all sessions. macOS may ask you to grant permissions again."
                alert.addButton(withTitle: "Update and Restart")
                alert.addButton(withTitle: "Cancel")
                guard alert.runModal() == .alertFirstButtonReturn else { return }
                updateStatus = "Updating Voxl…"
                showConnections()
                try await update.install(over: Bundle.main.bundleURL)
                restart()
            } catch {
                activate()
                let failure = NSAlert()
                failure.messageText = "Couldn’t update Voxl"
                failure.informativeText = error.localizedDescription
                failure.addButton(withTitle: "OK")
                failure.addButton(withTitle: "Open GitHub Releases")
                if failure.runModal() == .alertSecondButtonReturn { NSWorkspace.shared.open(GitHubUpdate.releases) }
            }
        }
    }

    func restart() {
        // Wait for this instance to exit so Launch Services doesn't just activate it.
        let script = #"while kill -0 "$1" 2>/dev/null; do /bin/sleep 0.1; done; exec /usr/bin/open "$2""#
        do {
            try Process.run(URL(fileURLWithPath: "/bin/sh"), arguments: [
                "-c", script, "restart", String(getpid()), Bundle.main.bundlePath
            ])
            NSApp.terminate(nil)
        } catch { NSAlert(error: error).runModal() }
    }

    func reload() {
        do { savedNames = try links.names() }
        catch { NSAlert(error: error).runModal() }
    }

    func forget(_ name: String) {
        let prompt = NSAlert()
        prompt.messageText = "Forget \(name)?"
        prompt.informativeText = "This removes the connection and any saved password from this Mac. It doesn’t revoke access on the host."
        prompt.addButton(withTitle: "Forget").hasDestructiveAction = true
        prompt.addButton(withTitle: "Cancel")
        guard prompt.runModal() == .alertFirstButtonReturn else { return }
        do {
            try links.forget(name)
            savedNames.removeAll { $0 == name }
        } catch { NSAlert(error: error).runModal() }
    }

    func reconnect(_ name: String) {
        activate()
        do { connect(try links.load(name), savedReadOnly: SavedLinks.details(name).readOnly) }
        catch { NSAlert(error: error).runModal() }
    }

    func show(_ viewer: Viewer) {
        activate()
        viewer.show()
    }

    func connect(_ connection: Connection, savedReadOnly: Bool? = nil) {
        if popover.isShown { activate() }
        if savedReadOnly != nil, let viewer = viewers.first(where: { $0.connection == connection }) {
            show(viewer)
            return
        }
        let viewer = Viewer(connection, savedReadOnly: savedReadOnly) { [weak self] readOnly, link, password in
            guard let self else { return }
            do { _ = try links.save(link, readOnly: readOnly, password: password) }
            catch { NSAlert(error: error).runModal() }
            reload()
        }
        viewer.onClose = { [weak self, weak viewer] in self?.viewers.removeAll { $0 === viewer } }
        viewers.append(viewer)
    }
}

private struct ConnectionsPanel: View {
    @ObservedObject var menu: MenuBar
    @ObservedObject var host: Host

    var body: some View {
        Group {
            if menu.adding {
                NewConnection(menu: menu, adding: $menu.adding).padding(16)
            } else {
                VStack(spacing: 4) {
                    screenSharing
                    Divider().padding(.horizontal, 8)
                    HStack {
                        Text("Connections").font(.subheadline.bold()).foregroundStyle(.secondary)
                        Spacer()
                        Button("New Connection…", systemImage: "plus") { menu.adding = true }
                            .labelStyle(.iconOnly).help("New Connection")
                    }
                    .padding(.horizontal, 8).padding(.top, 4)
                    ViewThatFits(in: .vertical) {
                        connections.fixedSize(horizontal: false, vertical: true)
                        ScrollView { connections }.frame(height: 320)
                    }
                    .frame(maxHeight: 320)
                    Divider().padding(.horizontal, 8)
                    menuItem("Settings…") { menu.showSettings(.general) }.keyboardShortcut(",")
                    menuItem(menu.updateStatus ?? "Check for Updates…", action: menu.checkForUpdates)
                        .disabled(menu.updateStatus != nil)
                    menuItem("Restart", action: menu.restart).disabled(menu.updateStatus != nil)
                    menuItem("Quit Voxl") { NSApp.terminate(nil) }.keyboardShortcut("q")
                }
                .buttonStyle(.plain).padding(8)
            }
        }
        .frame(width: 336).fixedSize(horizontal: false, vertical: true)
    }

    private func menuItem(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).frame(maxWidth: .infinity, alignment: .leading).modifier(ItemHighlight())
        }
    }

    private var connections: some View {
        VStack(alignment: .leading, spacing: 0) {
            let active = Dictionary(grouping: menu.viewers, by: \.connection.address)
            let saved = Dictionary(grouping: menu.savedNames) { SavedLinks.details($0).address }
            let addresses = Set(active.keys).union(saved.keys).sorted { $0.localizedStandardCompare($1) == .orderedAscending }
            if addresses.isEmpty {
                Text("No connections").foregroundStyle(.secondary).padding(8)
            }
            ForEach(addresses, id: \.self) { address in
                if let viewers = active[address] {
                    ForEach(viewers, id: \.self) { viewer in
                        OutgoingRow(viewer: viewer) { menu.show(viewer) }
                    }
                } else {
                    ForEach(saved[address] ?? [], id: \.self) { name in
                        let readOnly = SavedLinks.details(name).readOnly
                        Toggle(isOn: Binding(get: { false }, set: { if $0 { menu.reconnect(name) } })) {
                            ComputerLabel(address: address, detail: readOnly ? "View Only" : "Remote Control")
                        }
                        .toggleStyle(.switch).modifier(ItemHighlight()).help("Connect to \(address)")
                        .contextMenu {
                            CopyLinkButton(title: "Copy Link") { try menu.links.load(name).link() }
                            Button("Forget Connection…", role: .destructive) { menu.forget(name) }
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var screenSharing: some View {
        HStack {
            MenuLabel(title: "Screen Sharing", detail: host.running && host.link == nil ? "Starting…" : nil,
                      icon: sharingSymbol, active: host.running)
            Toggle("Screen Sharing", isOn: Binding(get: { host.running }, set: { enabled in
                if enabled {
                    host.refreshNetworks()
                    host.start()
                    if !host.running { menu.showSettings(.sharing) }
                } else {
                    host.stop()
                }
            }))
            .toggleStyle(.switch).labelsHidden()
            .background(host.running ? Color.accentColor : .clear, in: Capsule())
        }
        .modifier(ItemHighlight())
        .contextMenu {
            if let link = host.link {
                CopyLinkButton(title: "Copy Link") { link.url(for: host.address) }
            }
            Button("Sharing Settings…", systemImage: "gearshape") { menu.showSettings(.sharing) }
            if !host.clients.isEmpty { Divider() }
            ForEach(host.clients.keys.sorted(), id: \.self) { id in
                if let address = host.clients[id] {
                    Button("Disconnect \(address)") { host.disconnect(id) }
                }
            }
        }
    }
}

private struct NewConnection: View {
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
                Text("Paste a private link, or enter a host and port to sign in with a password. The default port is 6901.").foregroundStyle(.secondary)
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

private struct OutgoingRow: View {
    @Bindable var viewer: Viewer
    let show: () -> Void

    var body: some View {
        HStack {
            Button(action: show) {
                ComputerLabel(address: viewer.connection.address, detail: viewer.status.rawValue,
                              connected: viewer.status == .connected)
            }
            .help("Show viewer")
            .contextMenu {
                CopyLinkButton(title: "Copy Link") { viewer.link }
                Picker("Quality", selection: $viewer.quality) {
                    ForEach(ViewerQuality.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                .pickerStyle(.menu)
                .disabled(viewer.status != .connected)
                Toggle("Send Keyboard Shortcuts", isOn: $viewer.sendShortcuts).disabled(viewer.readOnly)
                Toggle("Stretch in Full Screen", isOn: $viewer.stretchInFullScreen)
                Button("Toggle Full Screen") { show(); viewer.toggleFullScreen() }
            }
            Toggle("Connection to \(viewer.connection.address)", isOn: Binding(get: { true }, set: { if !$0 { viewer.close() } }))
                .toggleStyle(.switch).labelsHidden()
                .background(Color.accentColor, in: Capsule())
                .help("Disconnect \(viewer.connection.address)")
        }
        .modifier(ItemHighlight())
    }
}

private struct ComputerLabel: View {
    let address: String
    let detail: String
    var connected = false

    var body: some View {
        MenuLabel(title: address, detail: detail, icon: SavedLinks.device(for: address)?.icon ?? "globe", active: connected)
            .help(address)
    }
}

private struct MenuLabel: View {
    let title: String
    let detail: String?
    let icon: String
    let active: Bool

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: icon).font(.title3)
                .foregroundStyle(active ? Color.white : Color.primary)
                .frame(width: 30, height: 30)
                .background(active ? Color.accentColor : Color.secondary.opacity(0.2), in: Circle())
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                if let detail { Text(detail).font(.subheadline).foregroundStyle(.secondary) }
            }
            .lineLimit(1).truncationMode(.middle)
            Spacer(minLength: 0)
        }.contentShape(Rectangle())
    }
}

private struct ItemHighlight: ViewModifier {
    @ViewState private var hovered = false

    func body(content: Content) -> some View {
        content.padding(.horizontal, 8).padding(.vertical, 6)
            .contentShape(Rectangle())
            .background {
                if hovered { RoundedRectangle(cornerRadius: 10).fill(.quaternary) }
            }
            .onHover { hovered = $0 }
    }
}

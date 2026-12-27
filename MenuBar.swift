import SwiftUI

private let sharingSymbol = "rectangle.inset.filled.and.person.filled"

@MainActor
final class MenuBar: NSObject, ObservableObject {
    @Published var page: Page = .all
    @Published private(set) var savedNames: [String] = []
    @Published private(set) var viewers: [Viewer] = []
    private let links = SavedLinks()
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let popover = NSPopover()
    private weak var host: Host?
    private var openWindow: OpenWindowAction?
    private var openSettings: OpenSettingsAction?

    func update(host: Host, openWindow: OpenWindowAction, openSettings: OpenSettingsAction) {
        self.host = host
        self.openWindow = openWindow
        self.openSettings = openSettings
        guard let button = item.button else { return }
        let title = host.running ? "Voxl is sharing" : "Voxl"
        let icon = NSImage(systemSymbolName: sharingSymbol, accessibilityDescription: title)
        button.image = icon?.withSymbolConfiguration(host.running ? .init(hierarchicalColor: .systemIndigo) : .preferringHierarchical())
        button.toolTip = title
        button.target = self
        button.action = #selector(click)
        button.sendAction(on: [.leftMouseUp, .rightMouseUp])
    }

    @objc private func click() {
        guard let button = item.button, let host else { return }
        let event = NSApp.currentEvent
        if event?.type == .rightMouseUp || event?.modifierFlags.contains(.control) == true {
            popover.close()
            let options = NSMenu()
            if host.running {
                options.addItem(withTitle: "Stop Sharing", action: #selector(stop), keyEquivalent: "").target = self
            }
            options.addItem(withTitle: "Settings", action: #selector(settings), keyEquivalent: ",").target = self
            options.addItem(.separator())
            options.addItem(withTitle: "Quit", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q").target = NSApp
            options.popUp(positioning: nil, at: NSPoint(x: 0, y: button.bounds.minY), in: button)
        } else if popover.isShown {
            popover.close()
        } else {
            reload()
            popover.behavior = .transient
            let controller = NSHostingController(rootView: ConnectionsPanel(menu: self, host: host))
            controller.sizingOptions = [.preferredContentSize, .intrinsicContentSize]
            popover.contentViewController = controller
            popover.contentSize = controller.view.fittingSize
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        }
    }

    private func activate() {
        popover.close()
        NSApp.unhide(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func open() {
        activate()
        openWindow?(id: "voxl")
    }

    @objc private func settings() {
        activate()
        openSettings?()
    }

    @objc private func stop() { host?.stop() }

    func reload() {
        do { savedNames = try links.names() }
        catch { NSAlert(error: error).runModal() }
    }

    func forget(_ name: String) {
        do {
            try links.forget(name)
            savedNames.removeAll { $0 == name }
        } catch { NSAlert(error: error).runModal() }
    }

    func reconnect(_ name: String) {
        activate()
        do { connect(try links.load(name), save: false) }
        catch { NSAlert(error: error).runModal() }
    }

    func show(_ viewer: Viewer) {
        activate()
        viewer.show()
    }

    func connect(_ connection: Connection, save: Bool = true) {
        if !save, let viewer = viewers.first(where: { $0.connection == connection }) {
            show(viewer)
            return
        }
        let viewer = Viewer(connection) { [weak self] readOnly, address in
            guard let self, save else { return }
            do {
                _ = try links.save(address, readOnly: readOnly)
                reload()
            } catch { NSAlert(error: error).runModal() }
        }
        viewer.onClose = { [weak self, weak viewer] in self?.viewers.removeAll { $0 === viewer } }
        viewers.append(viewer)
    }
}

private struct ConnectionsPanel: View {
    @ObservedObject var menu: MenuBar
    @ObservedObject var host: Host

    var body: some View {
        ViewThatFits(in: .vertical) {
            rows.fixedSize(horizontal: false, vertical: true)
            ScrollView { rows }.frame(height: 400)
        }
        .frame(maxHeight: 400)
        .tint(.indigo)
        .buttonStyle(.plain).padding(10).frame(width: 336).fixedSize(horizontal: false, vertical: true)
    }

    private var rows: some View {
        VStack(alignment: .leading, spacing: 6) {
            screenSharing
            if !menu.viewers.isEmpty || !menu.savedNames.isEmpty {
                heading("Connections")
            }
            ForEach(menu.viewers, id: \.self) { viewer in
                OutgoingRow(viewer: viewer) { menu.show(viewer) }
            }
            ForEach(menu.savedNames, id: \.self) { name in
                let (address, readOnly) = SavedLinks.details(name)
                if !menu.viewers.contains(where: { $0.connection.address == address }) {
                    Toggle(isOn: Binding(get: { false }, set: { if $0 { menu.reconnect(name) } })) {
                        HStack {
                            ComputerLabel(address: address, iconSize: 36, menuDetail: readOnly ? "View Only" : "Remote Control")
                            Spacer()
                        }.contentShape(Rectangle())
                    }
                    .toggleStyle(.switch).padding(8).help("Connect to \(address)")
                }
            }
        }
    }

    private func heading(_ title: String) -> some View {
        Text(title).font(.subheadline.bold()).foregroundStyle(.secondary).padding(.horizontal, 8).padding(.top, 4)
    }

    private func openSharingSettings() {
        menu.page = .sharing
        menu.open()
    }

    private var screenSharing: some View {
        HStack {
            let status = host.fingerprint != nil ? "On" : host.running ? "Starting…" : "Off"
            summary("Screen Sharing", detail: status, active: host.running)
                .contextMenu {
                    ForEach(host.clients.keys.sorted(), id: \.self) { id in
                        if let address = host.clients[id] {
                            Button("Disconnect \(address)") { host.disconnect(id) }
                        }
                    }
                }
            Button(action: openSharingSettings) { gear }
                .accessibilityLabel("Sharing Settings").help("Sharing Settings")
            Toggle("Screen Sharing", isOn: Binding(get: { host.running }, set: { enabled in
                if enabled {
                    host.refreshNetworks()
                    host.start()
                    if !host.running { openSharingSettings() }
                } else {
                    host.stop()
                }
            }))
            .toggleStyle(.switch).labelsHidden()
            .background(host.running ? Color.indigo : .clear, in: Capsule())
        }
        .padding(8).background(.quaternary, in: RoundedRectangle(cornerRadius: 18))
    }
}

private struct OutgoingRow: View {
    @Bindable var viewer: Viewer
    let show: () -> Void

    var body: some View {
        HStack {
            Button(action: show) {
                HStack {
                    ComputerLabel(address: viewer.connection.address, iconSize: 36,
                                  connected: viewer.status == .connected, menuDetail: viewer.status.rawValue)
                    Spacer()
                }.contentShape(Rectangle())
            }.help("Show viewer")
            .contextMenu {
                Toggle("Send Keyboard Shortcuts", isOn: $viewer.sendShortcuts).disabled(viewer.readOnly)
                Button("Toggle Full Screen") { show(); viewer.toggleFullScreen() }
            }
            Toggle("Connection to \(viewer.connection.address)", isOn: Binding(get: { true }, set: { if !$0 { viewer.close() } }))
                .toggleStyle(.switch).labelsHidden()
                .background(.indigo, in: Capsule())
                .help("Disconnect \(viewer.connection.address)")
        }
        .padding(8).background(.quaternary, in: RoundedRectangle(cornerRadius: 18))
    }
}

private func summary(_ title: String, detail: String, active: Bool) -> some View {
    HStack(spacing: 10) {
        Image(systemName: sharingSymbol).font(.title).symbolRenderingMode(.hierarchical)
            .foregroundStyle(active ? Color.indigo : Color.secondary).accessibilityHidden(true)
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.headline)
            Text(detail).font(.subheadline).foregroundStyle(.secondary)
        }
        .lineLimit(1).truncationMode(.middle)
        Spacer(minLength: 0)
    }.contentShape(Rectangle())
}

private var gear: some View {
    Image(systemName: "gearshape").font(.title3).frame(width: 36, height: 36).background(.quaternary, in: Circle())
}

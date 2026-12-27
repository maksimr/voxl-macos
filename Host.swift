import AppKit
import Network
import ServiceManagement
import SystemConfiguration

@MainActor
final class Host: NSObject, NSApplicationDelegate, ObservableObject {
    @Published var address = "" { didSet { if address != oldValue { accessChanged() } } }
    @Published var control = true { didSet { if control != oldValue { accessChanged() } } }
    @Published var requiresPassword = true { didSet { saveLoginSettings() } }
    @Published private(set) var hasPassword = false
    @Published var highQualityRetina = true { didSet { saveLoginSettings() } }
    @Published var shareAtLogin = false { didSet { saveLoginSettings() } }
    @Published private(set) var networks: [String] = []
    @Published private(set) var running = false
    @Published private(set) var fingerprint: String?
    @Published private(set) var magicDNSName: String?
    @Published private(set) var message = ""
    @Published private(set) var clients: [UInt64: String] = [:]
    private var server: Process?

    override init() {
        let defaults = UserDefaults.standard
        let login = defaults.dictionary(forKey: "loginSharing")
        if let settings = login ?? defaults.dictionary(forKey: "lastSharing"),
           let ip = settings["address"] as? String, !ip.isEmpty,
           let allowControl = settings["control"] as? Bool {
            address = ip
            control = allowControl
            requiresPassword = settings["requiresPassword"] as? Bool ?? true
            highQualityRetina = settings["highQualityRetina"] as? Bool ?? true
            shareAtLogin = login != nil
        }
        super.init()
        hasPassword = !address.isEmpty && password.isSet
    }

    private var password: HostPassword { HostPassword(address: address, control: control) }

    private func accessChanged() {
        // Never carry password-free access over to another network or control mode.
        requiresPassword = true
        hasPassword = password.isSet
    }

    func setPassword(_ value: String) throws {
        try password.save(value)
        hasPassword = true
    }

    private func saveLoginSettings() {
        let settings: [String: Any] = ["address": address, "control": control,
                                       "requiresPassword": requiresPassword, "highQualityRetina": highQualityRetina]
        UserDefaults.standard.set(settings, forKey: "lastSharing")
        UserDefaults.standard.set(shareAtLogin ? settings : nil, forKey: "loginSharing")
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        guard Self.isLoginLaunch(NSAppleEventManager.shared().currentAppleEvent) else { return }
        NSApp.hide(nil)
        NSApp.setActivationPolicy(.accessory)

        guard shareAtLogin, SMAppService.mainApp.status == .enabled else { return }
        refreshNetworks()
        start()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationWillUnhide(_ notification: Notification) {
        if NSApp.activationPolicy() == .accessory { NSApp.setActivationPolicy(.regular) }
    }

    static func isLoginLaunch(_ event: NSAppleEventDescriptor?) -> Bool {
        event?.eventID == kAEOpenApplication &&
            event?.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem
    }

    func refreshNetworks() {
        guard !running else { return }
        networks = Self.addresses()
        if address.isEmpty { address = networks.first ?? "" }
    }

    private static func addresses() -> [String] {
        var first: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&first) == 0 else { return ["127.0.0.1"] }
        defer { freeifaddrs(first) }
        var result: [String] = []
        var current = first
        while let item = current?.pointee {
            current = item.ifa_next
            guard let addr = item.ifa_addr, addr.pointee.sa_family == AF_INET,
                  item.ifa_flags & UInt32(IFF_UP) != 0, item.ifa_flags & UInt32(IFF_LOOPBACK) == 0 else { continue }
            var ip = [CChar](repeating: 0, count: Int(INET_ADDRSTRLEN))
            if getnameinfo(addr, socklen_t(addr.pointee.sa_len), &ip, socklen_t(ip.count), nil, 0, NI_NUMERICHOST) == 0 {
                result.append(String(cString: ip))
            }
        }
        return result + ["127.0.0.1"]
    }

    nonisolated static func magicDNSNames(for address: String) -> [String] {
        // Only trust reverse DNS on the service using Tailscale's MagicDNS resolver.
        guard let store = SCDynamicStoreCreate(nil, "Voxl" as CFString, nil, nil),
              let services = SCDynamicStoreCopyMultiple(store, nil, ["State:/Network/Service/.*/IPv4"] as CFArray) as? [String: [String: Any]],
              let key = services.first(where: { ($0.value["Addresses"] as? [String])?.contains(address) == true })?.key,
              let dns = SCDynamicStoreCopyValue(store, (key.dropLast(4) + "DNS") as CFString) as? [String: Any],
              let servers = dns["ServerAddresses"] as? [String], servers.contains("100.100.100.100"),
              let name = Foundation.Host(address: address).name else { return [] }
        return allowedNames(name)
    }

    nonisolated static func allowedNames(_ name: String) -> [String] {
        // --allowed-hosts treats commas, leading dots and wildcards specially.
        let full = name.hasSuffix(".") ? String(name.dropLast()) : name
        guard full.utf8.count <= 253,
              full.wholeMatch(of: #/[a-zA-Z0-9-]+(?:.[a-zA-Z0-9-]+)+/#) != nil,
              inet_addr(full) == INADDR_NONE else { return [] }
        return [String(full.prefix { $0 != "." }), full]
    }

    func configureLogin(_ process: Process) throws {
        if requiresPassword {
            process.environment?["VOXL_PASSWORD"] = try password.load()
        } else {
            process.arguments?.append("--enable-basic-auth=false")
        }
    }

    var qualityArguments: [String] {
        guard highQualityRetina else { return [] }
        return ["--max-capture-pixels=8294400", "--min-kbps=24000", "--max-kbps=80000",
                "--crf=16", "--paintover-crf=10", "--framerate=60", "--virtual-retina=true"]
    }

    func start() {
        guard server == nil, !address.isEmpty else { return }
        guard networks.contains(address) else {
            message = "Sharing didn’t start. The saved address is unavailable."
            return
        }
        let address = self.address
        let readOnly = !control
        guard !requiresPassword || hasPassword else {
            message = "Set a password before sharing."
            return
        }
        guard CGPreflightScreenCaptureAccess() || CGRequestScreenCaptureAccess() else {
            message = "Allow Voxl in System Settings → Privacy & Security → Screen & System Audio Recording, then reopen Voxl."
            return
        }
        let directory = URL.applicationSupportDirectory.appending(path: "Voxl/\(address)")
        let process = Process()
        process.executableURL = Bundle.main.bundleURL.appending(path: "Contents/Helpers/voxl-host")
        process.arguments = ["--addr=\(address)", "--port=6901", "--tls", "--read-only=\(readOnly)",
                             "--file-transfers=none", "--enable-clipboard=false"] + qualityArguments
        process.environment = ["VOXL_TLS_DIR": directory.path, "HOME": NSHomeDirectory(), "RUST_LOG": "info"]
        do {
            try configureLogin(process)
        } catch {
            message = "Sharing didn’t start. Couldn’t read the password from Keychain: \(error.localizedDescription)"
            return
        }
        process.standardInput = Pipe()
        let log = Pipe()
        process.standardError = log
        server = process
        running = true
        message = "Starting screen sharing…"
        Task {
            let names = await Task.detached { Self.magicDNSNames(for: address) }.value
            guard server === process else { return }
            if let short = names.first {
                process.arguments?.append("--allowed-hosts=\(names.joined(separator: ","))")
                magicDNSName = short
            }
            do {
                try process.run()
            } catch {
                stop()
                message = error.localizedDescription
                return
            }
            var failure = "Sharing ended. Check Screen Recording permission and make sure the display is awake."
            var needsAccess = false
            do {
                for try await line in log.fileHandleForReading.bytes.lines {
                    guard server === process else { return }
                    if line.hasPrefix("voxl-client ") { updateClient(line); continue }
                    if line.contains("Address already in use") { failure = "Port 6901 is in use. Stop the other server and try again." }
                    if line.contains("Accessibility permission is missing") { needsAccess = true }
                    if line.contains("Screen Recording permission is missing") {
                        stop()
                        message = "Grant Screen Recording permission in System Settings, then reopen Voxl."
                        return
                    }
                    if line.contains("listening on https://\(address):6901") {
                        fingerprint = try Connection.fingerprint(pem: directory.appending(path: "voxl-tls.pem"))
                        message = needsAccess && !readOnly ? "Allow Voxl in Privacy & Security → Accessibility for remote control." : ""
                    }
                }
            } catch {
                failure = error.localizedDescription
            }
            guard server === process else { return }
            stop()
            message = failure
        }
    }

    func updateClient(_ line: String) {
        let fields = line.split(separator: " ")
        guard fields.count == 3, fields[0] == "voxl-client", let id = UInt64(fields[1]) else { return }
        let peer = String(fields[2])
        if peer == "-" { clients[id] = nil }
        else if IPv4Address(peer) != nil { clients[id] = peer }
    }

    func disconnect(_ id: UInt64) {
        guard clients[id] != nil, let pipe = server?.standardInput as? Pipe else { return }
        do { try pipe.fileHandleForWriting.write(contentsOf: Data("\(id)\n".utf8)) }
        catch { NSAlert(error: error).runModal() }
    }

    func stop() {
        if let server, server.isRunning { server.terminate() }
        server = nil
        clients.removeAll()
        running = false
        fingerprint = nil
        magicDNSName = nil
        message = ""
    }
}

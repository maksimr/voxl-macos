import AppKit
import Network
import SystemConfiguration

@MainActor
final class Host: NSObject, NSApplicationDelegate, ObservableObject {
    @Published var address = "" { didSet { accessChanged() } }
    @Published var control = true { didSet { accessChanged() } }
    @Published private(set) var hasPassword = false
    @Published var highQualityRetina = true { didSet { saveSharingSettings() } }
    @Published var shareOnLaunch = false { didSet { saveSharingSettings() } }
    @Published private(set) var networks: [String] = []
    @Published private(set) var running = false
    @Published private(set) var link: SharingLink?
    @Published private(set) var magicDNSName: String?
    @Published private(set) var message = ""
    @Published private(set) var clients: [UInt64: String] = [:] {
        didSet {
            guard clients.isEmpty != oldValue.isEmpty else { return }
            if clients.isEmpty {
                if let activity = displayActivity { ProcessInfo.processInfo.endActivity(activity) }
                displayActivity = nil
            } else {
                displayActivity = ProcessInfo.processInfo.beginActivity(options: .idleDisplaySleepDisabled, reason: "Voxl screen sharing")
            }
        }
    }
    private(set) var displayActivity: NSObjectProtocol?
    var openSettings: (() -> Void)?
    private var server: Process?

    override init() {
        let defaults = UserDefaults.standard
        if let settings = defaults.dictionary(forKey: "lastSharing") ?? defaults.dictionary(forKey: "loginSharing"),
           let ip = settings["address"] as? String, !ip.isEmpty,
           let allowControl = settings["control"] as? Bool {
            address = ip
            control = allowControl
            highQualityRetina = settings["highQualityRetina"] as? Bool ?? true
            shareOnLaunch = settings["shareOnLaunch"] as? Bool ?? false
        }
        super.init()
        hasPassword = !address.isEmpty && password.isSet
    }

    private var password: HostPassword { HostPassword(address: address, control: control) }

    private func accessChanged() {
        hasPassword = !address.isEmpty && password.isSet
        saveSharingSettings()
    }

    func setPassword(_ value: String?) throws {
        guard !running, !address.isEmpty else { return }
        if let value { try password.save(value) }
        else { try password.revoke() }
        hasPassword = value != nil
    }

    private var hostToken: HostToken { HostToken(address: address, control: control) }

    func revokeLink() {
        guard !running, !address.isEmpty else { return }
        do {
            try hostToken.revoke()
            message = "Link revoked. Start sharing to copy a new link."
        } catch {
            message = "Couldn’t revoke the link: \(error.localizedDescription)"
        }
    }

    private func saveSharingSettings() {
        let settings: [String: Any] = ["address": address, "control": control, "shareOnLaunch": shareOnLaunch,
                                       "highQualityRetina": highQualityRetina]
        UserDefaults.standard.set(settings, forKey: "lastSharing")
        UserDefaults.standard.removeObject(forKey: "loginSharing")
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        guard shareOnLaunch else { return }
        refreshNetworks()
        start()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        openSettings?()
        return false
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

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
              full.wholeMatch(of: #/[a-zA-Z0-9-]+(?:[.][a-zA-Z0-9-]+)+/#) != nil,
              inet_addr(full) == INADDR_NONE else { return [] }
        return [String(full.prefix { $0 != "." }), full]
    }

    var clipboardArgument: String {
        control ? "--enable-clipboard=in" : "--enable-clipboard=false"
    }

    var qualityArguments: [String] {
        guard highQualityRetina else { return [] }
        return ["--max-capture-pixels=8294400", "--min-kbps=24000", "--max-kbps=80000",
                "--crf=16", "--paintover-crf=10", "--framerate=60"]
    }

    func start() {
        guard server == nil, !address.isEmpty else { return }
        guard networks.contains(address) else {
            message = "Sharing didn’t start. The saved address is unavailable."
            return
        }
        let address = self.address
        let readOnly = !control
        guard CGPreflightScreenCaptureAccess() || CGRequestScreenCaptureAccess() else {
            message = "Allow Voxl in System Settings → Privacy & Security → Screen & System Audio Recording, then reopen Voxl."
            return
        }
        let directory = URL.applicationSupportDirectory.appending(path: "Voxl/\(address)")
        let process = Process()
        process.executableURL = Bundle.main.bundleURL.appending(path: "Contents/Helpers/voxl-host")
        process.arguments = ["--addr=\(address)", "--port=6901", "--tls", "--read-only=\(readOnly)",
                             "--file-transfers=none", clipboardArgument] + qualityArguments
        let token: String
        do {
            token = try hostToken.loadOrCreate()
        } catch {
            message = "Sharing didn’t start. Couldn’t access the private link: \(error.localizedDescription)"
            return
        }
        let login: Data
        do {
            let secret = try password.load()
            hasPassword = secret != nil
            login = try JSONEncoder().encode([token, secret ?? ""]) + Data([0x0a])
        } catch {
            message = "Sharing didn’t start. Couldn’t read the sharing password from Keychain: \(error.localizedDescription)"
            return
        }
        process.environment = ["VOXL_TLS_DIR": directory.path, "HOME": NSHomeDirectory(), "RUST_LOG": "info"]
        let input = Pipe()
        process.standardInput = input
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
                try input.fileHandleForWriting.write(contentsOf: login)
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
                        let fingerprint = try Connection.fingerprint(pem: directory.appending(path: "voxl-tls.pem"))
                        link = SharingLink(token: token, fingerprint: fingerprint)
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
        link = nil
        magicDNSName = nil
        message = ""
    }
}

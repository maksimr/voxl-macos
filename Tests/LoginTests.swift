import AppKit

@main
struct LoginTests {
    @MainActor static func main() throws {
        // Run as a standalone test executable, never inside Voxl's preferences domain.
        precondition(Bundle.main.bundleIdentifier == nil)
        let defaults = UserDefaults.standard
        defaults.removeObject(forKey: "loginSharing")
        defaults.removeObject(forKey: "lastSharing")
        defer {
            defaults.removeObject(forKey: "loginSharing")
            defaults.removeObject(forKey: "lastSharing")
        }
        let launch = Notification(name: NSApplication.didFinishLaunchingNotification)
        assert(!Host().shareOnLaunch)
        assert(Host().highQualityRetina)
        assert(Host.magicDNSNames(for: "127.0.0.1").isEmpty)
        assert(Host.allowedNames("mac-mini.tailnet.ts.net.") == ["mac-mini", "mac-mini.tailnet.ts.net"])
        for invalid in ["100.64.0.2", ".ts.net", "*.ts.net", "mac-mini,*.ts.net", "mac-mini..ts.net"] {
            assert(Host.allowedNames(invalid).isEmpty)
        }
        defaults.set(["address": "127.0.0.1", "control": true], forKey: "loginSharing")
        let host = Host()
        assert(host.address == "127.0.0.1" && !host.shareOnLaunch)
        host.updateClient("voxl-client 1 100.64.0.1")
        host.updateClient("voxl-client 2 100.64.0.1")
        host.updateClient("voxl-client 3 invalid")
        host.updateClient("voxl-client 1 -")
        assert(host.clients == [2: "100.64.0.1"])
        host.stop()
        assert(host.clients.isEmpty)
        assert(host.requiresPassword)
        assert(host.qualityArguments == ["--max-capture-pixels=8294400", "--min-kbps=24000", "--max-kbps=80000",
                                         "--crf=16", "--paintover-crf=10", "--framerate=60", "--virtual-retina=true"])
        host.highQualityRetina = false
        host.shareOnLaunch = true
        host.control = false
        host.requiresPassword = false
        assert(defaults.object(forKey: "loginSharing") == nil)
        let restored = Host()
        restored.refreshNetworks()
        assert(restored.shareOnLaunch)
        assert(restored.address == "127.0.0.1" && !restored.control)
        assert(restored.qualityArguments.isEmpty && !restored.requiresPassword)
        let open = Process()
        open.arguments = []
        open.environment = [:]
        try restored.configureLogin(open)
        assert(open.arguments == ["--enable-basic-auth=false"] && open.environment?.isEmpty == true)
        restored.address = UUID().uuidString
        assert(restored.requiresPassword && !restored.hasPassword)
        let protected = Process()
        protected.arguments = []
        protected.environment = [:]
        assert((try? restored.configureLogin(protected)) == nil && protected.arguments == [])
        let password = HostPassword(address: restored.address, control: false)
        defer { try? password.revoke() }
        try restored.setPassword("test password")
        try restored.configureLogin(protected)
        assert(protected.arguments == [] && protected.environment?["VOXL_PASSWORD"] == "test password")
        restored.requiresPassword = false
        restored.control = true
        assert(restored.requiresPassword && !restored.hasPassword)
        restored.control = false
        assert(restored.hasPassword)
        restored.address = "unavailable"
        let automatic = Host()
        automatic.applicationDidFinishLaunching(launch)
        assert(automatic.address == "unavailable" && !automatic.running && !automatic.message.isEmpty)
        restored.highQualityRetina = true
        restored.shareOnLaunch = false
        let manual = Host()
        var settingsRequests = 0
        manual.openSettings = { settingsRequests += 1 }
        manual.applicationDidFinishLaunching(launch)
        assert(settingsRequests == 0)
        assert(!manual.applicationShouldHandleReopen(.shared, hasVisibleWindows: false))
        assert(settingsRequests == 1)
        assert(!manual.applicationShouldHandleReopen(.shared, hasVisibleWindows: true))
        assert(settingsRequests == 2)
        assert(!manual.shareOnLaunch && !manual.running && manual.message.isEmpty)
        assert(manual.address == restored.address && !manual.control && manual.highQualityRetina)
    }
}

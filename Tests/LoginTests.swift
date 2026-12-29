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
        assert(Host.magicDNSName(for: "127.0.0.1") == nil)
        assert(Host.shortName("mac-mini.tailnet.ts.net.") == "mac-mini")
        for invalid in ["100.64.0.2", ".ts.net", "*.ts.net", "mac-mini,*.ts.net", "mac-mini..ts.net", "mini@host.test", "mini?host.test"] {
            assert(Host.shortName(invalid) == nil)
        }
        defaults.set(["address": "127.0.0.1", "control": true], forKey: "loginSharing")
        let host = Host()
        assert(host.address == "127.0.0.1" && !host.shareOnLaunch)
        assert(host.clipboardArgument == "--enable-clipboard=in")
        assert(host.displayActivity == nil)
        host.updateClient("voxl-client 1 100.64.0.1")
        let activity = host.displayActivity
        assert(activity != nil)
        host.updateClient("voxl-client 2 100.64.0.1")
        host.updateClient("voxl-client 3 invalid")
        host.updateClient("voxl-client 1 -")
        assert(host.clients == [2: "100.64.0.1"] && host.displayActivity === activity)
        host.updateClient("voxl-client 2 -")
        assert(host.displayActivity == nil)
        host.updateClient("voxl-client 3 100.64.0.1")
        host.stop()
        assert(host.clients.isEmpty && host.displayActivity == nil)
        assert(host.qualityArgument == "--default-quality=retina")
        host.highQualityRetina = false
        host.shareOnLaunch = true
        host.control = false
        assert(defaults.object(forKey: "loginSharing") == nil)
        let restored = Host()
        restored.refreshNetworks()
        assert(restored.shareOnLaunch)
        assert(restored.address == "127.0.0.1" && !restored.control)
        assert(restored.clipboardArgument == "--enable-clipboard=false")
        assert(restored.qualityArgument == "--default-quality=standard" && restored.link == nil)
        restored.address = UUID().uuidString
        let view = HostToken(address: restored.address, control: false)
        let password = HostPassword(address: restored.address, control: false)
        defer { try? view.revoke(); try? password.revoke() }
        let first = try view.loadOrCreate()
        try restored.setPassword("test password")
        assert(restored.hasPassword && Host().hasPassword)
        restored.control = true
        assert(!restored.hasPassword)
        restored.control = false
        assert(restored.hasPassword && (try? view.loadOrCreate()) == first)
        restored.revokeLink()
        let next = try view.loadOrCreate()
        assert(first != next && (try? password.load()) == "test password")
        try restored.setPassword(nil)
        assert(!restored.hasPassword && (try? view.loadOrCreate()) == next)
        restored.address = "192.0.2.1"
        let automatic = Host()
        automatic.refreshNetworks()
        assert(automatic.shareOnLaunch && automatic.address == "192.0.2.1")
        assert(!automatic.networks.contains(automatic.address))
        assert(automatic.startArguments?.contains("--addr=0.0.0.0") == true)
        assert(automatic.startArguments?.contains("--allowed-hosts=*") == true)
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

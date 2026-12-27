import Foundation

@main
struct SavedLinksTests {
    static func main() throws {
        let store = SavedLinks(service: "local.voxl.test." + UUID().uuidString)
        defer { for name in (try? store.names()) ?? [] { try? store.forget(name) } }
        let pin = String(repeating: "a", count: 64)
        let link = "https://example.test:6901/?token=first#sha256=\(pin)"
        let control = try store.save(link, readOnly: false)
        let view = try store.save(link.replacingOccurrences(of: "first", with: "second"), readOnly: true)
        let other = try store.save("other.test:6901", readOnly: false)
        let restored = SavedLinks(service: store.service)
        let names = try restored.names()
        assert(names.count == 3 && Set(names) == [control, view, other])
        assert(control == "example.test:6901 · Remote control")
        assert(SavedLinks.details(control) == ("example.test:6901", false))
        assert(SavedLinks.details(view) == ("example.test:6901", true))
        assert(SavedLinks.device(for: "Maksims-Mac-Mini.local.:6901")?.name == "Mac mini")
        assert(SavedLinks.device(for: "macbook-pro:6901")?.name == "MacBook Pro")
        assert(SavedLinks.device(for: "macbookair2.local:6901")?.name == "MacBook Air")
        assert(SavedLinks.device(for: "work-MacStudio-2.local:6901")?.name == "Mac Studio")
        assert(SavedLinks.device(for: "laptop.local:6901")?.name == "Laptop")
        for (host, icon) in [("mac-mini", "macmini"), ("mac-studio", "macstudio"), ("macbook-air", "macbook"),
                             ("desktop", "desktopcomputer"), ("server", "server.rack"), ("cloud", "cloud")] {
            assert(SavedLinks.device(for: "\(host).local:6901")?.icon == icon)
        }
        assert(SavedLinks.device(for: "192.168.1.3:6901") == nil)
        assert(SavedLinks.device(for: "office.mac-mini.example:6901") == nil)
        assert(SavedLinks.device(for: "macproduction.local:6901") == nil)
        let original = try restored.load(control)
        assert(original.pin == pin && original.url.query == "token=first")
        let updated = try restored.save(link.replacingOccurrences(of: "first", with: "new"), readOnly: false)
        let replacement = try store.load(control)
        assert(updated == control && replacement.url.query == "token=new")
        try store.forget(control)
        let remaining = try restored.names()
        let unchanged = try restored.load(view)
        assert(Set(remaining) == [view, other] && unchanged.url.query == "token=second")
        assert((try? restored.load(control)) == nil)
    }
}

import Foundation

@main
struct SavedLinksTests {
    static func main() throws {
        let directory = URL.temporaryDirectory.appending(path: UUID().uuidString)
        let store = SavedLinks(directory: directory)
        defer { try? FileManager.default.removeItem(at: directory) }
        let empty = try store.names()
        assert(empty.isEmpty)
        let pin = String(repeating: "a", count: 64)
        let link = "https://example.test:6901/?token=first#sha256=\(pin)"
        let control = try store.save(link, readOnly: false)
        let view = try store.save(link.replacingOccurrences(of: "first", with: "second"), readOnly: true)
        let other = try store.save("other.test:6901", readOnly: false)
        let file = directory.appending(path: "links.json")
        let folderAttributes = try FileManager.default.attributesOfItem(atPath: directory.path)
        let fileAttributes = try FileManager.default.attributesOfItem(atPath: file.path)
        assert(folderAttributes[.posixPermissions] as? Int == 0o700)
        assert(fileAttributes[.posixPermissions] as? Int == 0o600)
        let restored = SavedLinks(directory: directory)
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
        try store.forget(control)
        let host = UUID().uuidString.lowercased()
        let address = "https://\(host):6901#sha256=\(pin)"
        let connection = Connection(address)!
        let item = connection.viewerPassword(readOnly: true)!
        let otherMode = connection.viewerPassword(readOnly: false)!
        defer { try? item.revoke(); try? otherMode.revoke() }
        let password = "viewer secret \(UUID())"
        let name = try store.save(address, readOnly: true, password: password)
        let savedPassword = try restored.load(name).viewerPassword(readOnly: true)?.load()
        assert(savedPassword == password && !otherMode.isSet)
        let json = try String(contentsOf: file, encoding: .utf8)
        assert(!json.contains(password))
        assert(Connection(link)!.viewerPassword(readOnly: true) == nil)
        assert(Connection("http://localhost:6901")!.viewerPassword(readOnly: true) == nil)
        assert(Connection("https://\(host):6902#sha256=\(pin)")!.viewerPassword(readOnly: true) != item)
        assert(Connection(address.replacingOccurrences(of: pin, with: String(repeating: "b", count: 64)))!
            .viewerPassword(readOnly: true) != item)
        _ = try store.save(address, readOnly: true, password: "replacement")
        assert((try? item.load()) == "replacement")
        _ = try store.save(address, readOnly: true, password: nil)
        assert(!item.isSet)
        _ = try store.save(address, readOnly: true, password: password)
        _ = try store.save(address, readOnly: false, password: password)
        try restored.forget(name)
        assert(!item.isSet && otherMode.isSet)
        _ = try store.save("https://\(host):6901/?token=private#sha256=\(pin)", readOnly: false)
        assert(!otherMode.isSet)

        try Data([0]).write(to: file)
        assert((try? store.save(link, readOnly: false)) == nil)
        let corrupt = try Data(contentsOf: file)
        assert(corrupt == Data([0]))
    }
}

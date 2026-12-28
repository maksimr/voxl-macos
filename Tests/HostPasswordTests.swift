import Foundation

@main
struct HostPasswordTests {
    static func main() throws {
        let address = "test-" + UUID().uuidString
        let view = HostPassword(address: address, control: false)
        let control = HostPassword(address: address, control: true)
        let other = HostPassword(address: address + "-other", control: false)
        defer { try? view.revoke() }
        assert(!view.isSet && (try? view.load()) == nil)
        for invalid in ["", "short", "            ", "abc\0defghijkl", String(repeating: "a", count: 1025)] {
            assert((try? view.save(invalid)) == nil && !view.isSet)
        }
        let password = " a : &?+#🔐 xyz "
        try view.save(password)
        let restored = try HostPassword(address: address, control: false).load()
        assert(view.isSet && restored == password && !control.isSet && !other.isSet)
        try view.save("replacement password")
        let updated = try view.load()
        assert(updated == "replacement password")
        try view.revoke()
        let removed = try view.load()
        assert(!view.isSet && removed == nil)
    }
}

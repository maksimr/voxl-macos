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
        for invalid in ["", "   ", "abc\0def"] {
            assert((try? view.save(invalid)) == nil && !view.isSet)
        }
        let password = " a : &?+#🔐 "
        try view.save(password)
        let restored = try HostPassword(address: address, control: false).load()
        assert(view.isSet && restored == password && !control.isSet && !other.isSet)
        try view.save("replacement")
        let updated = try view.load()
        assert(updated == "replacement")
    }
}

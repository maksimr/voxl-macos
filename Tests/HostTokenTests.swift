import Foundation

@main
struct HostTokenTests {
    static func main() throws {
        let address = "test-" + UUID().uuidString
        let view = HostToken(address: address, control: false)
        let control = HostToken(address: address, control: true)
        let other = HostToken(address: address + "-other", control: false)
        defer {
            try? view.revoke()
            try? control.revoke()
            try? other.revoke()
        }
        let token = try view.loadOrCreate()
        let attributes = try FileManager.default.attributesOfItem(atPath: view.file.path)
        assert(attributes[.posixPermissions] as? Int == 0o600)
        let restored = try HostToken(address: address, control: false).loadOrCreate()
        let controlToken = try control.loadOrCreate()
        let otherToken = try other.loadOrCreate()
        assert(token.count == 64 && token.allSatisfy(\.isHexDigit))
        assert(token == restored && token != controlToken && token != otherToken)
        try view.revoke()
        try view.revoke()
        let replacement = try view.loadOrCreate()
        let unchanged = try control.loadOrCreate()
        assert(replacement != token && unchanged == controlToken)
        try Data([0]).write(to: view.file)
        do {
            _ = try view.loadOrCreate()
            assertionFailure("Accepted a truncated token")
        } catch CocoaError.fileReadCorruptFile {}
    }
}

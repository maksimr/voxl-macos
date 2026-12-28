import Foundation

@main
struct ConnectionTests {
    static func main() throws {
        let pem = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: pem) }
        try "-----BEGIN CERTIFICATE-----\nYWJj\n-----END CERTIFICATE-----\nprivate key".write(to: pem, atomically: true, encoding: .utf8)
        let hash = try Connection.fingerprint(pem: pem)
        let link = SharingLink(token: "abc123", fingerprint: hash)
        let connection = Connection(link.url(for: "192.168.1.3"))
        assert(connection?.url.absoluteString == "https://192.168.1.3:6901/?token=abc123")
        assert(Connection(link.url(for: "mac-mini"))?.url.absoluteString == "https://mac-mini:6901/?token=abc123")
        assert(connection?.pin == "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
        assert(connection?.viewerURL(quality: .host) == connection?.url)
        assert(connection?.viewerURL(quality: .standard).query == "token=abc123&quality=standard")
        assert(Connection("mac-mini")?.viewerURL(quality: .retina).query == "quality=retina")
        assert(Connection("https://host/?quality=retina&token=abc")?.viewerURL(quality: .standard).query == "token=abc&quality=standard")
        assert(connection?.link() == link.url(for: "192.168.1.3"))
        assert(Connection("mac-mini")?.link() == "https://mac-mini:6901")
        assert(Connection("mac-mini")?.link(trustedPin: hash) == "https://mac-mini:6901#sha256=\(hash)")
        assert(Connection(" server.local ")?.url.absoluteString == "https://server.local:6901")
        assert(Connection("server.local:8080")?.url.port == 8080)
        assert(Connection("http://localhost:6901/?token=abc") != nil)
        for invalid in ["", "file:///etc/hosts", "http://remote:6901", "http://100.64.0.2:6901", "https://host:70000", "https://user@host", "https://host/#sha256=oops"] {
            assert(Connection(invalid) == nil, invalid)
        }
    }
}

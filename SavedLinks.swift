import Foundation
import Security

struct SavedLinks {
    var service = "local.voxl.desktop.viewer"

    private var query: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service]
    }

    func names() throws -> [String] {
        var lookup = query
        lookup[kSecMatchLimit as String] = kSecMatchLimitAll
        lookup[kSecReturnAttributes as String] = true
        var result: CFTypeRef?
        let status = SecItemCopyMatching(lookup as CFDictionary, &result)
        if status == errSecItemNotFound { return [] }
        try check(status)
        guard let items = result as? [[String: Any]] else { throw CocoaError(.fileReadCorruptFile) }
        return items.compactMap { $0[kSecAttrAccount as String] as? String }.sorted()
    }

    static func details(_ name: String) -> (address: String, readOnly: Bool) {
        let parts = name.components(separatedBy: " · ")
        return (parts[0], parts.last == "View only")
    }

    static func device(for address: String) -> (name: String, icon: String)? {
        // Only the first DNS label describes the machine, not its domain or port.
        let host = address.prefix { $0 != "." && $0 != ":" }.lowercased()
            .replacingOccurrences(of: "_", with: "-")
        let models = [
            ("mac-?book-?pro|mbp", "MacBook Pro", "macbook"),
            ("mac-?book-?air|mba", "MacBook Air", "macbook"),
            ("mac-?book-?neo", "MacBook Neo", "macbook"),
            ("mac-?book", "MacBook", "macbook"),
            ("mac-?mini", "Mac mini", "macmini"),
            ("mac-?studio", "Mac Studio", "macstudio"),
            ("mac-?pro", "Mac Pro", "desktopcomputer"),
            ("imac-?pro", "iMac Pro", "desktopcomputer"),
            ("imac", "iMac", "desktopcomputer"),
            ("laptop", "Laptop", "macbook"),
            ("desktop", "Desktop", "desktopcomputer"),
            ("server", "Server", "server.rack"),
            ("cloud", "Cloud", "cloud")
        ]
        for (pattern, name, icon) in models {
            if host.range(of: "(^|-)(\(pattern))($|-|[0-9])", options: .regularExpression) != nil {
                return (name, icon)
            }
        }
        return nil
    }

    func save(_ link: String, readOnly: Bool) throws -> String {
        guard let connection = Connection(link) else { throw CocoaError(.fileReadCorruptFile) }
        let name = "\(connection.address) · \(readOnly ? "View only" : "Remote control")"
        var item = query
        item[kSecAttrAccount as String] = name
        let data = Data(link.utf8)
        let status = SecItemUpdate(item as CFDictionary, [kSecValueData: data] as CFDictionary)
        if status == errSecItemNotFound {
            item[kSecAttrLabel as String] = "Voxl · \(name)"
            item[kSecValueData as String] = data
            try check(SecItemAdd(item as CFDictionary, nil))
        } else {
            try check(status)
        }
        return name
    }

    func load(_ name: String) throws -> Connection {
        var lookup = query
        lookup[kSecAttrAccount as String] = name
        lookup[kSecReturnData as String] = true
        var result: CFTypeRef?
        try check(SecItemCopyMatching(lookup as CFDictionary, &result))
        guard let data = result as? Data, let link = String(data: data, encoding: .utf8),
              let connection = Connection(link) else { throw CocoaError(.fileReadCorruptFile) }
        return connection
    }

    func forget(_ name: String) throws {
        var item = query
        item[kSecAttrAccount as String] = name
        let status = SecItemDelete(item as CFDictionary)
        if status != errSecItemNotFound { try check(status) }
    }

    private func check(_ status: OSStatus) throws {
        guard status == errSecSuccess else { throw NSError(domain: NSOSStatusErrorDomain, code: Int(status)) }
    }
}

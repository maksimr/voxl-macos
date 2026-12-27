import Foundation
import Security

struct HostPassword {
    private let query: [String: Any]

    init(address: String, control: Bool) {
        // Keep user passwords separate from old link tokens and other access modes.
        let mode = control ? "control" : "view"
        query = [kSecClass as String: kSecClassGenericPassword,
                 kSecAttrService as String: "local.voxl.desktop.password",
                 kSecAttrAccount as String: "\(address)/\(mode)"]
    }

    var isSet: Bool { SecItemCopyMatching(query as CFDictionary, nil) == errSecSuccess }

    static func isValid(_ password: String) -> Bool {
        !password.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !password.utf8.contains(0)
    }

    func load() throws -> String {
        var lookup = query
        lookup[kSecReturnData as String] = true
        var result: CFTypeRef?
        try check(SecItemCopyMatching(lookup as CFDictionary, &result))
        guard let data = result as? Data, let password = String(data: data, encoding: .utf8),
              Self.isValid(password) else { throw CocoaError(.fileReadCorruptFile) }
        return password
    }

    func save(_ password: String) throws {
        guard Self.isValid(password) else { throw NSError(domain: NSOSStatusErrorDomain, code: Int(errSecParam)) }
        let data = Data(password.utf8)
        let status = SecItemUpdate(query as CFDictionary, [kSecValueData: data] as CFDictionary)
        if status == errSecItemNotFound {
            var item = query
            item[kSecValueData as String] = data
            item[kSecAttrLabel as String] = "Voxl Sharing Password"
            try check(SecItemAdd(item as CFDictionary, nil))
        } else {
            try check(status)
        }
    }

    func revoke() throws {
        let status = SecItemDelete(query as CFDictionary)
        if status != errSecItemNotFound { try check(status) }
    }

    private func check(_ status: OSStatus) throws {
        guard status == errSecSuccess else { throw NSError(domain: NSOSStatusErrorDomain, code: Int(status)) }
    }
}

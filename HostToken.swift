import CryptoKit
import Foundation
import Security

struct HostToken {
    private let query: [String: Any]

    init(address: String, control: Bool) {
        // Never reuse a legacy password or promote a view-only link to remote control.
        let mode = control ? "control" : "view"
        query = [kSecClass as String: kSecClassGenericPassword,
                 kSecAttrService as String: "local.voxl.desktop.link-token",
                 kSecAttrAccount as String: "\(address)/\(mode)"]
    }

    func loadOrCreate() throws -> String {
        var lookup = query
        lookup[kSecReturnData as String] = true
        var result: CFTypeRef?
        let status = SecItemCopyMatching(lookup as CFDictionary, &result)
        let data: Data
        if status == errSecItemNotFound {
            data = SymmetricKey(size: .bits256).withUnsafeBytes { Data($0) }
            var item = query
            item[kSecValueData as String] = data
            item[kSecAttrLabel as String] = "Voxl Private Link"
            try check(SecItemAdd(item as CFDictionary, nil))
        } else {
            try check(status)
            guard let stored = result as? Data, stored.count == 32 else { throw CocoaError(.fileReadCorruptFile) }
            data = stored
        }
        return data.map { String(format: "%02x", $0) }.joined()
    }

    func revoke() throws {
        let status = SecItemDelete(query as CFDictionary)
        if status != errSecItemNotFound { try check(status) }
    }

    private func check(_ status: OSStatus) throws {
        guard status == errSecSuccess else { throw NSError(domain: NSOSStatusErrorDomain, code: Int(status)) }
    }
}

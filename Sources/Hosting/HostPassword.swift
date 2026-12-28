import Foundation
import Security

struct HostPassword {
    private let item: KeychainPassword

    init(address: String, control: Bool) {
        // Do not reactivate passwords saved by older, password-only versions.
        let mode = control ? "control" : "view"
        item = KeychainPassword(service: "local.voxl.desktop.sharing-password",
                                account: "\(address)/\(mode)", label: "Voxl Sharing Password")
    }

    var isSet: Bool { item.isSet }

    static func isValid(_ password: String) -> Bool {
        password.count >= 12 && password.utf8.count <= 1024 && !password.utf8.contains(0)
            && !password.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    func load() throws -> String? {
        guard let password = try item.load() else { return nil }
        guard Self.isValid(password) else { throw CocoaError(.fileReadCorruptFile) }
        return password
    }

    func save(_ password: String) throws {
        guard Self.isValid(password) else { throw NSError(domain: NSOSStatusErrorDomain, code: Int(errSecParam)) }
        try item.save(password)
    }

    func revoke() throws { try item.revoke() }
}

import CryptoKit
import Foundation
import System

struct HostToken {
    let file: URL

    init(address: String, control: Bool) {
        let name = address.replacingOccurrences(of: "/", with: "_")
        let mode = control ? "control" : "view"
        file = URL.applicationSupportDirectory.appending(path: "Voxl/Links/\(name)-\(mode)")
    }

    func loadOrCreate() throws -> String {
        let data: Data
        do {
            data = try Data(contentsOf: file)
        } catch CocoaError.fileReadNoSuchFile {
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(),
                                                    withIntermediateDirectories: true,
                                                    attributes: [.posixPermissions: 0o700])
            data = SymmetricKey(size: .bits256).withUnsafeBytes { Data($0) }
            let fd = try FileDescriptor.open(FilePath(file.path), .writeOnly, options: [.create, .exclusiveCreate],
                                             permissions: [.ownerReadWrite])
            try fd.closeAfter { _ = try fd.writeAll(data) }
        }
        guard data.count == 32 else { throw CocoaError(.fileReadCorruptFile) }
        return data.map { String(format: "%02x", $0) }.joined()
    }

    func revoke() throws {
        do { try FileManager.default.removeItem(at: file) }
        catch CocoaError.fileNoSuchFile { return }
    }
}

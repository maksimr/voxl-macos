import Foundation

struct SavedLinks {
    var directory = URL.applicationSupportDirectory.appending(path: "Voxl/Connections")
    private var file: URL { directory.appending(path: "links.json") }

    private func links() throws -> [String: String] {
        do {
            return try JSONDecoder().decode([String: String].self, from: Data(contentsOf: file))
        } catch CocoaError.fileReadNoSuchFile {
            return [:]
        }
    }

    private func write(_ links: [String: String]) throws {
        let manager = FileManager.default
        try manager.createDirectory(at: directory, withIntermediateDirectories: true,
                                    attributes: [.posixPermissions: 0o700])
        try JSONEncoder().encode(links).write(to: file, options: .atomic)
        try manager.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
    }

    func names() throws -> [String] {
        try links().keys.sorted()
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

    func save(_ link: String, readOnly: Bool, password: String? = nil) throws -> String {
        guard let connection = Connection(link) else { throw CocoaError(.fileReadCorruptFile) }
        let name = "\(connection.address) · \(readOnly ? "View only" : "Remote control")"
        var saved = try links()
        let item = connection.viewerPassword(readOnly: readOnly)
        if let old = saved[name].flatMap(Connection.init)?.viewerPassword(readOnly: readOnly),
           old != item || password == nil {
            try old.revoke()
        }
        saved[name] = link
        try write(saved)
        if let password { try item?.save(password) }
        return name
    }

    func load(_ name: String) throws -> Connection {
        guard let link = try links()[name] else { throw CocoaError(.fileReadNoSuchFile) }
        guard let connection = Connection(link) else { throw CocoaError(.fileReadCorruptFile) }
        return connection
    }

    func forget(_ name: String) throws {
        var saved = try links()
        guard let link = saved.removeValue(forKey: name) else { return }
        try Connection(link)?.viewerPassword(readOnly: Self.details(name).readOnly)?.revoke()
        try write(saved)
    }
}

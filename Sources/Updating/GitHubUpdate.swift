import CryptoKit
import Foundation

struct GitHubUpdate {
    static let releases = URL(string: "https://github.com/maksimr/voxl-macos/releases")!
    let version: String
    private let digest: String

    enum Failure: String, LocalizedError {
        case release = "GitHub didn’t return a stable Voxl release with a verified disk image."
        case checksum = "The disk image doesn’t match the SHA-256 checksum on GitHub."
        case bundle = "The disk image doesn’t contain a valid copy of the expected Voxl version."
        case incompatible = "This version of Voxl requires a newer version of macOS."

        var errorDescription: String? { rawValue }
    }

    private struct Release: Decodable {
        let tag_name: String
        let draft, prerelease: Bool
        let assets: [Asset]

        struct Asset: Decodable {
            let name: String
            let digest: String?
        }
    }

    static func check(current: String) async throws -> GitHubUpdate? {
        let url = URL(string: "https://api.github.com/repos/maksimr/voxl-macos/releases/latest")!
        let request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData)
        let (data, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        return try update(from: data, current: current)
    }

    static func update(from data: Data, current: String) throws -> GitHubUpdate? {
        let release = try JSONDecoder().decode(Release.self, from: data)
        let version = String(release.tag_name.dropFirst())
        let stable = #/(?:0|[1-9][0-9]*)(?:\.(?:0|[1-9][0-9]*)){2}/#
        guard !release.draft, !release.prerelease, release.tag_name.hasPrefix("v"),
              version.wholeMatch(of: stable) != nil, current.wholeMatch(of: stable) != nil
        else { throw Failure.release }
        guard version.compare(current, options: .numeric) == .orderedDescending else { return nil }
        guard let digest = release.assets.first(where: { $0.name == "Voxl-\(version).dmg" })?.digest,
              digest.wholeMatch(of: #/sha256:[0-9a-f]{64}/#) != nil
        else { throw Failure.release }
        return GitHubUpdate(version: version, digest: digest)
    }

    func verify(_ data: Data) throws {
        let hash = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        guard digest == "sha256:\(hash)" else { throw Failure.checksum }
    }

    func install(over app: URL) async throws {
        let url = Self.releases.appending(path: "download/v\(version)/Voxl-\(version).dmg")
        let (image, response) = try await URLSession.shared.download(from: url)
        defer { try? FileManager.default.removeItem(at: image) }
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        try verify(Data(contentsOf: image, options: .mappedIfSafe))

        // Stage on the app's volume so replacement doesn't copy over the running bundle.
        let files = FileManager.default
        let staging = try files.url(for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: app, create: true)
        defer { try? files.removeItem(at: staging) }
        let mount = staging.appending(path: "disk")
        let replacement = staging.appending(path: "Voxl.app")
        try run("/usr/bin/hdiutil", ["attach", "-quiet", "-readonly", "-nobrowse", "-mountpoint", mount.path, image.path])
        defer { try? run("/usr/bin/hdiutil", ["detach", "-quiet", mount.path]) }
        try files.copyItem(at: mount.appending(path: "Voxl.app"), to: replacement)
        try run("/usr/bin/codesign", ["--verify", "--deep", "--strict", replacement.path])
        guard try replacement.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink == false,
              let bundle = Bundle(url: replacement), bundle.bundleIdentifier == Bundle.main.bundleIdentifier,
              bundle.infoDictionary?["CFBundleShortVersionString"] as? String == version,
              bundle.executableURL?.lastPathComponent == "Voxl"
        else { throw Failure.bundle }
        let os = ProcessInfo.processInfo.operatingSystemVersion
        let macOS = "\(os.majorVersion).\(os.minorVersion).\(os.patchVersion)"
        if let minimum = bundle.infoDictionary?["LSMinimumSystemVersion"] as? String,
           minimum.compare(macOS, options: .numeric) == .orderedDescending { throw Failure.incompatible }
        _ = try files.replaceItemAt(app, withItemAt: replacement, options: .usingNewMetadataOnly)
    }

    private func run(_ path: String, _ arguments: [String]) throws {
        let process = try Process.run(URL(fileURLWithPath: path), arguments: arguments)
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { throw Failure.bundle }
    }
}

import CryptoKit
import Foundation

struct SharingLink {
    let token: String
    let fingerprint: String

    func url(for address: String) -> String {
        "https://\(address):6901/?token=\(token)#sha256=\(fingerprint)"
    }
}

enum ViewerQuality: String, CaseIterable {
    case host, standard, retina

    var title: String {
        switch self {
        case .host: "Host Default"
        case .standard: "Standard"
        case .retina: "High Quality Retina"
        }
    }
}

struct Connection: Equatable {
    let url: URL
    let pin: String?

    let address: String

    init?(_ input: String) {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        let address = text.contains("://") ? text : "https://" + text
        guard var parts = URLComponents(string: address),
              let host = parts.host, !host.isEmpty, parts.user == nil, parts.password == nil,
              parts.scheme == "https" || (parts.scheme == "http" && ["localhost", "127.0.0.1", "[::1]"].contains(host)),
              (1...65535).contains(parts.port ?? 443) else { return nil }
        if !text.contains("://"), parts.port == nil { parts.port = 6901 }
        if let fragment = parts.fragment, fragment.hasPrefix("sha256=") {
            let hash = String(fragment.dropFirst(7))
            guard parts.scheme == "https", hash.count == 64, hash.allSatisfy(\.isHexDigit) else { return nil }
            pin = hash.lowercased()
            parts.fragment = nil
        } else {
            pin = nil
        }
        guard let url = parts.url, let host = url.host else { return nil }
        self.url = url
        self.address = "\(host):\(url.port ?? (url.scheme == "https" ? 443 : 80))"
    }

    func viewerURL(quality: ViewerQuality) -> URL {
        guard var parts = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return url }
        var items = parts.queryItems ?? []
        items.removeAll { $0.name == "quality" }
        if quality != .host { items.append(URLQueryItem(name: "quality", value: quality.rawValue)) }
        parts.queryItems = items.isEmpty ? nil : items
        return parts.url ?? url
    }

    var hasToken: Bool {
        let query = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems
        return query?.contains(where: { $0.name == "token" }) == true
    }

    func viewerPassword(readOnly: Bool) -> KeychainPassword? {
        guard url.scheme == "https", !hasToken else { return nil }
        let mode = readOnly ? "view" : "control"
        return KeychainPassword(service: "local.voxl.desktop.viewer-password",
                                account: "\(address)/\(mode)/\(pin ?? "system")", label: "Voxl Viewer: \(address)")
    }

    func link(trustedPin: String? = nil) -> String {
        guard let hash = pin ?? trustedPin else { return url.absoluteString }
        return url.absoluteString + "#sha256=\(hash)"
    }

    static func fingerprint(_ der: Data) -> String {
        SHA256.hash(data: der).map { String(format: "%02x", $0) }.joined()
    }

    static func fingerprint(pem: URL) throws -> String {
        let contents = try String(contentsOf: pem, encoding: .utf8)
        guard let start = contents.range(of: "-----BEGIN CERTIFICATE-----"),
              let end = contents.range(of: "-----END CERTIFICATE-----"), start.upperBound < end.lowerBound,
              let der = Data(base64Encoded: String(contents[start.upperBound..<end.lowerBound]), options: .ignoreUnknownCharacters),
              !der.isEmpty else { throw CocoaError(.fileReadCorruptFile) }
        return fingerprint(der)
    }
}

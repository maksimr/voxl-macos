import Foundation

@main
struct GitHubUpdateTests {
    static func main() throws {
        let digest = "sha256:ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"
        let release = """
        {"tag_name":"v0.10.2","draft":false,"prerelease":false,"assets":[
            {"name":"notes.txt"}, {"name":"Voxl-0.10.2.dmg","digest":"\(digest)"}
        ]}
        """
        let data = Data(release.utf8)
        let update = try GitHubUpdate.update(from: data, current: "0.9.9")
        guard let update else { return assertionFailure("Missed a newer minor release") }
        assert(update.version == "0.10.2")
        try update.verify(Data("abc".utf8))
        do {
            try update.verify(Data("changed".utf8))
            assertionFailure("Accepted a modified disk image")
        } catch GitHubUpdate.Failure.checksum {}

        for current in ["0.10.2", "0.10.10", "1.0.0"] {
            let available = try GitHubUpdate.update(from: data, current: current)
            assert(available == nil)
        }
        for (original, invalid) in [
            ("v0.10.2", "v0.10.2-rc.1"), ("0.10.2", "0.010.2"),
            (#""draft":false"#, #""draft":true"#), (#""prerelease":false"#, #""prerelease":true"#),
            ("Voxl-0.10.2.dmg", "Voxl-0.9.9.dmg"), (digest, "sha256:bad")
        ] {
            let modified = release.replacingOccurrences(of: original, with: invalid)
            do {
                _ = try GitHubUpdate.update(from: Data(modified.utf8), current: "0.9.9")
                assertionFailure("Accepted \(invalid)")
            } catch GitHubUpdate.Failure.release {}
        }
    }
}

import AppKit

@main
struct MenuBarIconTests {
    static func main() {
        let dim = 0.37
        for (sharing, connected, expected) in [
            (false, false, [dim, dim, dim, dim, dim]),
            (true, false, [dim, dim, 1, 1, 1]),
            (false, true, [1, dim, 1, 1, dim]),
            (true, true, [1, 1, 1, 1, 1])
        ] {
            let image = MenuBarIcon(sharing: sharing, connected: connected).image
            assert(image.isTemplate)
            let bitmap = NSBitmapImageRep(data: image.tiffRepresentation!)!
            func alpha(_ x: Int, _ y: Int) -> CGFloat {
                bitmap.colorAt(x: x, y: y)!.alphaComponent
            }
            let blocks = [alpha(5, 5), alpha(16, 5), alpha(11, 10), alpha(5, 15), alpha(16, 15)]
            for (actual, target) in zip(blocks, expected) {
                assert(abs(actual - target) < 0.01)
            }
            assert((alpha(8, 5) == 0) == (connected && !sharing))
        }
    }
}

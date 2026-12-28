import AppKit

struct MenuBarIcon: Equatable {
    let sharing: Bool
    let connected: Bool

    var title: String {
        switch (sharing, connected) {
        case (false, false): "Voxl"
        case (true, false): "Voxl is sharing"
        case (false, true): "Voxl is connected"
        case (true, true): "Voxl is sharing and connected"
        }
    }

    var image: NSImage {
        let icon = NSImage(size: NSSize(width: 22, height: 21), flipped: false) { _ in
            func block(_ x: CGFloat, _ y: CGFloat, width: CGFloat = 5, active: Bool) {
                NSColor.black.withAlphaComponent(active ? 1 : 0.37).setFill()
                let rect = NSRect(x: x, y: y, width: width, height: 5)
                NSBezierPath(roundedRect: rect, xRadius: 1, yRadius: 1).fill()
            }

            if connected && !sharing {
                block(3, 13, active: true)
                block(9, 13, width: 10, active: false)
            } else {
                block(3, 13, width: 16, active: connected)
            }
            block(8.5, 8, active: sharing || connected)
            block(3, 3, active: sharing || connected)
            block(14, 3, active: sharing)
            return true
        }
        icon.isTemplate = true
        return icon
    }
}

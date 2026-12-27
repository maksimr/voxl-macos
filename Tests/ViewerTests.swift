import AppKit

@main
struct ViewerTests {
    @MainActor static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.regular)
        app.finishLaunching()
        let viewer = Viewer(Connection("http://127.0.0.1:1")!)
        let window = app.windows.first { $0.delegate === viewer }!
        let web = window.contentView as! DesktopView
        web.stopLoading()
        window.orderOut(nil)
        viewer.show()
        assert(window.isVisible)
        app.activate(ignoringOtherApps: true)
        web.loadHTMLString("""
            <div id="status"></div><div id="tools"></div>
            <button id="fs-btn" style="position:fixed;inset:0"
                    onclick="document.documentElement.requestFullscreen()">Full screen</button>
            """, baseURL: viewer.connection.url)

        Task { @MainActor in
            try? await Task.sleep(for: .seconds(10))
            fatalError("Viewer did not enter and exit native full screen")
        }
        Task { @MainActor in
            while web.isLoading || !window.isKeyWindow { try? await Task.sleep(for: .milliseconds(20)) }
            let center = NotificationCenter.default
            let entered = center.notifications(named: NSWindow.didEnterFullScreenNotification, object: window)
            for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                app.sendEvent(NSEvent.mouseEvent(with: type, location: NSPoint(x: 200, y: 200), modifierFlags: [],
                    timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                    context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!)
            }
            for await _ in entered { break }
            assert(window.styleMask.contains(.fullScreen) && web.window === window)
            let exited = center.notifications(named: NSWindow.didExitFullScreenNotification, object: window)
            viewer.toggleFullScreen()
            for await _ in exited { break }
            assert(!window.styleMask.contains(.fullScreen) && web.window === window)
            viewer.close()
            exit(0)
        }
        app.run()
    }
}

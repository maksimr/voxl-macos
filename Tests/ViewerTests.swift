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
        let page = """
            <style>html, body { height: 100%; margin: 0 }</style>
            <div id="surface" style="width: 80vw; height: 60vh"></div>
            <div id="status" style="display:none"></div><div id="tools"></div>
            <button id="fs-btn" style="position:fixed;inset:0"
                    onclick="document.documentElement.requestFullscreen()">Full screen</button>
            """
        web.loadHTMLString(page, baseURL: viewer.connection.url)

        Task { @MainActor in
            @MainActor func waitFor(_ phase: String, until ready: () async -> Bool) async {
                let deadline = ContinuousClock.now + .seconds(10)
                while !(await ready()) {
                    if ContinuousClock.now >= deadline { fatalError("Timed out waiting for \(phase)") }
                    try? await Task.sleep(for: .milliseconds(20))
                }
            }
            // The connected message confirms that the injected script installed the click handler.
            await waitFor("the viewer script") { viewer.status == .connected }
            await waitFor("the viewer window to become key") { window.isKeyWindow }
            let indicator = "document.getElementById('fs-btn').classList.contains('on')"
            await waitFor("full screen on first connection") {
                (try? await web.evaluateJavaScript(indicator) as? Bool) == true
            }
            assert(window.styleMask.contains(.fullScreen) && web.window === window)
            let fillsScreen = "surface.offsetWidth === innerWidth && surface.offsetHeight === innerHeight"
            let fitted = "surface.offsetWidth < innerWidth && surface.offsetHeight < innerHeight"
            let initiallyFitted = try! await web.evaluateJavaScript(fitted) as! Bool
            assert(initiallyFitted)
            viewer.stretchInFullScreen = true
            await waitFor("the desktop to fill the viewer") {
                (try? await web.evaluateJavaScript(fillsScreen) as? Bool) == true
            }
            // Changing quality reloads the page.
            web.loadHTMLString(page.replacingOccurrences(of: "<button", with: "<button data-reloaded"),
                               baseURL: viewer.connection.url)
            await waitFor("the full-screen indicator and stretched desktop after a reload") {
                (try? await web.evaluateJavaScript("!!document.querySelector('[data-reloaded].on') && \(fillsScreen)") as? Bool) == true
            }
            viewer.toggleFullScreen()
            await waitFor("exit from the default full screen") {
                (try? await web.evaluateJavaScript(indicator) as? Bool) == false
            }
            let restored = try! await web.evaluateJavaScript(fitted) as! Bool
            assert(restored)
            for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                app.sendEvent(NSEvent.mouseEvent(with: type, location: NSPoint(x: 200, y: 200), modifierFlags: [],
                    timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                    context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!)
            }
            await waitFor("native full-screen entry") {
                (try? await web.evaluateJavaScript(indicator) as? Bool) == true
            }
            assert(window.styleMask.contains(.fullScreen) && web.window === window)
            viewer.toggleFullScreen()
            await waitFor("native full-screen exit") {
                (try? await web.evaluateJavaScript(indicator) as? Bool) == false
            }
            assert(!window.styleMask.contains(.fullScreen) && web.window === window)
            viewer.close()
            exit(0)
        }
        app.run()
    }
}

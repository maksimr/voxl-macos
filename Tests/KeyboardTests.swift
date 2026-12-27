import AppKit
import Carbon.HIToolbox

@main
struct KeyboardTests {
    @MainActor static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let menu = NSMenu()
        let edit = NSMenu(title: "Edit")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        menu.addItem(withTitle: "Edit", action: nil, keyEquivalent: "").submenu = edit
        app.mainMenu = menu
        let originalOptions = app.presentationOptions
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 360, height: 100),
                              styleMask: [.titled], backing: .buffered, defer: false)
        let web = DesktopView(frame: window.contentLayoutRect)
        var connections: [Bool] = []
        web.onConnected = { connections.append($0) }
        var ended = false
        web.onStatus = { _, _, disconnectedByHost in ended = disconnectedByHost }
        window.contentView = web
        app.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        window.makeFirstResponder(web)
        web.loadHTMLString("""
            <div id="status">Connecting</div><div id="tools"></div><textarea id="kbd"></textarea>
            <script>
                const input = document.getElementById('kbd');
                input.focus();
                let spotlight = 0;
                const shortcuts = [];
                const pasteEvents = [];
                window.addEventListener('paste', e => {
                    e.preventDefault();
                    pasteEvents.push('paste');
                });
                input.addEventListener('keydown', e => {
                    if (e.metaKey && e.code === 'KeyV') {
                        pasteEvents.push('keydown');
                        return;
                    }
                    if (e.metaKey && e.code === 'Space') spotlight++;
                    if (['Meta', 'Shift', 'Control'].includes(e.key)) shortcuts.push(e.key);
                    if (e.code === 'KeyS' && e.shiftKey && (e.metaKey || e.ctrlKey)) shortcuts.push(e.key);
                    e.preventDefault();
                });
            </script>
            """, baseURL: nil)

        Task { @MainActor in
            @MainActor func expectCapture(_ expected: Bool) async {
                for _ in 0..<50 where web.capturing != expected {
                    try? await Task.sleep(for: .milliseconds(20))
                }
                precondition(web.capturing == expected, "Expected keyboard capture: \(expected)")
                assert(app.presentationOptions == originalOptions, "Keyboard capture must not restrict local app switching")
            }
            @MainActor func key(_ code: Int, _ char: String, _ flags: NSEvent.ModifierFlags,
                                ignoringModifiers: String? = nil, type: NSEvent.EventType = .keyDown) {
                let event = NSEvent.keyEvent(with: type, location: .zero, modifierFlags: flags,
                    timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                    context: nil, characters: char, charactersIgnoringModifiers: ignoringModifiers ?? char,
                    isARepeat: false, keyCode: UInt16(code))!
                app.sendEvent(event)
            }
            do {
                while web.isLoading { try await Task.sleep(for: .milliseconds(20)) }
                assert(!web.capturing && connections.isEmpty)
                _ = try await web.evaluateJavaScript("document.getElementById('status').style.display = 'none'")
                await expectCapture(true)
                assert(connections == [false])
                web.sendShortcuts = false
                web.setCapture(true)
                assert(!web.capturing)
                web.sendShortcuts = true
                web.setCapture(true)
                await expectCapture(true)
                key(kVK_Space, " ", .command)
                let received = try await web.evaluateJavaScript("spotlight") as? Int
                assert(received == 1)
                key(kVK_Command, "", .command, type: .flagsChanged)
                key(kVK_ANSI_V, "v", .command)
                for _ in 0..<50 {
                    if try await web.evaluateJavaScript("pasteEvents.length") as? Int == 2 { break }
                    try await Task.sleep(for: .milliseconds(20))
                }
                let pasteEvents = try await web.evaluateJavaScript("pasteEvents") as? [String]
                assert(pasteEvents == ["keydown", "paste"] && web.capturing)
                key(kVK_Shift, "", [.command, .shift], type: .flagsChanged)
                key(kVK_ANSI_S, "s", [.command, .shift], ignoringModifiers: "S")
                key(kVK_Command, "", .shift, type: .flagsChanged)
                key(kVK_Control, "", [.control, .shift], type: .flagsChanged)
                key(kVK_ANSI_S, "\u{13}", [.control, .shift], ignoringModifiers: "S")
                key(kVK_ANSI_S, "\u{13}", [.control, .shift], ignoringModifiers: "S", type: .keyUp)
                key(kVK_Control, "", .shift, type: .flagsChanged)
                key(kVK_Shift, "", [], type: .flagsChanged)
                for _ in 0..<50 {
                    if try await web.evaluateJavaScript("shortcuts.length") as? Int == 5 { break }
                    try await Task.sleep(for: .milliseconds(20))
                }
                let shortcuts = try await web.evaluateJavaScript("shortcuts") as? [String]
                assert(shortcuts == ["Meta", "Shift", "S", "Control", "S"], "Unexpected shortcuts: \(String(describing: shortcuts))")
                key(kVK_Escape, "\u{1b}", [.control, .option])
                await expectCapture(false)
                for _ in 0..<50 {
                    if try await web.evaluateJavaScript("document.hasFocus()") as? Bool == false { break }
                    try await Task.sleep(for: .milliseconds(20))
                }
                window.makeFirstResponder(web)
                await expectCapture(true)
                _ = try await web.evaluateJavaScript("document.getElementById('tools').className = 'read-only'")
                await expectCapture(false)
                _ = try await web.evaluateJavaScript("document.getElementById('tools').className = ''")
                await expectCapture(true)
                _ = try await web.evaluateJavaScript("document.getElementById('status').style.display = ''")
                await expectCapture(false)
                assert(connections == [false])
                web.onConnected = { connections.append($0) }
                _ = try await web.evaluateJavaScript("document.getElementById('tools').className = 'read-only'; document.getElementById('status').style.display = 'none'")
                for _ in 0..<50 where connections.count < 2 { try await Task.sleep(for: .milliseconds(20)) }
                assert(connections == [false, true] && !web.capturing && !ended)
                _ = try await web.evaluateJavaScript("document.getElementById('status').dataset.ended = 'true'")
                for _ in 0..<50 where !ended { try await Task.sleep(for: .milliseconds(20)) }
                assert(ended)
                print("PASS: session readiness, remote Command-Space, paste and shifted shortcuts, local release, refocus, view-only and disconnect")
                exit(0)
            } catch { fatalError(error.localizedDescription) }
        }
        app.run()
    }
}

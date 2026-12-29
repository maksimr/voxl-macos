import AppKit
import Carbon.HIToolbox
import WebKit

final class DesktopView: WKWebView {
    var onConnected: ((_ readOnly: Bool) -> Void)?
    var onStatus: ((_ connected: Bool, _ readOnly: Bool, _ ended: Bool) -> Void)?
    var sendShortcuts = true { didSet { if !sendShortcuts { setCapture(false) } } }
    private var restoreShortcuts: (() -> Void)?
    var capturing: Bool { restoreShortcuts != nil }

    // Observe the Voxl page in an isolated world. Keys themselves go through WebKit.
    private final class Focus: NSObject, WKScriptMessageHandler {
        func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
            guard message.frameInfo.isMainFrame, let view = message.webView as? DesktopView,
                  let state = message.body as? [String: Bool] else { return }
            if state["toggleFullScreen"] == true {
                view.window?.toggleFullScreen(nil)
                return
            }
            view.setCapture(state["capture"] == true)
            view.onStatus?(state["connected"] == true, state["readOnly"] == true, state["ended"] == true)
            if state["connected"] == true, let readOnly = state["readOnly"], let notify = view.onConnected {
                view.onConnected = nil
                notify(readOnly)
            }
        }
    }

    convenience init(frame: NSRect) {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        config.preferences.isElementFullscreenEnabled = true
        config.mediaTypesRequiringUserActionForPlayback = []
        config.userContentController.add(Focus(), contentWorld: .defaultClient, name: "desktopFocus")
        config.userContentController.addUserScript(WKUserScript(source: """
            (() => {
                const status = document.getElementById('status');
                const tools = document.getElementById('tools');
                if (!status || !tools) return;
                // WebKit's element fullscreen moves the desktop out of the viewer window.
                document.getElementById('fs-btn')?.addEventListener('click', event => {
                    event.stopImmediatePropagation();
                    if (event.isTrusted) window.webkit.messageHandlers.desktopFocus.postMessage({toggleFullScreen: true});
                }, true);
                function update() {
                    const desktop = document.activeElement?.matches('#kbd, #surface');
                    const connected = status.style.display === 'none';
                    const readOnly = tools.classList.contains('read-only');
                    const capture = !!desktop && connected && !readOnly && document.hasFocus();
                    const ended = status.dataset.ended === 'true';
                    window.webkit.messageHandlers.desktopFocus.postMessage({connected, readOnly, capture, ended});
                }
                const observer = new MutationObserver(update);
                observer.observe(status, {attributeFilter: ['style', 'data-ended']});
                observer.observe(tools, {attributeFilter: ['class']});
                window.addEventListener('focus', update, true);
                window.addEventListener('blur', update, true);
                update();
            })();
            """, injectionTime: .atDocumentEnd, forMainFrameOnly: true, in: .defaultClient))
        self.init(frame: frame, configuration: config)
    }

    func setFullScreen(_ enabled: Bool, stretch: Bool) {
        evaluateJavaScript("""
            {
                document.getElementById('fs-btn')?.classList.toggle('on', \(enabled));
                const surface = document.getElementById('surface');
                // Leave the host's fitted width and height intact when stretching.
                if (surface) surface.style.minWidth = surface.style.minHeight = \(enabled && stretch) ? '100%' : '';
            }
            """, in: nil, in: .defaultClient, completionHandler: nil)
    }

    func setCapture(_ requested: Bool) {
        let enabled = requested && sendShortcuts && window?.isKeyWindow == true && window?.firstResponder === self && NSApp.isActive
        guard enabled != capturing else { return }
        if enabled {
            // Disabling process switching also blocks trackpad swipes between Spaces.
            restoreShortcuts = Self.routeShortcuts()
        } else {
            restoreShortcuts?()
            restoreShortcuts = nil
        }
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard let event = routedKey(event) else { return true }
        // WebKit returns unhandled shortcuts like Paste to AppKit. Calling keyDown here would route them back to us.
        return super.performKeyEquivalent(with: event)
    }

    override func keyDown(with event: NSEvent) {
        guard let event = routedKey(event) else { return }
        super.keyDown(with: event)
    }

    private func routedKey(_ event: NSEvent) -> NSEvent? {
        guard capturing, event.type == .keyDown else { return event }
        if event.keyCode == kVK_Escape && event.modifierFlags.contains([.control, .option]) {
            setCapture(false)
            window?.makeFirstResponder(nil)
            return nil
        }
        // The host infers Shift from the character. AppKit's shortcut text can be lowercase even with Shift held.
        if !event.modifierFlags.isDisjoint(with: [.command, .control]),
           let key = event.charactersIgnoringModifiers, !key.isEmpty, key != event.characters,
           let shortcut = NSEvent.keyEvent(with: .keyDown, location: event.locationInWindow,
               modifierFlags: event.modifierFlags, timestamp: event.timestamp, windowNumber: event.windowNumber,
               context: nil, characters: key, charactersIgnoringModifiers: key,
               isARepeat: event.isARepeat, keyCode: event.keyCode) {
            return shortcut
        }
        return event
    }

    // The WindowServer mode is scoped to this app's connection, not the user's shortcut settings.
    private static func routeShortcuts() -> () -> Void {
        let mode = UInt32(kHIHotKeyModeAllDisabledExceptUniversalAccess)
        if let process = dlopen(nil, RTLD_LAZY) {
            defer { dlclose(process) }
            if let connection = dlsym(process, "CGSMainConnectionID"),
               let get = dlsym(process, "CGSGetGlobalHotKeyOperatingMode"),
               let set = dlsym(process, "CGSSetGlobalHotKeyOperatingMode") {
                let id = unsafeBitCast(connection, to: (@convention(c) () -> Int32).self)()
                let read = unsafeBitCast(get, to: (@convention(c) (Int32, UnsafeMutablePointer<UInt32>) -> Int32).self)
                let write = unsafeBitCast(set, to: (@convention(c) (Int32, UInt32) -> Int32).self)
                var previous: UInt32 = 0
                if read(id, &previous) == 0, write(id, mode) == 0 {
                    return { _ = write(id, previous) }
                }
            }
        }
        let token = PushSymbolicHotKeyMode(mode)
        return { if let token { PopSymbolicHotKeyMode(token) } }
    }
}

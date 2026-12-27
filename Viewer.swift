import AppKit
import Observation
import WebKit

@MainActor
@Observable
final class Viewer: NSObject, NSWindowDelegate, WKNavigationDelegate {
    enum Status: String {
        case connecting = "Connecting…"
        case connected = "Connected"
        case reconnecting = "Reconnecting…"
    }
    private(set) var status: Status = .connecting
    private(set) var readOnly = true
    var sendShortcuts = true { didSet { web?.sendShortcuts = sendShortcuts } }
    var onClose: (() -> Void)?
    private let window: NSWindow
    private weak var web: DesktopView?
    let connection: Connection
    private var pin: String?
    private var credentials: URLCredential?

    init(_ connection: Connection, onConnected: ((_ readOnly: Bool, _ address: String) -> Void)? = nil) {
        self.connection = connection
        pin = connection.pin
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1100, height: 700),
                          styleMask: [.titled, .closable, .miniaturizable, .resizable],
                          backing: .buffered, defer: false)
        let web = DesktopView(frame: window.contentLayoutRect)
        self.web = web
        super.init()
        web.onStatus = { [weak self] connected, readOnly, ended in
            guard let self else { return }
            if ended { close(); return }
            if connected {
                self.readOnly = readOnly
                status = .connected
            } else if status == .connected { status = .reconnecting }
        }
        web.onConnected = { [weak self] readOnly in
            guard let self, let onConnected else { return }
            var address = connection.url.absoluteString
            if let pin = self.pin { address += "#sha256=\(pin)" }
            onConnected(readOnly, address)
        }
        web.navigationDelegate = self
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.collectionBehavior = .fullScreenPrimary
        window.title = "Voxl · \(connection.url.host ?? "Viewer")"
        window.contentView = web
        window.center()
        window.makeKeyAndOrderFront(nil)
        window.makeFirstResponder(web)
        web.load(URLRequest(url: connection.url))
    }

    func show() { window.makeKeyAndOrderFront(nil) }
    func toggleFullScreen() { window.toggleFullScreen(nil) }
    func close() { window.close() }

    func windowDidEnterFullScreen(_ notification: Notification) {
        web?.setFullScreenIndicator(true)
    }

    func windowDidExitFullScreen(_ notification: Notification) {
        web?.setFullScreenIndicator(false)
    }

    func windowDidResignKey(_ notification: Notification) {
        web?.setCapture(false)
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        close()
    }

    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        web?.setCapture(false)
    }

    func windowWillClose(_ notification: Notification) {
        if let sheet = window.attachedSheet { window.endSheet(sheet, returnCode: .abort) }
        web?.setCapture(false)
        credentials = nil
        web?.onStatus = nil
        web?.onConnected = nil
        web?.stopLoading()
        window.contentView = nil
        onClose?()
    }

    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        let target = action.request.url
        let source = connection.url
        let sameOrigin = target?.scheme == source.scheme && target?.host == source.host && target?.port == source.port
        decisionHandler(sameOrigin ? .allow : .cancel)
    }

    func webView(_ webView: WKWebView, didReceive challenge: URLAuthenticationChallenge,
                 completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void) {
        let space = challenge.protectionSpace
        guard space.host == connection.url.host, space.port == (connection.url.port ?? (connection.url.scheme == "https" ? 443 : 80)) else {
            return completionHandler(.performDefaultHandling, nil)
        }
        if let trust = space.serverTrust, let cert = (SecTrustCopyCertificateChain(trust) as? [SecCertificate])?.first {
            let hash = Connection.fingerprint(SecCertificateCopyData(cert) as Data)
            if pin == nil {
                if SecTrustEvaluateWithError(trust, nil) { return completionHandler(.performDefaultHandling, nil) }
                let prompt = NSAlert()
                prompt.messageText = "Verify \(space.host) before connecting"
                prompt.informativeText = "The certificate isn't trusted. Only connect if the host confirms this SHA-256 fingerprint:\n\n\(hash)"
                prompt.addButton(withTitle: "Cancel")
                prompt.addButton(withTitle: "Trust and Connect")
                guard prompt.runModal() == .alertSecondButtonReturn else { return completionHandler(.cancelAuthenticationChallenge, nil) }
                pin = hash
            }
            guard pin == hash else { return completionHandler(.cancelAuthenticationChallenge, nil) }
            return completionHandler(.useCredential, URLCredential(trust: trust))
        }
        if space.authenticationMethod == NSURLAuthenticationMethodHTTPBasic {
            // WebKit challenges the desktop WebSocket separately from the page.
            if challenge.previousFailureCount == 0, let credentials {
                return completionHandler(.useCredential, credentials)
            }
            let prompt = NSAlert()
            prompt.messageText = "Password for \(space.host)"
            if challenge.previousFailureCount > 0 { prompt.informativeText = "Incorrect password. Try again." }
            let password = NSSecureTextField(frame: NSRect(x: 0, y: 0, width: 280, height: 24))
            password.placeholderString = "Enter or paste the sharing password"
            prompt.accessoryView = password
            prompt.addButton(withTitle: "Connect")
            prompt.addButton(withTitle: "Cancel")
            prompt.window.initialFirstResponder = password
            prompt.beginSheetModal(for: window) { [weak self] response in
                guard let self, response == .alertFirstButtonReturn else {
                    completionHandler(.cancelAuthenticationChallenge, nil)
                    if response != .abort { self?.close() }
                    return
                }
                self.credentials = URLCredential(user: "voxl", password: password.stringValue, persistence: .forSession)
                completionHandler(.useCredential, self.credentials)
            }
            return
        }
        completionHandler(.performDefaultHandling, nil)
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        guard window.isVisible else { return }
        let alert = NSAlert()
        alert.messageText = "Couldn’t connect to \(connection.url.host ?? "the host")"
        alert.informativeText = error.localizedDescription + " Check the address and make sure the host is sharing."
        alert.beginSheetModal(for: window) { [weak self] response in
            if response != .abort { self?.close() }
        }
    }
}

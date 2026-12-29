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
    var stretchInFullScreen = false { didSet { updateFullScreen() } }
    var quality: ViewerQuality {
        didSet {
            guard quality != oldValue else { return }
            UserDefaults.standard.set(quality.rawValue, forKey: "viewerQuality.\(connection.address)")
            status = .reconnecting
            web?.load(URLRequest(url: connection.viewerURL(quality: quality)))
        }
    }
    var onClose: (() -> Void)?
    private let window: NSWindow
    // The style mask changes before AppKit finishes the full-screen transition.
    private var isFullScreen = false { didSet { updateFullScreen() } }
    private weak var web: DesktopView?
    let connection: Connection
    private var pin: String?
    private var credentials: URLCredential?
    private let savedReadOnly: Bool?
    private var rememberPassword: Bool? // nil until the user submits the password sheet.
    var link: String { connection.link(trustedPin: pin) }

    init(_ connection: Connection, savedReadOnly: Bool? = nil,
         onSave: ((_ readOnly: Bool, _ link: String, _ password: String?) -> Void)? = nil) {
        self.connection = connection
        let savedQuality = UserDefaults.standard.string(forKey: "viewerQuality.\(connection.address)")
        quality = savedQuality.flatMap(ViewerQuality.init(rawValue:)) ?? .host
        self.savedReadOnly = savedReadOnly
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
            guard let self else { return }
            // Wait for the first connection so password and error sheets don't open mid-transition.
            if !window.styleMask.contains(.fullScreen) { toggleFullScreen() }
            guard savedReadOnly == nil || rememberPassword != nil else { return }
            onSave?(readOnly, self.link, rememberPassword == true ? credentials?.password : nil)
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
        web.load(URLRequest(url: connection.viewerURL(quality: quality)))
    }

    func show() { window.makeKeyAndOrderFront(nil) }
    func toggleFullScreen() { window.toggleFullScreen(nil) }
    func close() { window.close() }

    func windowDidEnterFullScreen(_ notification: Notification) {
        isFullScreen = true
    }

    func windowDidExitFullScreen(_ notification: Notification) {
        isFullScreen = false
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

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        updateFullScreen()
    }

    private func updateFullScreen() {
        web?.setFullScreen(isFullScreen, stretch: stretchInFullScreen)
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
            let scheme = connection.url.scheme
            guard space.protocol == scheme || space.protocol == (scheme == "https" ? "wss" : "ws") else {
                return completionHandler(.cancelAuthenticationChallenge, nil)
            }
            if connection.hasToken {
                showFailure("Ask the host for a new private link or connect with just the address and a sharing password.")
                return completionHandler(.cancelAuthenticationChallenge, nil)
            }
            // WebKit challenges the desktop WebSocket separately from the page.
            let prompt = NSAlert()
            prompt.messageText = "Password for \(connection.address)"
            if challenge.previousFailureCount == 0 {
                if credentials == nil, let savedReadOnly, connection.pin == pin {
                    do {
                        if let password = try connection.viewerPassword(readOnly: savedReadOnly)?.load() {
                            credentials = URLCredential(user: "voxl", password: password, persistence: .forSession)
                        }
                    } catch {
                        prompt.informativeText = "Couldn’t read the saved password. \(error.localizedDescription)"
                    }
                }
                if let credentials { return completionHandler(.useCredential, credentials) }
            } else {
                prompt.informativeText = "Incorrect password. Try again."
            }
            prompt.showsSuppressionButton = scheme == "https"
            prompt.suppressionButton?.title = "Remember in Keychain"
            prompt.suppressionButton?.state = rememberPassword == false ? .off : .on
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
                self.rememberPassword = prompt.suppressionButton?.state == .on
                self.credentials = URLCredential(user: "voxl", password: password.stringValue, persistence: .forSession)
                completionHandler(.useCredential, self.credentials)
            }
            return
        }
        completionHandler(.performDefaultHandling, nil)
    }

    func webView(_ webView: WKWebView, decidePolicyFor response: WKNavigationResponse,
                 decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void) {
        switch (response.response as? HTTPURLResponse)?.statusCode {
        case 403: showFailure("Access denied. Check the address or ask the host for a current private link.")
        case 429: showFailure("Too many password attempts. Try again in a minute.")
        default: return decisionHandler(.allow)
        }
        decisionHandler(.cancel)
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        showFailure(error.localizedDescription + " Check the address and make sure the host is sharing.")
    }

    private func showFailure(_ message: String) {
        guard window.isVisible, window.attachedSheet == nil else { return }
        let alert = NSAlert()
        alert.messageText = "Couldn’t connect to \(connection.url.host ?? "the host")"
        alert.informativeText = message
        alert.beginSheetModal(for: window) { [weak self] response in
            if response != .abort { self?.close() }
        }
    }
}

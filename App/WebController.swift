import Network
import SafariServices
import UIKit
import WebKit

/// The Great Auk screens, with the iPhone's own parts around them.
final class WebController: UIViewController, WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandlerWithReply {
    static let host = "greatauk.org"
    private let home = URL(string: "https://greatauk.org/app/")!
    private let start: URL?
    private var web: WKWebView!
    private var offline: OfflineView?
    private var login: Login?
    private let place = Place()
    private let net = NWPathMonitor()
    private(set) var isReady = false

    init(start: URL?) {
        self.start = start
        super.init(nibName: nil, bundle: nil)
    }
    required init?(coder: NSCoder) { fatalError("not used") }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor(named: "Paper")
        let config = WKWebViewConfiguration()
        config.applicationNameForUserAgent = "GreatAukApp/1.0"
        config.allowsInlineMediaPlayback = true
        config.userContentController.addScriptMessageHandler(self, contentWorld: .page, name: "ga")
        web = WKWebView(frame: view.bounds, configuration: config)
        web.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        web.navigationDelegate = self
        web.uiDelegate = self
        web.isOpaque = false
        web.backgroundColor = view.backgroundColor
        web.scrollView.backgroundColor = view.backgroundColor
        web.scrollView.contentInsetAdjustmentBehavior = .never
        web.scrollView.bounces = false
        web.allowsBackForwardNavigationGestures = true
        #if DEBUG
        if #available(iOS 16.4, *) { web.isInspectable = true }
        #endif
        view.addSubview(web)
        place.moved = { [weak self] p in self?.call("_place", p) }
        net.pathUpdateHandler = { [weak self] path in
            let ok = path.status == .satisfied
            Task { @MainActor in if ok, self?.offline != nil { self?.retry() } }
        }
        net.start(queue: .main)
        Task {
            await tellPage()
            if let start, Self.inside(start) { web.load(URLRequest(url: start)) } else { loadHome() }
        }
    }

    private func loadHome() {
        // A quick action or a notification opened the app: go straight to that screen
        let link = Router.shared.take() ?? ""
        web.load(URLRequest(url: URL(string: home.absoluteString + link) ?? home))
    }

    private func retry() {
        if web.url != nil { web.reload() } else { loadHome() }
    }

    func open(_ url: URL) { if Self.inside(url) { web.load(URLRequest(url: url)) } }
    func go(_ link: String) { call("_link", link) }

    func cameBack() {
        guard web != nil else { return }
        Task { await tellPage() }
    }

    /// Pages that belong inside the app. Everything else opens in Safari or its own app.
    static func inside(_ url: URL) -> Bool {
        guard url.scheme == "https", url.host == host else { return false }
        return url.path == "/app" || url.path.hasPrefix("/app/") || url.path.hasPrefix("/j/") || url.path.hasPrefix("/oauth/") || url.path == "/join.php"
    }

    // MARK: what the page knows about this iPhone

    private func tellPage() async {
        let state: [String: Any] = ["perm": await Push.shared.permission(), "lockOn": AppLock.shared.on, "lockName": AppLock.shared.name]
        guard let json = Self.json(state), let file = Bundle.main.url(forResource: "bridge", withExtension: "js"), let js = try? String(contentsOf: file, encoding: .utf8) else { return }
        let content = web.configuration.userContentController
        content.removeAllUserScripts()
        content.addUserScript(WKUserScript(source: js.replacingOccurrences(of: "__HOST__", with: Self.host).replacingOccurrences(of: "__STATE__", with: json), injectionTime: .atDocumentStart, forMainFrameOnly: true))
        call("_set", state)
    }

    private static func json(_ v: Any) -> String? {
        guard let d = try? JSONSerialization.data(withJSONObject: v, options: [.fragmentsAllowed]) else { return nil }
        return String(data: d, encoding: .utf8)
    }

    private func call(_ name: String, _ value: Any) {
        guard web.url?.host == Self.host, let json = Self.json(value) else { return }
        web.evaluateJavaScript("window.GANative && GANative.\(name)(\(json)); null")
    }

    // MARK: what the page asks from this iPhone

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage, replyHandler reply: @escaping (Any?, String?) -> Void) {
        let from = message.frameInfo
        guard from.isMainFrame, from.securityOrigin.protocol == "https", from.securityOrigin.host == Self.host,
              let d = message.body as? [String: Any], let what = d["t"] as? String else { return reply(nil, "Not allowed") }
        switch what {
        case "ask": Task { reply(await Push.shared.ask(), nil) }
        case "address": Task { reply(await Push.shared.address(), nil) }
        case "badge": Push.shared.badge(d["n"] as? Int ?? 0); reply(nil, nil)
        case "buzz": UIImpactFeedbackGenerator(style: .medium).impactOccurred(); reply(nil, nil)
        case "print": sharePDF(); reply(nil, nil)
        case "place": Task { reply(await place.now(), nil) }
        case "watch": if d["on"] as? Bool == true { place.watch() } else { place.stop() }; reply(nil, nil)
        case "lock": Task { reply(await AppLock.shared.set(d["on"] as? Bool ?? false), nil); await tellPage() }
        case "settings": if let u = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(u) }; reply(nil, nil)
        case "login": Task { reply(await logIn(d), nil) }
        default: reply(nil, "Unknown")
        }
    }

    private func logIn(_ d: [String: Any]) async -> [String: String]? {
        guard let window = view.window, let state = d["state"] as? String, let nonce = d["nonce"] as? String else { return ["error": "Please try again."] }
        let login = Login(window: window)
        self.login = login
        defer { self.login = nil }
        if d["p"] as? String == "apple" { return await login.withApple(state: state, nonce: nonce) }
        guard let url = URL(string: d["url"] as? String ?? ""), url.scheme == "https", url.host == "accounts.google.com" else { return ["error": "Please try again."] }
        return await login.withGoogle(url: url, state: state)
    }

    /// "Save as PDF" and "Print": a real PDF in the iPhone's share window (Files, Mail, Print…)
    private func sharePDF() {
        let page = CGRect(x: 0, y: 0, width: 612, height: 792)
        let printer = UIPrintPageRenderer()
        printer.addPrintFormatter(web.viewPrintFormatter(), startingAtPageAt: 0)
        printer.setValue(page, forKey: "paperRect")
        printer.setValue(page.insetBy(dx: 36, dy: 36), forKey: "printableRect")
        let data = UIGraphicsPDFRenderer(bounds: page).pdfData { c in
            for i in 0..<max(1, printer.numberOfPages) {
                c.beginPage()
                printer.drawPage(at: i, in: page)
            }
        }
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("Great Auk.pdf")
        guard (try? data.write(to: file, options: [.atomic, .completeFileProtection])) != nil else { return }
        let share = UIActivityViewController(activityItems: [file], applicationActivities: nil)
        share.completionWithItemsHandler = { _, _, _, _ in try? FileManager.default.removeItem(at: file) }
        share.popoverPresentationController?.sourceView = view
        share.popoverPresentationController?.sourceRect = CGRect(x: view.bounds.midX, y: view.bounds.maxY - 40, width: 1, height: 1)
        present(share, animated: true)
    }

    // MARK: moving between pages

    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        guard let url = action.request.url else { return decisionHandler(.cancel) }
        if action.targetFrame?.isMainFrame == false || url.scheme == "about" || url.scheme == "blob" { return decisionHandler(.allow) }
        if Self.inside(url), action.targetFrame != nil { return decisionHandler(.allow) }
        outside(url)
        decisionHandler(.cancel)
    }

    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for action: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if let url = action.request.url { outside(url) }
        return nil
    }

    private func outside(_ url: URL) {
        if url.scheme == "https", url.host == Self.host {
            let safari = SFSafariViewController(url: url)
            safari.preferredControlTintColor = UIColor(named: "Auk")
            present(safari, animated: true)
        } else if ["https", "http", "tel", "mailto", "sms", "maps"].contains(url.scheme ?? "") {
            UIApplication.shared.open(url)
        }
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        offline?.removeFromSuperview()
        offline = nil
        isReady = webView.url?.path.hasPrefix("/app") == true
        // The page needs a moment to load who you are before it can open a screen
        if isReady { DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { if let link = Router.shared.take() { self.go(link) } } }
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) { failed(error) }
    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) { failed(error) }
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) { webView.reload() }

    private func failed(_ error: Error) {
        let e = error as NSError
        if e.code == NSURLErrorCancelled || (e.domain == "WebKitErrorDomain" && e.code == 102) { return }   // we opened it elsewhere
        guard offline == nil else { return }
        let v = OfflineView { [weak self] in self?.retry() }
        v.frame = view.bounds
        v.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(v)
        offline = v
    }
}

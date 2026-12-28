import UIKit
import WebKit

/// River's web UI, loaded from the embedded node into a web view.
@MainActor
final class RiverPage: NSObject, ObservableObject {
    enum Status: Equatable {
        case loading(String)
        case shown
        /// The last page stays visible while a new node starts.
        case reconnecting
        case failed(String, detail: String)
    }

    @Published private(set) var status = Status.loading("Starting Freenet")
    let webView: WKWebView

    /// River's website contract. The file is the one River is published with.
    private static let contractId: String = {
        let file = Bundle.main.url(forResource: "contract-id", withExtension: "txt")!
        return try! String(contentsOf: file, encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines)
    }()

    private var nodeOrigin: URL?
    /// The load for the running node. Reports about any other load are late.
    private var navigation: WKNavigation?

    /// River has opened on this phone, so the node stores its files and can
    /// serve them before it joins the network.
    private var hasOpened: Bool {
        get { UserDefaults.standard.bool(forKey: "riverOpened") }
        set { UserDefaults.standard.set(newValue, forKey: "riverOpened") }
    }

    override init() {
        let configuration = WKWebViewConfiguration()
        // WebKit zooms in when a text field with small text takes focus, and
        // stays zoomed. A maximum scale stops that; pinch zoom still works.
        configuration.userContentController.addUserScript(WKUserScript(
            source: """
                (function () {
                  var meta = document.querySelector('meta[name=viewport]') || document.createElement('meta');
                  meta.name = 'viewport';
                  meta.content = 'width=device-width, initial-scale=1, maximum-scale=1';
                  document.head.appendChild(meta);
                })();
                """,
            injectionTime: .atDocumentEnd, forMainFrameOnly: true))
        // The node's page opens links for River after a message between the two,
        // which WebKit does not count as a tap. `LinkPolicy` checks each link.
        configuration.preferences.javaScriptCanOpenWindowsAutomatically = true
        webView = WKWebView(frame: .zero, configuration: configuration)
        super.init()
        webView.navigationDelegate = self
        webView.uiDelegate = self
        webView.allowsBackForwardNavigationGestures = true
        #if DEBUG
        if #available(iOS 16.4, *) { webView.isInspectable = true }
        #endif
    }

    /// Bring the page in line with the node. The page's access to the node
    /// ends with each node, so every start loads it again.
    func follow(_ state: NodeHost.State, of host: NodeHost) async {
        switch state {
        case .stopped, .starting:
            navigation = nil
            webView.stopLoading()
            switch status {
            case .shown, .reconnecting: status = .reconnecting
            default: status = .loading("Starting Freenet")
            }
        case .failed(let reason):
            navigation = nil
            status = .failed("Freenet could not start.", detail: reason)
        case .running(let info):
            if !hasOpened {
                status = .loading("Connecting to the Freenet network. The first time can take a minute.")
                let joined = await host.waitForPeer()
                if Task.isCancelled { return }
                guard joined else {
                    status = .failed(
                        "Freenet could not reach the network.",
                        detail: "No peer answered within a minute. Some Wi-Fi networks block Freenet's traffic; "
                            + "mobile data may work.")
                    return
                }
            }
            do {
                let url = try host.url(ofContract: Self.contractId)
                if status != .reconnecting { status = .loading("Opening River") }
                nodeOrigin = URL(string: info.httpBase)
                navigation = webView.load(URLRequest(url: url))
            } catch {
                status = .failed("River could not open.", detail: "\(error)")
            }
        }
    }

    private func destination(of url: URL) -> LinkPolicy {
        nodeOrigin.map { LinkPolicy.destination(of: url, nodeOrigin: $0) } ?? .refused
    }
}

extension RiverPage: WKNavigationDelegate, WKUIDelegate {
    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction) async -> WKNavigationActionPolicy {
        // A link that asks for a new window goes to `createWebViewWith`.
        guard let frame = action.targetFrame, let url = action.request.url else { return .allow }
        // River runs in a frame of the node's page and may use these inside it.
        if !frame.isMainFrame, ["about", "blob"].contains(url.scheme) { return .allow }
        switch destination(of: url) {
        case .app:
            return .allow
        case .browser:
            if action.navigationType == .linkActivated { await UIApplication.shared.open(url) }
            return .cancel
        case .refused:
            return .cancel
        }
    }

    func webView(
        _ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
        for action: WKNavigationAction, windowFeatures: WKWindowFeatures
    ) -> WKWebView? {
        guard let url = action.request.url else { return nil }
        switch destination(of: url) {
        case .app: navigation = webView.load(URLRequest(url: url))
        case .browser: UIApplication.shared.open(url)
        case .refused: break
        }
        return nil
    }

    func webView(
        _ webView: WKWebView, decidePolicyFor response: WKNavigationResponse
    ) async -> WKNavigationResponsePolicy {
        guard response.isForMainFrame, let http = response.response as? HTTPURLResponse else { return .allow }
        guard http.statusCode < 400 else {
            status = .failed("River could not open.", detail: "The node answered with HTTP \(http.statusCode).")
            return .cancel
        }
        hasOpened = true
        return .allow
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        if navigation === self.navigation { status = .shown }
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        failed(navigation, error)
    }

    func webView(
        _ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error
    ) {
        failed(navigation, error)
    }

    private func failed(_ navigation: WKNavigation!, _ error: Error) {
        guard navigation === self.navigation else { return }
        // This class cancelled the load, or a newer one replaced it.
        let error = error as NSError
        let interruptedByPolicy = error.domain == "WebKitErrorDomain" && error.code == 102
        if error.code == NSURLErrorCancelled || interruptedByPolicy { return }
        status = .failed("River could not open.", detail: error.localizedDescription)
    }

    /// iOS ended the page's process, for example to free memory. Without a
    /// running node the next start loads the page anyway.
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        if status == .shown { navigation = webView.reload() }
    }
}

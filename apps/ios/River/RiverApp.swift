import SwiftUI
import WebKit

@main
struct RiverApp: App {
    @StateObject private var host = NodeHost()
    @StateObject private var page = RiverPage()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RiverScreen(host: host, page: page)
                .task(id: host.state) { await page.follow(host.state, of: host) }
        }
        .onChange(of: scenePhase) { host.scenePhaseChanged($0) }
        .onChange(of: host.isOnline) { isOnline in
            // The node retries a failed start itself; this is for a page that failed.
            if isOnline, case .running = host.state, case .failed = page.status { host.restart() }
        }
    }
}

struct RiverScreen: View {
    @ObservedObject var host: NodeHost
    @ObservedObject var page: RiverPage

    var body: some View {
        ZStack {
            WebView(webView: page.webView)
                // Not under the keyboard: River then keeps its text fields and
                // buttons above it.
                .ignoresSafeArea(.container, edges: .bottom)
                .allowsHitTesting(page.status == .shown)
                .opacity(page.status == .reconnecting ? 0.6 : 1)
            switch page.status {
            case .shown:
                if !host.isOnline { Pill(text: "Offline") }
            case .reconnecting:
                Pill(text: "Reconnecting")
            case .loading(let text):
                Cover {
                    ProgressView()
                    Text(text)
                }
            case .failed(let text, let detail):
                Cover {
                    Text(host.isOnline ? text : "You are offline. River opens when the network returns.")
                        .font(.headline)
                    Text(detail).font(.footnote).foregroundStyle(.secondary).textSelection(.enabled)
                    Button("Try again") { host.restart() }.buttonStyle(.bordered)
                }
            }
        }
    }
}

/// Fills the screen while there is no page to show.
private struct Cover<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        VStack(spacing: 16) { content }
            .multilineTextAlignment(.center)
            .padding(32)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color(uiColor: .systemBackground).ignoresSafeArea())
    }
}

/// A short note over the page.
private struct Pill: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.subheadline)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(.regularMaterial, in: Capsule())
            .frame(maxHeight: .infinity, alignment: .top)
            .padding(.top, 8)
            .allowsHitTesting(false)
    }
}

private struct WebView: UIViewRepresentable {
    let webView: WKWebView

    func makeUIView(context: Context) -> WKWebView { webView }
    func updateUIView(_ view: WKWebView, context: Context) {}
}

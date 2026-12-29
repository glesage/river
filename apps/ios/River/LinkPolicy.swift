import Foundation

/// Where a link that leaves the current page opens.
enum LinkPolicy {
    /// In the web view: a page the embedded node serves.
    case app
    /// In the app the phone uses for it, outside River.
    case browser
    case refused

    static func destination(of url: URL, nodeOrigin: URL) -> LinkPolicy {
        if url.scheme == nodeOrigin.scheme, url.host == nodeOrigin.host, url.port == nodeOrigin.port {
            return .app
        }
        // Messages come from other people: pass on only what a browser or mail
        // app handles, and nothing that reaches a server on this phone.
        if let host = url.host, isLoopback(host) { return .refused }
        return ["http", "https", "mailto"].contains(url.scheme?.lowercased()) ? .browser : .refused
    }

    private static func isLoopback(_ host: String) -> Bool {
        let host = host.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "[]."))
        return ["localhost", "::1", "::", "0.0.0.0"].contains(host)
            || host.hasSuffix(".localhost") || host.hasPrefix("127.") || host.hasPrefix("::ffff:")
    }
}

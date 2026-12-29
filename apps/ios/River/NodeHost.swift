import Network
import SwiftUI
import UIKit

/// Owns the embedded Freenet node and runs it while the app is on screen.
@MainActor
final class NodeHost: ObservableObject {
    enum State: Equatable {
        case stopped, starting
        case running(NodeInfo)
        case failed(String)
    }

    @Published private(set) var state = State.stopped
    @Published private(set) var isOnline = true

    private var node: MobileNode?

    /// The app is on screen, so the node should run.
    private var isWanted = false
    private var needsRestart = false
    /// Starts and stops the node until it matches the two flags above. Only
    /// one runs at a time, so a quick return to the app cannot start the node
    /// while it still stops.
    private var reconciler: Task<Void, Never>?

    private let pathMonitor = NWPathMonitor()
    private var link: NetworkLink?
    /// The link the current node started on.
    private var nodeLink: NetworkLink?
    private var linkSettling: Task<Void, Never>?

    init() {
        pathMonitor.pathUpdateHandler = { [weak self] path in
            let link = NetworkLink(path)
            MainActor.assumeIsolated { self?.linkChanged(to: link) }
        }
        pathMonitor.start(queue: .main)
    }

    // MARK: Lifecycle

    func scenePhaseChanged(_ phase: ScenePhase) {
        switch phase {
        case .active:
            isWanted = true
            reconcile()
        case .background:
            isWanted = false
            reconcile()
            finishInBackground()
        default:
            break
        }
    }

    /// Start a fresh node, also after a failed start.
    func restart() {
        needsRestart = true
        reconcile()
    }

    private var isRunning: Bool {
        if case .running = state { return true }
        return false
    }

    private func reconcile() {
        guard reconciler == nil else { return }
        reconciler = Task {
            while true {
                if isRunning, !isWanted || needsRestart {
                    await stop()
                } else if !isRunning, isWanted {
                    needsRestart = false
                    await start()
                    // Try a failed start again only when asked to.
                    if !isRunning, !needsRestart { break }
                } else {
                    break
                }
            }
            reconciler = nil
        }
    }

    private func start() async {
        state = .starting
        nodeLink = link
        do {
            let node = try node ?? makeNode()
            self.node = node
            let info = try await node.start()
            let status = node.status()
            state = status.state == .running ? .running(info) : .failed(status.lastError ?? "The node stopped.")
        } catch {
            state = .failed("\(error)")
        }
    }

    private func stop() async {
        // The page's connection to the node ends here, so tell it first.
        state = .stopped
        try? await node?.stop()
    }

    private func makeNode() throws -> MobileNode {
        let node = try MobileNode.withKeyStore(
            settings: NodeStorage.settings(preferredPort: preferredPort), keyStore: KeychainKeyStore())
        node.setListener(listener: ExitListener { [weak self] reason in
            // The node stopped by itself, not because of `stop`, and no newer
            // one runs by now.
            guard let self, self.isRunning, self.node?.status().state != .running else { return }
            self.state = .failed(reason)
        })
        return node
    }

    /// Ask iOS for the few seconds a stop takes, so the node closes its store.
    private func finishInBackground() {
        guard let reconciler else { return }
        let app = UIApplication.shared
        var task = UIBackgroundTaskIdentifier.invalid
        let end = { @MainActor @Sendable in
            app.endBackgroundTask(task)
            task = .invalid
        }
        task = app.beginBackgroundTask(withName: "Stop Freenet", expirationHandler: end)
        Task {
            await reconciler.value
            if task != .invalid { end() }
        }
    }

    // MARK: River

    /// The port is part of the page's origin, and web storage belongs to the
    /// origin, so every start asks for the same one. It is not Freenet's usual
    /// 7509: a simulator would take that from a node on the Mac.
    private var preferredPort: UInt16 {
        let saved = UserDefaults.standard.integer(forKey: "nodePort")
        if let port = UInt16(exactly: saved), port != 0 { return port }
        let port = UInt16.random(in: 49152...65000)
        UserDefaults.standard.set(Int(port), forKey: "nodePort")
        return port
    }

    /// Wait until the node has joined the network. False when it could not.
    func waitForPeer() async -> Bool {
        (try? await node?.waitForPeers(minPeers: 1, timeoutMs: 60_000)) != nil
    }

    func url(ofContract id: String) throws -> URL {
        guard let url = try (node?.webUrl(contractId: id)).flatMap(URL.init(string:)) else {
            throw URLError(.badURL)
        }
        return url
    }

    // MARK: Network changes

    private func linkChanged(to link: NetworkLink) {
        self.link = link
        isOnline = link != .offline
        // The node started before the first report.
        if nodeLink == nil { nodeLink = link }
        // Links flap while the phone moves from one to the other.
        linkSettling?.cancel()
        linkSettling = Task {
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            guard !Task.isCancelled, isWanted else { return }
            var startFailed = false
            if case .failed = state { startFailed = true }
            if NetworkPolicy.shouldRestart(startedOn: nodeLink, now: link, startFailed: startFailed) {
                restart()
            }
        }
    }
}

/// Receives node events on one of the node's own threads and hands an exit to
/// the main actor.
private final class ExitListener: NodeEventListener {
    private let onExit: @MainActor @Sendable (String) -> Void

    init(onExit: @escaping @MainActor @Sendable (String) -> Void) {
        self.onExit = onExit
    }

    func onEvent(event: NodeEvent) {
        guard case .exited(let reason) = event else { return }
        Task { @MainActor [onExit] in onExit(reason) }
    }
}

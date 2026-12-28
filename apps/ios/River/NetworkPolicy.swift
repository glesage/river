import Network

/// How the phone reaches the network.
enum NetworkLink {
    case offline, wifi, cellular, other

    init(_ path: NWPath) {
        if path.status != .satisfied {
            self = .offline
        } else if path.usesInterfaceType(.wifi) {
            self = .wifi
        } else if path.usesInterfaceType(.cellular) {
            self = .cellular
        } else {
            self = .other
        }
    }
}

enum NetworkPolicy {
    /// Whether a network change needs a fresh node.
    ///
    /// Core reconnects by itself when the same link drops and returns. It does
    /// not move its connections from Wi-Fi to cellular, still reports the old
    /// peers after the change, and cannot start at all with no network.
    static func shouldRestart(startedOn: NetworkLink?, now: NetworkLink, startFailed: Bool) -> Bool {
        guard now != .offline else { return false }
        if startFailed { return true }
        guard let startedOn else { return false }
        return startedOn != now
    }
}

import Foundation

/// The folders the embedded node keeps its files in.
///
/// None of them is backed up. The store holds the node's identity, and a
/// second phone restored from a backup would run as the same node.
enum NodeStorage {
    static func settings(preferredPort: UInt16) throws -> NodeSettings {
        // iOS may clear Caches when the phone runs low on space.
        let store = try folder(in: .applicationSupportDirectory)
        let caches = try folder(in: .cachesDirectory)
        return NodeSettings(
            dataDir: try subfolder("data", of: store),
            configDir: try subfolder("config", of: store),
            logDir: try subfolder("logs", of: caches),
            cacheDir: try subfolder("webapps", of: caches),
            mode: .network,
            preferredWsPort: preferredPort)
    }

    private static func folder(in directory: FileManager.SearchPathDirectory) throws -> URL {
        var folder = try FileManager.default
            .url(for: directory, in: .userDomainMask, appropriateFor: nil, create: true)
            .appendingPathComponent("freenet", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try folder.setResourceValues(values)
        return folder
    }

    private static func subfolder(_ name: String, of parent: URL) throws -> String {
        let folder = parent.appendingPathComponent(name, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder.path
    }
}

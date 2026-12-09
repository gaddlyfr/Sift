import Foundation

struct InstalledApp: Identifiable, Hashable, Sendable {
    var id: String { url.path }
    let url: URL
    let name: String
    let bundleID: String?
    let version: String?
    let lastUsedDate: Date?

    var isApple: Bool { bundleID.map(SafetyGuard.isAppleBundleID) ?? false }

    init(url: URL, name: String, bundleID: String?, version: String?, lastUsedDate: Date?) {
        self.url = url
        self.name = name
        self.bundleID = bundleID
        self.version = version
        self.lastUsedDate = lastUsedDate
    }

    init(metadata: AppMetadata) {
        self.init(url: metadata.url, name: metadata.name, bundleID: metadata.bundleID, version: metadata.version, lastUsedDate: metadata.lastUsedDate)
    }
}

/// Pozostałość po aplikacji w ~/Library.
struct Leftover: Identifiable, Hashable, Sendable {
    var id: String { url.path }
    let url: URL
    let location: String
    let size: Int64
    var isSelected = true
}

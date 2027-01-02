import SwiftUI

private struct TorrentStoreKey: EnvironmentKey {
    static var defaultValue: TorrentStore { MainActor.assumeIsolated { TorrentStore.shared } }
}

extension EnvironmentValues {
    /// Has a default on purpose. Table rows are updated once more while AppKit takes them
    /// down, without our environment, and a missing `@Environment(TorrentStore.self)` traps.
    var torrentStore: TorrentStore {
        get { self[TorrentStoreKey.self] }
        set { self[TorrentStoreKey.self] = newValue }
    }
}

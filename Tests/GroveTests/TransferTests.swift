import Foundation
import Network
import Testing
@testable import Grove

/// Tells the downloader where the sharer is, so two engines meet without internet.
/// The sharer gets an empty list: an engine that is given its own address drops both connections.
private final class LocalTracker: @unchecked Sendable {
    private let listener: NWListener
    let port: UInt16

    init(peerPort: UInt16) async throws {
        listener = try NWListener(using: .tcp, on: .any)
        let peer = Data([127, 0, 0, 1, UInt8(peerPort >> 8), UInt8(peerPort & 255)])
        listener.newConnectionHandler = { connection in
            connection.start(queue: .global())
            connection.receive(minimumIncompleteLength: 1, maximumLength: 8192) { request, _, _, _ in
                let isSharer = String(decoding: request ?? Data(), as: UTF8.self).contains("port=\(peerPort)&")
                let peers = isSharer ? Data() : peer
                let body = Data("d8:intervali5e5:peers\(peers.count):".utf8) + peers + Data("e".utf8)
                let reply = Data("HTTP/1.1 200 OK\r\nContent-Length: \(body.count)\r\nConnection: close\r\n\r\n".utf8) + body
                connection.send(content: reply, completion: .contentProcessed { _ in connection.cancel() })
            }
        }
        let listener = self.listener
        await withCheckedContinuation { (ready: CheckedContinuation<Void, Never>) in
            listener.stateUpdateHandler = { if case .ready = $0 { listener.stateUpdateHandler = nil; ready.resume() } }
            listener.start(queue: .global())
        }
        port = listener.port!.rawValue
    }

    deinit { listener.cancel() }
}

@MainActor
private func wait(_ seconds: Double = 25, until done: () -> Bool) async -> Bool {
    let end = Date().addingTimeInterval(seconds)
    while Date() < end {
        if done() { return true }
        try? await Task.sleep(for: .milliseconds(100))
    }
    return done()
}

@Suite(.serialized) @MainActor struct TransferTests {
    private func quiet(port: Int) -> AppSettings {
        var settings = AppSettings()
        settings.listenPort = port
        settings.enableDHT = false
        settings.enableLPD = false
        settings.enableUPnP = false
        settings.notifyOnCompletion = false
        settings.preventSleepWhileActive = false
        return settings
    }

    @Test func downloadStopsSharingSurvivesRestartAndCanShareAgain() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("grove-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let source = root.appendingPathComponent("source"), target = root.appendingPathComponent("target"), state = root.appendingPathComponent("state")
        for folder in [source, target, state] { try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true) }
        let content = Data((0..<3_000_000).map { UInt8(truncatingIfNeeded: $0 &* 31 ^ ($0 >> 9)) })
        try content.write(to: source.appendingPathComponent("sample.bin"))

        // The other side of the transfer.
        let tracker = try await LocalTracker(peerPort: 51877)
        let torrent = root.appendingPathComponent("sample.torrent").path
        try await LibtorrentEngine.createTorrent(
            sourcePath: source.appendingPathComponent("sample.bin").path, outputPath: torrent,
            trackers: "http://127.0.0.1:\(tracker.port)/announce", comment: "", isPrivate: false, pieceSizeBytes: 0
        )
        let seeder = LibtorrentEngine(stateDir: root.appendingPathComponent("seeder").path)
        try seeder.start(listenPort: 51877)
        defer { seeder.shutdown() }
        seeder.applySettings(quiet(port: 51877), proxyPassword: "", failClosed: false)
        _ = try await seeder.addTorrentFile(path: torrent, savePath: source.path, priorities: [], sequential: false)

        // The app's own store, with its data in a temporary folder.
        setenv("GROVE_STATE_DIR", state.path, 1)
        defer { unsetenv("GROVE_STATE_DIR") }
        var meta = GroveMetadata()
        meta.settings = quiet(port: 51878)
        meta.seedRulesMigrated = true
        GrovePaths.saveMetadata(meta)
        var store = TorrentStore()
        try await store.add(.init(source: torrent, savePath: target.path, category: "Tests"))
        let id = try #require(store.torrents.first?.id)
        await #expect(throws: TorrentStore.AddError.self) { try await store.add(.init(source: torrent, savePath: target.path)) }

        #expect(await wait { store.item(id)?.state == .completed }, "\(String(describing: store.item(id).map { ($0.state, $0.trackers, $0.peers) }))")
        #expect(try Data(contentsOf: target.appendingPathComponent("sample.bin")) == content)
        #expect((store.item(id)?.everDownloaded ?? 0) >= 3_000_000)
        #expect(store.activity.filter { !$0.isProblem }.count == 1)

        // Resume All respects the rule.
        store.resumeAll()
        try await Task.sleep(for: .seconds(2))
        #expect(store.item(id)?.state == .completed)

        // Quit and open again: still stopped, same date and category.
        let added = store.item(id)?.dateAdded
        store.shutdown()
        store = TorrentStore()
        #expect(await wait { store.item(id)?.state == .completed })
        #expect(store.item(id)?.category == "Tests" && store.item(id)?.dateAdded == added)
        #expect(store.activity.isEmpty)

        // Keep Sharing brings it back, and it stays on.
        store.setSeedRule(.keep, for: [id])
        #expect(await wait { store.item(id)?.state == .seeding })
        try await Task.sleep(for: .seconds(2))
        #expect(store.item(id)?.state == .seeding)

        // Removing keeps the file, and Undo restores everything.
        let undo = UndoManager()
        store.remove([id], undoManager: undo)
        try await Task.sleep(for: .milliseconds(1500))
        #expect(store.torrents.isEmpty && FileManager.default.fileExists(atPath: target.appendingPathComponent("sample.bin").path))
        undo.undo()
        #expect(await wait { store.item(id)?.state == .seeding })
        #expect(store.item(id)?.category == "Tests" && store.ownRule(for: id) == .keep)

        // Removed for good: it must not come back after a restart.
        store.remove([id], undoManager: nil)
        store.shutdown()
        store = TorrentStore()
        try await Task.sleep(for: .milliseconds(1500))
        #expect(store.torrents.isEmpty)
        store.shutdown()
    }

    @Test func sharingFromBeforeTheUpdateIsLeftAlone() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("grove-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let state = root.appendingPathComponent("state")
        try FileManager.default.createDirectory(at: state, withIntermediateDirectories: true)
        let file = root.appendingPathComponent("old.bin")
        try Data(repeating: 7, count: 400_000).write(to: file)
        let torrent = root.appendingPathComponent("old.torrent").path
        try await LibtorrentEngine.createTorrent(sourcePath: file.path, outputPath: torrent, trackers: "", comment: "", isPrivate: false, pieceSizeBytes: 0)

        // State left by the previous version: a torrent sharing and a file without rules.
        let old = LibtorrentEngine(stateDir: state.path)
        try old.start(listenPort: 51879)
        old.applySettings(quiet(port: 51879), proxyPassword: "", failClosed: false)
        let id = try await old.addTorrentFile(path: torrent, savePath: root.path, priorities: [], sequential: false)
        try await Task.sleep(for: .seconds(2))
        old.shutdown()

        setenv("GROVE_STATE_DIR", state.path, 1)
        defer { unsetenv("GROVE_STATE_DIR") }
        var meta = GroveMetadata()
        meta.settings = quiet(port: 51879)
        GrovePaths.saveMetadata(meta)
        let store = TorrentStore()
        #expect(await wait { store.item(id)?.state == .seeding })
        #expect(await wait(5) { store.ownRule(for: id) == .keep })
        try await Task.sleep(for: .seconds(2))
        #expect(store.item(id)?.state == .seeding && store.activity.isEmpty)
        store.shutdown()
    }
}

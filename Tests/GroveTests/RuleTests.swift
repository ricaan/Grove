import Foundation
import Testing
@testable import Grove

func makeItem(
    id: String = "a", state: TorrentState = .seeding, finished: Bool = true, everDownloaded: Int64 = 100,
    uploaded: Int64 = 0, size: Int64 = 100, seeding: Int64 = 0, queue: Int = -1, added: Date = .distantPast
) -> TorrentItem {
    TorrentItem(
        id: id, name: id, state: state, progress: finished ? 1 : 0.5, totalSize: size, downloadedBytes: size,
        uploadedBytes: uploaded, downloadRate: 0, uploadRate: 0, seedsConnected: 0, seedsTotal: 0, peersConnected: 0,
        peersTotal: 0, etaSeconds: nil, ratio: 0, queuePosition: queue, savePath: "/tmp", category: nil, dateAdded: added,
        sequentialDownload: false, downloadLimitKBps: 0, uploadLimitKBps: 0, isFinished: finished, everDownloaded: everDownloaded,
        seedingSeconds: seeding, errorMessage: nil, pieceCount: 1, pieceStates: [], files: [], trackers: [], peers: [], speedHistory: []
    )
}

@Suite struct SeedRuleTests {
    @Test func stopActsOnlyWhenFinished() {
        let rule = SeedRule(action: .stop)
        #expect(rule.shouldStop(makeItem(), isExplicit: false))
        #expect(!rule.shouldStop(makeItem(state: .downloading, finished: false), isExplicit: true))
    }

    @Test func keepNeverStops() {
        #expect(!SeedRule.keep.shouldStop(makeItem(uploaded: 10_000, seeding: 1_000_000), isExplicit: true))
    }

    @Test func ratioStopsAtTheLimit() {
        let rule = SeedRule(action: .ratio, ratio: 2)
        #expect(!rule.shouldStop(makeItem(uploaded: 199), isExplicit: false))
        #expect(rule.shouldStop(makeItem(uploaded: 200), isExplicit: false))
    }

    @Test func timeStopsAtTheLimit() {
        let rule = SeedRule(action: .time, minutes: 60)
        #expect(!rule.shouldStop(makeItem(seeding: 3599), isExplicit: false))
        #expect(rule.shouldStop(makeItem(seeding: 3600), isExplicit: false))
    }

    @Test func torrentsMadeHereFollowOnlyTheirOwnRule() {
        let made = makeItem(everDownloaded: 0, uploaded: 300)
        #expect(!SeedRule(action: .stop).shouldStop(made, isExplicit: false))
        #expect(SeedRule(action: .stop).shouldStop(made, isExplicit: true))
        #expect(SeedRule(action: .ratio, ratio: 2).shouldStop(made, isExplicit: true))
    }
}

@Suite struct ListTests {
    @Test func finishedTorrentsGoAfterTheQueueNewestFirst() {
        let items = [
            makeItem(id: "old", added: Date(timeIntervalSince1970: 1)), makeItem(id: "second", queue: 1),
            makeItem(id: "new", added: Date(timeIntervalSince1970: 2)), makeItem(id: "first", queue: 0)
        ]
        #expect(items.sorted(by: TorrentStore.queueOrder).map(\.id) == ["first", "second", "new", "old"])
    }

    @Test func queuedDownloadsAndFinishedOnesLandInTheRightFilter() {
        let waiting = makeItem(state: .queued, finished: false)
        #expect(SidebarItem.downloading.includes(waiting) && !SidebarItem.paused.includes(waiting))
        let done = makeItem(state: .completed)
        #expect(SidebarItem.done.includes(done) && !SidebarItem.sharing.includes(done) && !SidebarItem.paused.includes(done))
    }

    @Test func percentNeverRoundsUpToDone() {
        #expect(Formatters.percent(0.999).contains("99"))
    }
}

@Suite struct SettingsTests {
    private func decode(_ json: String) throws -> GroveMetadata {
        try JSONDecoder().decode(GroveMetadata.self, from: Data(json.utf8))
    }

    @Test func oldFileKeepsSettingsAndCategories() throws {
        let meta = try decode(#"{"settings":{"listenPort":6000,"proxyPassword":"old","maxActiveSeeds":9},"torrentCategories":{"abc":"Linux"}}"#)
        #expect(meta.settings.listenPort == 6000 && meta.settings.maxActiveSeeds == 9)
        #expect(meta.settings.enableDHT && meta.settings.seedAction == .stop)
        #expect(meta.settings.legacyProxyPassword == "old")
        #expect(meta.torrentCategories == ["abc": "Linux"] && !meta.seedRulesMigrated)
    }

    @Test func oldLimitSwitchesBecomeRules() throws {
        #expect(try decode(#"{"settings":{"enableSeedRatioLimit":true,"defaultSeedRatioLimit":3}}"#).settings.generalSeedRule == SeedRule(action: .ratio, ratio: 3, minutes: 1440))
        #expect(try decode(#"{"settings":{"enableSeedTimeLimit":true}}"#).settings.seedAction == .time)
    }

    @Test func oneBadValueDoesNotResetTheRest() throws {
        let meta = try decode(#"{"settings":{"listenPort":"x","maxActiveDownloads":7,"encryptionMode":"??"}}"#)
        #expect(meta.settings.listenPort == 51413 && meta.settings.maxActiveDownloads == 7 && meta.settings.encryptionMode == .enabled)
    }

    @Test func roundTripHasNoPassword() throws {
        var meta = GroveMetadata()
        meta.settings.seedAction = .keep
        meta.seedRules["a"] = SeedRule(action: .ratio, ratio: 1.5)
        let data = try JSONEncoder().encode(meta)
        #expect(!String(decoding: data, as: UTF8.self).contains("proxyPassword"))
        let back = try JSONDecoder().decode(GroveMetadata.self, from: data)
        #expect(back.settings == meta.settings && back.seedRules == meta.seedRules)
    }
}

@Suite struct TrashTests {
    /// Runs FileTrash with a stand-in for the Trash and returns what it asked to move.
    private func moved(_ files: [String], existing: [String]) throws -> [String] {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        for file in existing {
            let url = root.appendingPathComponent(file)
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data("x".utf8).write(to: url)
        }
        var result: [String] = []
        let failures = FileTrash.trash(files: files, in: root.path) { result.append($0.lastPathComponent) }
        #expect(failures == 0)
        return result.sorted()
    }

    @Test func wholeFolderOnlyWhenNothingElseIsInside() throws {
        #expect(try moved(["T/a", "T/b"], existing: ["T/a", "T/b"]) == ["T"])
        #expect(try moved(["T/a", "T/b"], existing: ["T/a", "T/b", "T/mine.txt"]) == ["a", "b"])
    }

    @Test func neverLeavesTheDownloadFolder() throws {
        #expect(try moved(["../../etc/hosts", ".."], existing: ["keep"]) == [])
    }
}

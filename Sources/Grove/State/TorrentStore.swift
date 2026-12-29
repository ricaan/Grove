import Foundation
import SwiftUI
import Observation

@MainActor
@Observable
final class TorrentStore {
    // Navigation & UI state
    var railSection: RailSection = .transfers
    var sidebarFilter: SidebarFilter = .all
    var searchQuery: String = ""
    var sortOrder: TorrentSortOrder = .queuePosition
    var sortAscending: Bool = true

    var selectedTorrentID: String?
    var showFlyoutDetail: Bool = false
    var showCommandPalette: Bool = false
    var showAddSheet: Bool = false
    var showCreateTorrentSheet: Bool = false
    var showSettingsSheet: Bool = false
    var pendingMagnetInput: String = ""
    var pendingTorrentFileURL: URL?
    var awaitingFileSelectionTorrentID: String?
    var isFailClosedActive: Bool = false
    private var pendingMetadataOnlyIDs = Set<String>()

    // Data
    var torrents: [TorrentItem] = []
    var rssFeeds: [RSSFeedItem] = []
    var rssRules: [RSSRuleItem] = []
    var alerts: [AlertNotificationItem] = []
    var settings: AppSettings = AppSettings() {
        didSet {
            if !isLoading {
                persistMetadata()
                let shouldFailClose = shouldEnforceFailClosed()
                isFailClosedActive = shouldFailClose
                engine?.applySettings(settings, failClosed: shouldFailClose)
                if oldValue.launchAtLogin != settings.launchAtLogin {
                    LaunchAtLoginManager.setEnabled(settings.launchAtLogin)
                }
            }
        }
    }

    // Engine state
    var engineConnected: Bool = false
    var engineStatusText: String = "Starting libtorrent…"
    var showingSamplePreview: Bool = false
    var availableInterfaces: [String] = ["Any"]

    private var engine: LibtorrentEngine?
    private var pollTask: Task<Void, Never>?
    private var sleepController = SleepAssertionController()
    private var metadata = GroveMetadataSidecar()
    private var speedHistoryMap: [String: [SpeedSample]] = [:]
    private var seenWatchFiles = Set<String>()
    private var lastWatchScan = Date.distantPast
    private var lastSaveTick = Date()
    private var vpnPausedByDrop = false
    private var isLoading = true

    init() {
        let loaded = GrovePaths.loadMetadata()
        self.metadata = loaded
        self.settings = loaded.settings
        self.rssFeeds = loaded.rssFeeds
        self.rssRules = loaded.rssRules
        self.seenWatchFiles = Set(loaded.seenWatchFiles)
        self.availableInterfaces = ["Any"] + NetworkInterfaces.activeNames()
        self.isLoading = false

        startEngine()
    }

    // MARK: - Engine Lifecycle

    func startEngine() {
        NotificationHelper.requestPermissionIfPossible()
        let stateDir = GrovePaths.appSupportDir.path
        let eng = LibtorrentEngine(stateDir: stateDir)
        do {
            try eng.start(listenPort: settings.listenPort)
            self.engine = eng
            self.engineConnected = true
            let failClosed = shouldEnforceFailClosed()
            self.isFailClosedActive = failClosed
            self.engineStatusText = failClosed
                ? "Fail-closed: \(settings.boundInterface) offline"
                : "libtorrent-rasterbar live"
            eng.applySettings(settings, failClosed: failClosed)
            startPollingLoop()
        } catch {
            self.engineConnected = false
            self.engineStatusText = "Engine error: \(error.localizedDescription)"
            self.torrents = SampleData.torrents()
            self.showingSamplePreview = true
            alerts.insert(
                AlertNotificationItem(
                    timestamp: Date(),
                    title: "libtorrent failed to start",
                    detail: error.localizedDescription,
                    isImportant: true
                ),
                at: 0
            )
        }
    }

    func shutdown() {
        pollTask?.cancel()
        pollTask = nil
        persistMetadata()
        sleepController.update(shouldPreventSleep: false)
        engine?.shutdown()
        engine = nil
    }

    private func startPollingLoop() {
        pollTask?.cancel()
        pollTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { break }
                await self.tick()
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }

    private func tick() async {
        guard let engine else { return }

        // 1. Apply scheduled alternate speed limits
        if settings.scheduleAltLimits {
            let hour = Calendar.current.component(.hour, from: Date())
            let inWindow: Bool
            if settings.altScheduleStartHour <= settings.altScheduleEndHour {
                inWindow = hour >= settings.altScheduleStartHour && hour < settings.altScheduleEndHour
            } else {
                inWindow = hour >= settings.altScheduleStartHour || hour < settings.altScheduleEndHour
            }
            if settings.useAltSpeedLimits != inWindow {
                settings.useAltSpeedLimits = inWindow
            }
        }

        // 2. Fail-closed VPN / bound interface drop protection
        if settings.pauseOnInterfaceDrop && !settings.boundInterface.isEmpty && settings.boundInterface != "Any" {
            let isUp = NetworkInterfaces.isInterfaceUp(settings.boundInterface)
            if !isUp && !vpnPausedByDrop {
                vpnPausedByDrop = true
                isFailClosedActive = true
                engineStatusText = "Fail-closed: \(settings.boundInterface) offline"
                engine.setFailClosed(true, boundInterface: settings.boundInterface, listenPort: settings.listenPort)
                alerts.insert(
                    AlertNotificationItem(
                        timestamp: Date(),
                        title: "VPN interface dropped — fail-closed",
                        detail: "\(settings.boundInterface) went offline. Session bound to loopback and paused.",
                        isImportant: true
                    ),
                    at: 0
                )
                if settings.notifyOnCompletion {
                    NotificationHelper.notify(title: "Grove fail-closed", body: "Bound interface \(settings.boundInterface) dropped — traffic halted.")
                }
            } else if isUp && vpnPausedByDrop {
                vpnPausedByDrop = false
                isFailClosedActive = false
                engineStatusText = "libtorrent-rasterbar live"
                engine.applySettings(settings, failClosed: false)
                alerts.insert(
                    AlertNotificationItem(
                        timestamp: Date(),
                        title: "VPN interface restored",
                        detail: "\(settings.boundInterface) is back online.",
                        isImportant: false
                    ),
                    at: 0
                )
            }
        }

        // 3. Watch folder scan every 5 seconds
        if settings.watchFolderEnabled && !settings.watchFolderPath.isEmpty,
           Date().timeIntervalSince(lastWatchScan) > 5 {
            lastWatchScan = Date()
            await scanWatchFolder()
        }

        // 4. Poll libtorrent snapshot
        if let payload = await engine.pollSnapshot() {
            applySnapshot(payload)
        }

        // 5. Sleep prevention assertion
        let shouldHoldSleep = settings.preventSleepWhileActive && torrents.contains { $0.state == .downloading || $0.state == .seeding }
        sleepController.update(shouldPreventSleep: shouldHoldSleep)

        // 6. Periodic fastresume & session save every 20s (not only on quit)
        if Date().timeIntervalSince(lastSaveTick) > 20 {
            lastSaveTick = Date()
            engine.saveStateAndResumeData()
            availableInterfaces = ["Any"] + NetworkInterfaces.activeNames()
        }
    }

    private func shouldEnforceFailClosed() -> Bool {
        guard settings.pauseOnInterfaceDrop else { return false }
        let iface = settings.boundInterface.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !iface.isEmpty && iface != "Any" else { return false }
        return !NetworkInterfaces.isInterfaceUp(iface)
    }

    private func applySnapshot(_ payload: BridgePollPayload) {
        let now = Date()
        var mapped: [TorrentItem] = []
        mapped.reserveCapacity(payload.torrents.count)

        for dto in payload.torrents {
            let state = TorrentState(rawValue: dto.state) ?? .paused
            var history = speedHistoryMap[dto.id] ?? []
            history.append(SpeedSample(timestamp: now, downloadRate: dto.downloadRate, uploadRate: dto.uploadRate))
            if history.count > 48 {
                history.removeFirst(history.count - 48)
            }
            speedHistoryMap[dto.id] = history

            let files = dto.files.map { f in
                TorrentFileEntry(
                    id: f.id,
                    path: f.path,
                    size: f.size,
                    downloaded: f.downloaded,
                    priority: FilePriority(rawValue: f.priority) ?? .normal
                )
            }
            let trackers = dto.trackers.map { t in
                TrackerEntry(
                    id: t.id,
                    url: t.url,
                    tier: t.tier,
                    status: t.status,
                    peers: t.seeds + t.leechers,
                    seeds: t.seeds,
                    leechers: t.leechers,
                    message: t.message
                )
            }
            let peers = dto.peers.map { p in
                PeerEntry(
                    id: p.id,
                    address: p.address,
                    client: p.client.isEmpty ? "Unknown" : p.client,
                    countryCode: "—",
                    downloadRate: p.downloadRate,
                    uploadRate: p.uploadRate,
                    progress: p.progress,
                    flags: ""
                )
            }

            let item = TorrentItem(
                id: dto.id,
                name: dto.name,
                state: state,
                progress: dto.progress,
                totalSize: dto.totalSize,
                downloadedBytes: dto.downloadedBytes,
                uploadedBytes: dto.uploadedBytes,
                downloadRate: dto.downloadRate,
                uploadRate: dto.uploadRate,
                seedsConnected: dto.seedsConnected,
                seedsTotal: dto.seedsTotal,
                peersConnected: dto.peersConnected,
                peersTotal: dto.peersTotal,
                etaSeconds: dto.etaSeconds >= 0 ? dto.etaSeconds : nil,
                ratio: dto.ratio,
                queuePosition: max(1, dto.queuePosition + 1),
                savePath: dto.savePath,
                category: metadata.torrentCategories[dto.id],
                tags: metadata.torrentTags[dto.id] ?? [],
                dateAdded: now,
                sequentialDownload: dto.sequential,
                downloadLimitKBps: dto.downloadLimitKBps,
                uploadLimitKBps: dto.uploadLimitKBps,
                seedRatioLimit: nil,
                seedTimeLimitMinutes: nil,
                errorMessage: dto.errorMessage.isEmpty ? nil : dto.errorMessage,
                isSample: false,
                pieceCount: dto.pieceCount,
                pieceStates: dto.pieces,
                files: files,
                trackers: trackers,
                peers: peers,
                speedHistory: history
            )
            mapped.append(item)
        }

        if !showingSamplePreview || !mapped.isEmpty {
            showingSamplePreview = false
            torrents = mapped
        }

        if let summary = mapped.first {
            GroveLog.write("applySnapshot count=\(mapped.count) first={id:\(summary.id.prefix(10)) state:\(summary.state.rawValue) prog:\(summary.progress) dl:\(summary.downloadedBytes) rate:\(summary.downloadRate) files:\(summary.files.count) prios:\(summary.files.map { $0.priority.rawValue }.prefix(5))}")
        }

        for ev in payload.events {
            if ev.title == "Metadata received" {
                let hash = ev.detail
                if pendingMetadataOnlyIDs.contains(hash) {
                    alerts.insert(
                        AlertNotificationItem(timestamp: now, title: "Choose files to download", detail: "Metadata ready for \(hash.prefix(10))…", isImportant: true),
                        at: 0
                    )
                    continue
                }
            }
            alerts.insert(
                AlertNotificationItem(timestamp: now, title: ev.title, detail: ev.detail, isImportant: ev.important),
                at: 0
            )
            if settings.notifyOnCompletion && ev.title.lowercased().contains("completed") {
                NotificationHelper.notify(title: "Download complete", body: ev.detail)
            }
        }

        // Open file picker once the snapshot actually contains the parsed file list
        if awaitingFileSelectionTorrentID == nil {
            if let ready = mapped.first(where: { pendingMetadataOnlyIDs.contains($0.id) && !$0.files.isEmpty }) {
                awaitingFileSelectionTorrentID = ready.id
            }
        }
    }

    private func scanWatchFolder() async {
        guard let engine else { return }
        let fm = FileManager.default
        guard let items = try? fm.contentsOfDirectory(atPath: settings.watchFolderPath) else { return }
        for file in items where file.lowercased().hasSuffix(".torrent") {
            let fullPath = (settings.watchFolderPath as NSString).appendingPathComponent(file)
            if seenWatchFiles.contains(fullPath) { continue }
            seenWatchFiles.insert(fullPath)
            do {
                _ = try await engine.addTorrentFile(path: fullPath, savePath: settings.defaultSavePath, priorities: [], sequential: false)
                alerts.insert(AlertNotificationItem(timestamp: Date(), title: "Watch folder added", detail: file, isImportant: false), at: 0)
                if settings.deleteTorrentFromWatchFolder {
                    try? fm.removeItem(atPath: fullPath)
                }
                persistMetadata()
            } catch {
                alerts.insert(AlertNotificationItem(timestamp: Date(), title: "Watch folder error", detail: error.localizedDescription, isImportant: true), at: 0)
            }
        }
    }

    private func persistMetadata() {
        metadata.settings = settings
        metadata.rssFeeds = rssFeeds
        metadata.rssRules = rssRules
        metadata.seenWatchFiles = Array(seenWatchFiles.suffix(200))
        GrovePaths.saveMetadata(metadata)
    }

    // MARK: - Derived Values

    var hasUnreadAlerts: Bool { alerts.contains { $0.isImportant } }

    var categories: [String] {
        let set = Set(torrents.compactMap(\.category))
        return Array(set).sorted()
    }

    var totalDownloadRate: Int64 { torrents.reduce(0) { $0 + $1.downloadRate } }
    var totalUploadRate: Int64 { torrents.reduce(0) { $0 + $1.uploadRate } }

    var activeTorrents: [TorrentItem] {
        torrents.filter { $0.state == .downloading || $0.state == .seeding || $0.state == .checking || $0.state == .fetchingMetadata }
    }

    var selectedTorrent: TorrentItem? {
        guard let id = selectedTorrentID else { return nil }
        return torrents.first { $0.id == id }
    }

    func count(for filter: SidebarFilter) -> Int {
        switch filter {
        case .all: return torrents.count
        case .downloading: return torrents.filter { $0.state == .downloading || $0.state == .fetchingMetadata || $0.state == .queued }.count
        case .seeding: return torrents.filter { $0.state == .seeding }.count
        case .completed: return torrents.filter { $0.state == .completed || $0.progress >= 1.0 }.count
        case .paused: return torrents.filter { $0.state == .paused || $0.state == .stopped }.count
        case .category(let name): return torrents.filter { $0.category == name }.count
        }
    }

    var filteredTorrents: [TorrentItem] {
        let base = torrents.filter { item in
            switch sidebarFilter {
            case .all: return true
            case .downloading: return item.state == .downloading || item.state == .fetchingMetadata || item.state == .queued
            case .seeding: return item.state == .seeding
            case .completed: return item.state == .completed || item.progress >= 1.0
            case .paused: return item.state == .paused || item.state == .stopped
            case .category(let name): return item.category == name
            }
        }

        let trimmed = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        let searched = trimmed.isEmpty ? base : base.filter { item in
            item.name.localizedCaseInsensitiveContains(trimmed)
                || (item.category?.localizedCaseInsensitiveContains(trimmed) ?? false)
                || item.tags.contains { $0.localizedCaseInsensitiveContains(trimmed) }
        }

        return searched.sorted { lhs, rhs in
            let result: Bool
            switch sortOrder {
            case .queuePosition: result = lhs.queuePosition < rhs.queuePosition
            case .name: result = lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
            case .progress: result = lhs.progress < rhs.progress
            case .downloadSpeed: result = lhs.downloadRate < rhs.downloadRate
            case .uploadSpeed: result = lhs.uploadRate < rhs.uploadRate
            case .size: result = lhs.totalSize < rhs.totalSize
            case .ratio: result = lhs.ratio < rhs.ratio
            case .dateAdded: result = lhs.dateAdded < rhs.dateAdded
            }
            return sortAscending ? result : !result
        }
    }

    // MARK: - Actions

    func pauseTorrent(_ id: String) {
        if let engine, !showingSamplePreview { engine.pause(id); return }
        guard let idx = torrents.firstIndex(where: { $0.id == id }) else { return }
        torrents[idx].state = .paused
        torrents[idx].downloadRate = 0
        torrents[idx].uploadRate = 0
    }

    func resumeTorrent(_ id: String) {
        if let engine, !showingSamplePreview { engine.resume(id); return }
        guard let idx = torrents.firstIndex(where: { $0.id == id }) else { return }
        torrents[idx].state = torrents[idx].progress >= 1.0 ? .seeding : .downloading
    }

    func stopTorrent(_ id: String) {
        pauseTorrent(id)
    }

    func forceRecheck(_ id: String) {
        if let engine, !showingSamplePreview { engine.recheck(id); return }
        guard let idx = torrents.firstIndex(where: { $0.id == id }) else { return }
        torrents[idx].state = .checking
    }

    func removeTorrent(_ id: String, deleteFiles: Bool) {
        if let engine, !showingSamplePreview {
            engine.remove(id, deleteFiles: deleteFiles)
            metadata.torrentCategories.removeValue(forKey: id)
            metadata.torrentTags.removeValue(forKey: id)
            speedHistoryMap.removeValue(forKey: id)
            persistMetadata()
        }
        torrents.removeAll { $0.id == id }
        if selectedTorrentID == id {
            selectedTorrentID = torrents.first?.id
            if selectedTorrentID == nil { showFlyoutDetail = false }
        }
    }

    func pauseAll() {
        if let engine, !showingSamplePreview { engine.pauseAll(); return }
        for item in torrents { pauseTorrent(item.id) }
    }

    func resumeAll() {
        if let engine, !showingSamplePreview { engine.resumeAll(); return }
        for item in torrents { resumeTorrent(item.id) }
    }

    func toggleAltSpeedLimits() {
        settings.useAltSpeedLimits.toggle()
        alerts.insert(
            AlertNotificationItem(
                timestamp: Date(),
                title: settings.useAltSpeedLimits ? "Alternate speed limits ON" : "Alternate speed limits OFF",
                detail: settings.useAltSpeedLimits
                    ? "↓ \(settings.altDownloadLimitKBps) KB/s · ↑ \(settings.altUploadLimitKBps) KB/s"
                    : "Using normal global speed limits.",
                isImportant: false
            ),
            at: 0
        )
    }

    func toggleSequential(_ id: String) {
        guard let idx = torrents.firstIndex(where: { $0.id == id }) else { return }
        let next = !torrents[idx].sequentialDownload
        torrents[idx].sequentialDownload = next
        if let engine, !showingSamplePreview {
            engine.setSequential(id, enabled: next)
        }
    }

    func setFilePriority(torrentID: String, fileID: Int, priority: FilePriority) {
        if let engine, !showingSamplePreview {
            engine.setFilePriority(torrentID, fileIndex: fileID, priority: priority.rawValue)
        }
        guard let tIdx = torrents.firstIndex(where: { $0.id == torrentID }),
              let fIdx = torrents[tIdx].files.firstIndex(where: { $0.id == fileID }) else { return }
        torrents[tIdx].files[fIdx].priority = priority
    }

    func moveQueue(torrentID: String, delta: Int) {
        if let engine, !showingSamplePreview {
            engine.queueMove(torrentID, delta: delta)
            return
        }
        guard let idx = torrents.firstIndex(where: { $0.id == torrentID }) else { return }
        torrents[idx].queuePosition = max(1, min(torrents.count, torrents[idx].queuePosition + delta))
    }

    func openAddSheet(magnet: String = "", fileURL: URL? = nil) {
        pendingMagnetInput = magnet
        pendingTorrentFileURL = fileURL
        showAddSheet = true
    }

    func addTorrent(source: String, savePath: String, category: String?, files: [TorrentFileEntry], sequential: Bool, startPaused: Bool = false, metadataOnly: Bool = false) async throws {
        guard let engine else {
            throw NSError(domain: "Grove", code: 1, userInfo: [NSLocalizedDescriptionKey: "Engine not initialized"])
        }
        let trimmed = source.trimmingCharacters(in: .whitespacesAndNewlines)
        GroveLog.write("addTorrent called source=\(trimmed.prefix(140)) metadataOnly=\(metadataOnly) startPaused=\(startPaused) savePath=\(savePath)")
        let hash: String
        if trimmed.lowercased().hasPrefix("magnet:") {
            hash = try await engine.addMagnet(trimmed, savePath: savePath, sequential: sequential, startPaused: startPaused, metadataOnly: metadataOnly)
            if torrents.contains(where: { $0.id.lowercased() == hash.lowercased() }) {
                GroveLog.write("addTorrent DUPLICATE detected for hash=\(hash)")
                throw NSError(domain: "Grove", code: 409, userInfo: [NSLocalizedDescriptionKey: "This torrent is already in your list."])
            }
            if metadataOnly {
                pendingMetadataOnlyIDs.insert(hash)
            }
            // Insert immediately so the UI shows "Fetching metadata" with zero delay
            let displayName = Self.magnetDisplayName(from: trimmed) ?? hash
            let placeholder = TorrentItem(
                id: hash,
                name: displayName,
                state: .fetchingMetadata,
                progress: 0,
                totalSize: 0,
                downloadedBytes: 0,
                uploadedBytes: 0,
                downloadRate: 0,
                uploadRate: 0,
                seedsConnected: 0,
                seedsTotal: 0,
                peersConnected: 0,
                peersTotal: 0,
                etaSeconds: nil,
                ratio: 0,
                queuePosition: torrents.count + 1,
                savePath: savePath,
                category: category,
                tags: [],
                dateAdded: Date(),
                sequentialDownload: sequential,
                downloadLimitKBps: 0,
                uploadLimitKBps: 0,
                seedRatioLimit: nil,
                seedTimeLimitMinutes: nil,
                errorMessage: nil,
                isSample: false,
                pieceCount: 0,
                pieceStates: [],
                files: [],
                trackers: [],
                peers: [],
                speedHistory: []
            )
            showingSamplePreview = false
            torrents.insert(placeholder, at: 0)
            selectedTorrentID = hash
        } else if trimmed.lowercased().hasPrefix("http://") || trimmed.lowercased().hasPrefix("https://"),
                  let url = URL(string: trimmed) {
            let (tempURL, _) = try await URLSession.shared.download(from: url)
            let localCopy = GrovePaths.appSupportDir.appendingPathComponent("\(UUID().uuidString).torrent")
            try? FileManager.default.moveItem(at: tempURL, to: localCopy)
            let prios = files.map { Int32($0.priority.rawValue) }
            hash = try await engine.addTorrentFile(path: localCopy.path, savePath: savePath, priorities: prios, sequential: sequential, startPaused: startPaused)
            try? FileManager.default.removeItem(at: localCopy)
        } else {
            let prios = files.map { Int32($0.priority.rawValue) }
            hash = try await engine.addTorrentFile(path: trimmed, savePath: savePath, priorities: prios, sequential: sequential, startPaused: startPaused)
        }

        if let category, !category.isEmpty {
            metadata.torrentCategories[hash] = category
            persistMetadata()
        }
        showingSamplePreview = false
        selectedTorrentID = hash
    }

    static func magnetDisplayName(from uri: String) -> String? {
        guard let comps = URLComponents(string: uri),
              let dn = comps.queryItems?.first(where: { $0.name == "dn" })?.value,
              !dn.isEmpty else { return nil }
        return dn.replacingOccurrences(of: "+", with: " ")
    }

    func confirmMagnetFileSelection(torrentID: String, priorities: [Int32]) {
        GroveLog.write("confirmMagnetFileSelection id=\(torrentID) prios=\(priorities.prefix(10))")
        pendingMetadataOnlyIDs.remove(torrentID)
        awaitingFileSelectionTorrentID = nil
        engine?.startWithPriorities(torrentID, priorities: priorities)
    }

    func loadSamplePreview() {
        showingSamplePreview = true
        torrents = SampleData.torrents()
        selectedTorrentID = torrents.first?.id
    }

    func clearSamplePreview() {
        showingSamplePreview = false
        torrents = []
        selectedTorrentID = nil
    }

    func markAlertsRead() {
        for i in alerts.indices { alerts[i].isImportant = false }
    }

    func handleExternalURL(_ url: URL) {
        if url.scheme?.lowercased() == "magnet" {
            openAddSheet(magnet: url.absoluteString)
        } else if url.pathExtension.lowercased() == "torrent" {
            openAddSheet(fileURL: url)
        }
    }
}

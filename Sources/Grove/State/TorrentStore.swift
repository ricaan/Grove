import AppKit
import Observation
import SwiftUI

@MainActor
@Observable
final class TorrentStore {
    static let shared = TorrentStore()

    // MARK: Interface state

    var sidebar: SidebarItem? = .all {
        didSet { if sidebar == .activity { markActivityRead() } }
    }
    var selection: Set<String> = []
    var searchQuery = ""
    var isSearching = false
    /// Empty means queue order.
    var sortOrder: [KeyPathComparator<TorrentItem>] = []
    var showAddSheet = false
    var showCreateSheet = false
    var pendingSource = ""
    var awaitingFileSelectionID: String?
    /// Torrents waiting for the user to confirm moving their files to the Trash.
    var pendingTrash: [TorrentItem] = []

    // MARK: Data

    private(set) var torrents: [TorrentItem] = []
    private(set) var activity: [ActivityItem] = []
    private(set) var engineError: String?
    private(set) var isTrafficBlocked = false
    private(set) var availableInterfaces: [String] = []

    var settings: AppSettings {
        didSet {
            guard settings != oldValue else { return }
            if settings.proxyKind.needsPassword && !oldValue.proxyKind.needsPassword && proxyPassword.isEmpty {
                proxyPassword = ProxyPassword.read()
            }
            persist()
            applyEngineSettings()
            if oldValue.launchAtLogin != settings.launchAtLogin {
                LaunchAtLoginManager.setEnabled(settings.launchAtLogin)
            }
        }
    }
    private(set) var proxyPassword = ""

    /// For MenuBarExtra, which writes the value back each time the scene updates. Saving an
    /// equal value would update the scene again, without end, until the app runs out of stack.
    var showsMenuBarIcon: Bool {
        get { settings.keepRunningInMenuBar }
        set { if newValue != settings.keepRunningInMenuBar { settings.keepRunningInMenuBar = newValue } }
    }

    @ObservationIgnored private var metadata: GroveMetadata
    @ObservationIgnored private var engine: LibtorrentEngine?
    @ObservationIgnored private var pollTask: Task<Void, Never>?
    @ObservationIgnored private let sleepController = SleepAssertionController()
    @ObservationIgnored private var speedHistory: [String: [SpeedSample]] = [:]
    @ObservationIgnored private var pendingMetadataIDs = Set<String>()
    /// Torrents that existed before sharing rules did and are still being checked.
    @ObservationIgnored private var legacyIDs: Set<String>?
    @ObservationIgnored private var removedIDs = Set<String>()
    @ObservationIgnored private var waitingSources: [String] = []
    @ObservationIgnored private var lastWatchScan = Date.distantPast
    @ObservationIgnored private var lastSave = Date()

    init() {
        metadata = GrovePaths.loadMetadata()
        settings = metadata.settings
        availableInterfaces = NetworkInterfaces.activeNames()
        #if DEBUG
        if ProcessInfo.processInfo.environment["GROVE_PREVIEW"] == "1" {
            torrents = SampleData.torrents()
            selection = Set(torrents.prefix(1).map(\.id))
            metadata.seedRules["debian-12-sample"] = .keep
            return
        }
        #endif
        loadProxyPassword()
        startEngine()
    }

    // MARK: - Engine lifecycle

    private func startEngine() {
        let engine = LibtorrentEngine(stateDir: GrovePaths.appSupportDir.path)
        do {
            try engine.start(listenPort: settings.listenPort)
        } catch {
            engineError = error.localizedDescription
            return
        }
        self.engine = engine
        engine.purgeRemoved()
        applyEngineSettings()
        pollTask = Task { [weak self] in
            while !Task.isCancelled {
                await self?.tick()
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }

    /// Runs to completion before the process ends, so nothing is lost on quit.
    func shutdown() {
        pollTask?.cancel()
        pollTask = nil
        persist()
        sleepController.update(shouldPreventSleep: false)
        engine?.shutdown()
        engine = nil
    }

    private func applyEngineSettings() {
        isTrafficBlocked = boundInterfaceIsDown
        engine?.applySettings(
            settings,
            proxyPassword: settings.proxyKind.needsPassword ? proxyPassword : "",
            failClosed: isTrafficBlocked
        )
    }

    private func loadProxyPassword() {
        if let legacy = settings.legacyProxyPassword {
            proxyPassword = legacy
            if ProxyPassword.save(legacy) {
                metadata.settings.legacyProxyPassword = nil
                settings = metadata.settings
                persist()
            }
        } else if settings.proxyKind.needsPassword {
            proxyPassword = ProxyPassword.read()
        }
    }

    func setProxyPassword(_ value: String) {
        guard value != proxyPassword else { return }
        proxyPassword = value
        if ProxyPassword.save(value) {
            settings.legacyProxyPassword = nil
        } else {
            report(String(localized: "The proxy password could not be saved"), String(localized: "Keychain refused it. Grove will use it until you quit."), problem: true)
        }
        applyEngineSettings()
    }

    private var boundInterfaceIsDown: Bool {
        settings.pauseOnInterfaceDrop && !NetworkInterfaces.isInterfaceUp(settings.boundInterface)
    }

    private func persist() {
        metadata.settings = settings
        metadata.seenWatchFiles = Array(metadata.seenWatchFiles.suffix(200))
        GrovePaths.saveMetadata(metadata)
    }

    // MARK: - Polling

    private func tick() async {
        guard let engine else { return }
        applySchedule()

        let isDown = boundInterfaceIsDown
        if isDown != isTrafficBlocked {
            applyEngineSettings()
            if isDown {
                let detail = String(localized: "\(settings.boundInterface) is offline. Grove stopped all traffic.")
                report(String(localized: "VPN disconnected"), detail, problem: true)
                Notifier.shared.post(title: String(localized: "VPN disconnected"), body: detail)
            } else {
                report(String(localized: "VPN connected again"), settings.boundInterface)
            }
        }

        if settings.watchFolderEnabled, !settings.watchFolderPath.isEmpty, Date().timeIntervalSince(lastWatchScan) > 5 {
            lastWatchScan = Date()
            await scanWatchFolder(engine)
        }

        if let payload = await engine.pollSnapshot() { apply(payload) }

        sleepController.update(shouldPreventSleep: settings.preventSleepWhileActive
            && torrents.contains { $0.state == .downloading || $0.state == .seeding })

        if Date().timeIntervalSince(lastSave) > 20 {
            lastSave = Date()
            engine.saveStateAndResumeData()
            availableInterfaces = NetworkInterfaces.activeNames()
        }
    }

    private func applySchedule() {
        guard settings.scheduleAltLimits else { return }
        let hour = Calendar.current.component(.hour, from: Date())
        let (start, end) = (settings.altScheduleStartHour, settings.altScheduleEndHour)
        let inWindow = start <= end ? (hour >= start && hour < end) : (hour >= start || hour < end)
        if settings.useAltSpeedLimits != inWindow { settings.useAltSpeedLimits = inWindow }
    }

    private func apply(_ payload: BridgePollPayload) {
        // A snapshot taken just before a removal must not bring the torrent back.
        let items = payload.torrents.filter { !removedIDs.contains($0.id) }.map(makeItem)
        removedIDs.formIntersection(payload.torrents.map(\.id))
        if items != torrents { torrents = items }

        for event in payload.events { handle(event) }
        migrateLegacySharing(items)
        for item in items where item.isFinished && legacyIDs?.contains(item.id) != true {
            finishIfNeeded(item)
        }

        if awaitingFileSelectionID == nil,
           let ready = items.first(where: { pendingMetadataIDs.contains($0.id) && !$0.files.isEmpty }) {
            awaitingFileSelectionID = ready.id
        }
    }

    private func makeItem(_ dto: BridgeTorrentDTO) -> TorrentItem {
        var history = speedHistory[dto.id] ?? []
        history.append(SpeedSample(timestamp: Date(), downloadRate: dto.downloadRate, uploadRate: dto.uploadRate))
        history.removeFirst(max(0, history.count - 60))
        speedHistory[dto.id] = history

        return TorrentItem(
            id: dto.id,
            name: dto.name,
            state: TorrentState(rawValue: dto.state) ?? .paused,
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
            queuePosition: dto.queuePosition,
            savePath: dto.savePath,
            category: metadata.torrentCategories[dto.id],
            dateAdded: Date(timeIntervalSince1970: TimeInterval(dto.addedTime)),
            sequentialDownload: dto.sequential,
            downloadLimitKBps: dto.downloadLimitKBps,
            uploadLimitKBps: dto.uploadLimitKBps,
            isFinished: dto.isFinished,
            everDownloaded: dto.everDownloaded,
            seedingSeconds: dto.seedingSeconds,
            errorMessage: dto.errorMessage.isEmpty ? nil : dto.errorMessage,
            pieceCount: dto.pieceCount,
            pieceStates: dto.pieces,
            files: dto.files.map {
                TorrentFileEntry(id: $0.id, path: $0.path, size: $0.size, downloaded: $0.downloaded, priority: FilePriority(engineValue: $0.priority))
            },
            trackers: dto.trackers.map {
                TrackerEntry(id: $0.id, url: $0.url, tier: $0.tier, status: $0.status, peers: $0.seeds + $0.leechers, seeds: $0.seeds, leechers: $0.leechers, message: $0.message)
            },
            peers: dto.peers.map {
                PeerEntry(id: $0.id, address: $0.address, client: $0.client.isEmpty ? String(localized: "Unknown app") : $0.client, countryCode: "", downloadRate: $0.downloadRate, uploadRate: $0.uploadRate, progress: $0.progress, flags: "")
            },
            speedHistory: history
        )
    }

    private func handle(_ event: BridgeEventDTO) {
        let name = torrents.first { $0.id == event.id }?.name ?? ""
        switch event.kind {
        case "moved": report(String(localized: "Files moved"), name)
        case "moveFailed": report(String(localized: "“\(name)” could not be moved"), event.detail, problem: true)
        case "error": report(String(localized: "Problem with “\(name)”"), event.detail, problem: true)
        default: break
        }
    }

    // MARK: - Finishing and sharing

    /// Torrents already sharing before this version keep doing so until the user changes them.
    private func migrateLegacySharing(_ items: [TorrentItem]) {
        guard !metadata.seedRulesMigrated else { return }
        var pending = legacyIDs ?? Set(items.map(\.id))
        for id in pending {
            guard let item = items.first(where: { $0.id == id }) else { pending.remove(id); continue }
            guard item.state != .checking else { continue }
            if item.isFinished {
                metadata.completed.insert(id)
                if item.state != .completed { metadata.seedRules[id] = metadata.seedRules[id] ?? .keep }
            }
            pending.remove(id)
        }
        legacyIDs = pending
        if pending.isEmpty {
            legacyIDs = nil
            metadata.seedRulesMigrated = true
            persist()
        }
    }

    private func finishIfNeeded(_ item: TorrentItem) {
        let rule = seedRule(for: item.id)
        let isSharing = item.state == .seeding || item.state == .queued
        let stops = isSharing && rule.shouldStop(item, isExplicit: hasOwnRule(item.id))

        if metadata.completed.insert(item.id).inserted {
            persist()
            // Torrents created here are complete from the start: nothing was downloaded.
            if item.everDownloaded > 0 { announce(item, stopped: stops) }
        } else if stops {
            report(String(localized: "Stopped sharing"), item.name)
        }
        if stops { engine?.stopSharing(item.id) }
    }

    private func announce(_ item: TorrentItem, stopped: Bool) {
        var folder = item.savePath
        if settings.moveOnCompletion, !settings.moveCompletedPath.isEmpty, settings.moveCompletedPath != item.savePath {
            folder = settings.moveCompletedPath
            engine?.moveStorage(item.id, to: folder)
        }
        let place = FileManager.default.displayName(atPath: folder)
        let body = stopped
            ? String(localized: "“\(item.name)” is in \(place). It is no longer shared.")
            : String(localized: "“\(item.name)” is in \(place).")
        report(String(localized: "Download finished"), body)
        if settings.notifyOnCompletion {
            Notifier.shared.post(title: String(localized: "Download finished"), body: body, torrentID: item.id, stopped: stopped)
        }
    }

    /// The rule set for this torrent alone, or nil when it follows the general one.
    func ownRule(for id: String) -> SeedRule? {
        _ = rulesVersion // the rules live in `metadata`, which is not observed
        return metadata.seedRules[id]
    }

    func hasOwnRule(_ id: String) -> Bool { ownRule(for: id) != nil }

    func seedRule(for id: String) -> SeedRule { ownRule(for: id) ?? settings.generalSeedRule }

    /// What really applies while sharing: torrents made here ignore the general rule.
    func sharingRule(for item: TorrentItem) -> SeedRule {
        ownRule(for: item.id) ?? (item.everDownloaded > 0 ? settings.generalSeedRule : .keep)
    }

    /// Pass nil to follow the general rule again.
    func setSeedRule(_ rule: SeedRule?, for ids: Set<String>) {
        for id in ids {
            metadata.seedRules[id] = rule
            if let item = item(id), item.state == .completed,
               !seedRule(for: id).shouldStop(item, isExplicit: rule != nil) {
                engine?.resume(id)
            }
        }
        rulesVersion += 1
        persist()
    }
    private var rulesVersion = 0

    // MARK: - Derived values

    func item(_ id: String) -> TorrentItem? { torrents.first { $0.id == id } }

    var selectedItems: [TorrentItem] { torrents.filter { selection.contains($0.id) } }

    var categories: [String] { Set(torrents.compactMap(\.category)).sorted() }

    var totalDownloadRate: Int64 { torrents.reduce(0) { $0 + $1.downloadRate } }
    var totalUploadRate: Int64 { torrents.reduce(0) { $0 + $1.uploadRate } }
    var activeTorrents: [TorrentItem] { torrents.filter(\.isActive) }
    var unreadProblems: Int { activity.filter { $0.isProblem && !$0.isRead }.count }

    func count(for item: SidebarItem) -> Int { torrents.filter(item.includes).count }

    var visibleTorrents: [TorrentItem] {
        let query = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        let items = torrents.filter { item in
            (sidebar ?? .all).includes(item)
                && (query.isEmpty || item.name.localizedCaseInsensitiveContains(query)
                    || item.category?.localizedCaseInsensitiveContains(query) == true)
        }
        return sortOrder.isEmpty ? items.sorted(by: Self.queueOrder) : items.sorted(using: sortOrder)
    }

    /// Finished torrents have no queue position (-1) and go last, newest first.
    static func queueOrder(_ a: TorrentItem, _ b: TorrentItem) -> Bool {
        switch (a.queuePosition >= 0, b.queuePosition >= 0) {
        case (true, true): return a.queuePosition < b.queuePosition
        case (true, false): return true
        case (false, true): return false
        case (false, false): return (a.dateAdded, a.id) > (b.dateAdded, b.id)
        }
    }

    // MARK: - Actions

    func pause(_ ids: Set<String>) {
        for id in ids {
            guard let item = item(id), !item.isPaused else { continue }
            if item.isFinished {
                // An explicit choice, so Resume All does not undo it.
                metadata.seedRules[id] = SeedRule(action: .stop)
                engine?.stopSharing(id)
            } else {
                engine?.pause(id)
            }
        }
        rulesVersion += 1
        persist()
    }

    func resume(_ ids: Set<String>) {
        for id in ids {
            guard let item = item(id), item.isPaused else { continue }
            if item.isFinished { metadata.seedRules[id] = .keep }
            engine?.resume(id)
        }
        rulesVersion += 1
        persist()
    }

    func pauseAll() { torrents.filter { !$0.isPaused }.forEach { engine?.pause($0.id) } }

    /// Leaves alone torrents that stopped sharing on purpose.
    func resumeAll() {
        for item in torrents where item.isPaused && !seedRule(for: item.id).shouldStop(item, isExplicit: hasOwnRule(item.id)) {
            engine?.resume(item.id)
        }
    }

    func recheck(_ ids: Set<String>) { ids.forEach { engine?.recheck($0) } }

    func setSequential(_ on: Bool, for id: String) { engine?.setSequential(id, enabled: on) }

    func setFilePriority(torrentID: String, fileID: Int, priority: FilePriority) {
        engine?.setFilePriority(torrentID, fileIndex: fileID, priority: priority.rawValue)
        // More files to get means it is not finished any more.
        if priority != .skip, let file = item(torrentID)?.files.first(where: { $0.id == fileID }), file.progress < 1 {
            metadata.completed.remove(torrentID)
            if item(torrentID)?.state == .completed { engine?.resume(torrentID) }
            persist()
        }
    }

    func setCategory(_ category: String?, for ids: Set<String>) {
        for id in ids {
            metadata.torrentCategories[id] = category
            if let index = torrents.firstIndex(where: { $0.id == id }) { torrents[index].category = category }
        }
        persist()
    }

    func moveInQueue(_ id: String, by delta: Int) { engine?.queueMove(id, delta: delta) }

    /// Drop from the list. `index` refers to `visibleTorrents`, which must be in queue order.
    func moveInQueue(_ id: String, toVisibleIndex index: Int) {
        guard sortOrder.isEmpty, let item = item(id), item.queuePosition >= 0 else { return }
        let others = visibleTorrents
        let target = index < others.count ? others[index].queuePosition : -1
        let last = (torrents.map(\.queuePosition).max() ?? 0)
        // Removing the item first shifts everything after it up by one.
        let position = target < 0 ? last : (target > item.queuePosition ? target - 1 : target)
        engine?.queueSet(id, position: position)
    }

    func showInFinder(_ ids: Set<String>) {
        let urls = torrents.filter { ids.contains($0.id) }.map { item -> URL in
            let folder = URL(fileURLWithPath: item.savePath, isDirectory: true)
            let first = item.files.first?.path.split(separator: "/").first.map(String.init) ?? item.name
            let file = folder.appendingPathComponent(first)
            return FileManager.default.fileExists(atPath: file.path) ? file : folder
        }
        if !urls.isEmpty { NSWorkspace.shared.activateFileViewerSelecting(urls) }
    }

    // MARK: - Removing

    /// Takes torrents off the list and leaves their files alone. Can be undone.
    func remove(_ ids: Set<String>, undoManager: UndoManager?) {
        guard !ids.isEmpty else { return }
        let categories = metadata.torrentCategories.filter { ids.contains($0.key) }
        let rules = metadata.seedRules.filter { ids.contains($0.key) }
        let completed = metadata.completed.intersection(ids)
        // The saved copy can be older than the last Resume.
        let running = torrents.filter { ids.contains($0.id) && !$0.isPaused }.map(\.id)
        forget(ids, deletePartFile: false)
        undoManager?.registerUndo(withTarget: self) { store in
            MainActor.assumeIsolated {
                store.metadata.torrentCategories.merge(categories) { $1 }
                store.metadata.seedRules.merge(rules) { $1 }
                store.metadata.completed.formUnion(completed)
                store.removedIDs.subtract(ids)
                ids.forEach { store.engine?.restore($0) }
                running.forEach { store.engine?.resume($0) }
                store.persist()
                undoManager?.registerUndo(withTarget: store) { store in
                    MainActor.assumeIsolated { store.remove(ids, undoManager: undoManager) }
                }
            }
        }
        undoManager?.setActionName(String(localized: "Remove from List"))
    }

    func askToTrash(_ ids: Set<String>) { pendingTrash = torrents.filter { ids.contains($0.id) } }

    func trash(_ items: [TorrentItem]) {
        forget(Set(items.map(\.id)), deletePartFile: true)
        Task {
            // libtorrent closes its files in the background after a removal.
            try? await Task.sleep(for: .seconds(1))
            for item in items {
                let paths = item.files.map(\.path)
                let failures = await Task.detached { FileTrash.trash(files: paths, in: item.savePath) }.value
                if failures > 0 {
                    report(String(localized: "Some files could not be moved to the Trash"), item.name, problem: true)
                }
            }
        }
    }

    private func forget(_ ids: Set<String>, deletePartFile: Bool) {
        for id in ids {
            engine?.remove(id, deletePartFile: deletePartFile)
            metadata.torrentCategories[id] = nil
            metadata.seedRules[id] = nil
            metadata.completed.remove(id)
            speedHistory[id] = nil
            pendingMetadataIDs.remove(id)
        }
        removedIDs.formUnion(ids)
        torrents.removeAll { ids.contains($0.id) }
        selection.subtract(ids)
        persist()
    }

    // MARK: - Adding

    func openAddSheet(source: String = "") {
        if showAddSheet {
            if !source.isEmpty { waitingSources.append(source) }
            return
        }
        pendingSource = source
        showAddSheet = true
    }

    /// Several files can arrive at once. Each gets its own turn in the sheet.
    func addSheetClosed() {
        pendingSource = ""
        if !waitingSources.isEmpty { openAddSheet(source: waitingSources.removeFirst()) }
    }

    func handleExternalURL(_ url: URL) {
        if url.scheme?.lowercased() == "magnet" {
            openAddSheet(source: url.absoluteString)
        } else if url.isFileURL, url.pathExtension.lowercased() == "torrent" {
            openAddSheet(source: url.path)
        }
    }

    struct AddRequest {
        var source: String
        var savePath: String
        var category: String?
        var priorities: [Int32] = []
        var sequential = false
        var startPaused = false
        var chooseFilesLater = false
        /// nil follows the general rule.
        var seedRule: SeedRule?
    }

    enum AddError: LocalizedError {
        case engineOffline, duplicate, badDownload

        var errorDescription: String? {
            switch self {
            case .engineOffline: return String(localized: "Grove’s download engine is not running.")
            case .duplicate: return String(localized: "This torrent is already in your list.")
            case .badDownload: return String(localized: "That address did not return a torrent file.")
            }
        }
    }

    func add(_ request: AddRequest) async throws {
        guard let engine else { throw AddError.engineOffline }
        let source = request.source.trimmingCharacters(in: .whitespacesAndNewlines)
        let known = Set(torrents.map(\.id))
        let isMagnet = source.lowercased().hasPrefix("magnet:")
        let id: String

        if isMagnet {
            id = try await engine.addMagnet(source, savePath: request.savePath, sequential: request.sequential, startPaused: request.startPaused, metadataOnly: request.chooseFilesLater)
        } else if let url = URL(string: source), ["http", "https"].contains(url.scheme?.lowercased()) {
            let (temporary, response) = try await URLSession.shared.download(from: url)
            defer { try? FileManager.default.removeItem(at: temporary) }
            guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw AddError.badDownload }
            id = try await engine.addTorrentFile(path: temporary.path, savePath: request.savePath, priorities: request.priorities, sequential: request.sequential, startPaused: request.startPaused)
        } else {
            id = try await engine.addTorrentFile(path: source, savePath: request.savePath, priorities: request.priorities, sequential: request.sequential, startPaused: request.startPaused)
        }
        guard !known.contains(id) else { throw AddError.duplicate }

        removedIDs.remove(id)
        if isMagnet && request.chooseFilesLater { pendingMetadataIDs.insert(id) }
        if let category = request.category, !category.isEmpty { metadata.torrentCategories[id] = category }
        if let rule = request.seedRule { metadata.seedRules[id] = rule }
        metadata.completed.remove(id)
        persist()
        if sidebar == nil || sidebar == .activity { sidebar = .all }
        selection = [id]
        Notifier.shared.requestPermission()
        if let payload = await engine.pollSnapshot() { apply(payload) }
    }

    func chooseFiles(torrentID: String, priorities: [Int32]) {
        pendingMetadataIDs.remove(torrentID)
        awaitingFileSelectionID = nil
        engine?.startWithPriorities(torrentID, priorities: priorities)
    }

    /// Closing the sheet leaves the torrent in the list, paused, until files are picked.
    func postponeFileChoice() {
        if let id = awaitingFileSelectionID { pendingMetadataIDs.remove(id) }
        awaitingFileSelectionID = nil
    }

    private func scanWatchFolder(_ engine: LibtorrentEngine) async {
        let folder = settings.watchFolderPath
        guard let names = try? FileManager.default.contentsOfDirectory(atPath: folder) else { return }
        for name in names where name.lowercased().hasSuffix(".torrent") {
            let path = (folder as NSString).appendingPathComponent(name)
            guard !metadata.seenWatchFiles.contains(path) else { continue }
            metadata.seenWatchFiles.append(path)
            do {
                _ = try await engine.addTorrentFile(path: path, savePath: settings.defaultSavePath, priorities: [], sequential: false)
                report(String(localized: "Added from the watched folder"), name)
                if settings.deleteTorrentFromWatchFolder {
                    try? FileManager.default.trashItem(at: URL(fileURLWithPath: path), resultingItemURL: nil)
                }
            } catch {
                report(String(localized: "“\(name)” could not be added"), error.localizedDescription, problem: true)
            }
            persist()
        }
    }

    // MARK: - Activity

    func report(_ title: String, _ detail: String, problem: Bool = false) {
        activity.insert(ActivityItem(title: title, detail: detail, isProblem: problem, isRead: sidebar == .activity), at: 0)
        activity.removeLast(max(0, activity.count - 200))
    }

    private func markActivityRead() {
        for index in activity.indices { activity[index].isRead = true }
    }
}

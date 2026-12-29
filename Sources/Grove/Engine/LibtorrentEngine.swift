import Foundation
import GroveBridge

// MARK: - Snapshot DTOs decoded from GroveBridge JSON

struct BridgePollPayload: Decodable, Sendable {
    let torrents: [BridgeTorrentDTO]
    let events: [BridgeEventDTO]
}

struct BridgeEventDTO: Decodable, Sendable {
    let title: String
    let detail: String
    let important: Bool
}

struct BridgeTorrentDTO: Decodable, Sendable {
    let id: String
    let name: String
    let state: String
    let progress: Double
    let totalSize: Int64
    let downloadedBytes: Int64
    let uploadedBytes: Int64
    let downloadRate: Int64
    let uploadRate: Int64
    let seedsConnected: Int
    let seedsTotal: Int
    let peersConnected: Int
    let peersTotal: Int
    let etaSeconds: Int64
    let ratio: Double
    let queuePosition: Int
    let savePath: String
    let sequential: Bool
    let downloadLimitKBps: Int
    let uploadLimitKBps: Int
    let errorMessage: String
    let pieceCount: Int
    let pieces: [UInt8]
    let files: [BridgeFileDTO]
    let trackers: [BridgeTrackerDTO]
    let peers: [BridgePeerDTO]
}

struct BridgeFileDTO: Decodable, Sendable {
    let id: Int
    let path: String
    let size: Int64
    let downloaded: Int64
    let priority: Int
}

struct BridgeTrackerDTO: Decodable, Sendable {
    let id: String
    let url: String
    let tier: Int
    let status: String
    let seeds: Int
    let leechers: Int
    let message: String
}

struct BridgePeerDTO: Decodable, Sendable {
    let id: String
    let address: String
    let client: String
    let downloadRate: Int64
    let uploadRate: Int64
    let progress: Double
}

struct BridgeInspectPayload: Decodable, Sendable {
    let name: String
    let totalSize: Int64
    let pieceCount: Int
    let files: [BridgeInspectFileDTO]
}

struct BridgeInspectFileDTO: Decodable, Sendable {
    let id: Int
    let path: String
    let size: Int64
}

// MARK: - Swift Wrapper over C-ABI GroveBridge

final class LibtorrentEngine: @unchecked Sendable {
    private let queue = DispatchQueue(label: "app.grove.libtorrent-engine", qos: .utility)
    private var session: OpaquePointer?
    private let stateDir: String

    init(stateDir: String) {
        self.stateDir = stateDir
    }

    deinit {
        shutdown()
    }

    func start(listenPort: Int) throws {
        var initError: Error?
        queue.sync {
            var errBuf = [CChar](repeating: 0, count: 512)
            let ptr = stateDir.withCString { dirPtr in
                grove_session_create(dirPtr, Int32(listenPort), &errBuf, errBuf.count)
            }
            if let ptr {
                self.session = ptr
            } else {
                let msg = String(cString: errBuf)
                initError = NSError(domain: "GroveEngine", code: 1, userInfo: [NSLocalizedDescriptionKey: msg.isEmpty ? "Failed to initialize libtorrent session" : msg])
            }
        }
        if let initError { throw initError }
    }

    func shutdown() {
        queue.sync {
            guard let s = self.session else { return }
            grove_session_request_resume_data(s)
            grove_session_save_state(s, stateDir)
            grove_session_destroy(s)
            self.session = nil
        }
    }

    func saveStateAndResumeData() {
        queue.async {
            guard let s = self.session else { return }
            grove_session_request_resume_data(s)
            grove_session_save_state(s, self.stateDir)
        }
    }

    func applySettings(_ settings: AppSettings, failClosed: Bool = false) {
        queue.async {
            guard let s = self.session else { return }
            let encInt: Int32
            switch settings.encryptionMode {
            case .enabled: encInt = 0
            case .forced: encInt = 1
            case .disabled: encInt = 2
            }

            let proxyInt: Int32
            switch settings.proxyKind {
            case .none: proxyInt = 0
            case .socks5: proxyInt = 1
            case .socks5Auth: proxyInt = 2
            case .http: proxyInt = 3
            case .httpAuth: proxyInt = 4
            }

            let dlLimit = settings.useAltSpeedLimits ? settings.altDownloadLimitKBps : settings.globalDownloadLimitKBps
            let ulLimit = settings.useAltSpeedLimits ? settings.altUploadLimitKBps : settings.globalUploadLimitKBps

            settings.proxyHost.withCString { hostPtr in
                settings.proxyUsername.withCString { userPtr in
                    settings.proxyPassword.withCString { passPtr in
                        settings.boundInterface.withCString { ifacePtr in
                            var cSettings = GroveEngineSettings(
                                listen_port: Int32(settings.listenPort),
                                enable_dht: settings.enableDHT,
                                enable_pex: settings.enablePEX,
                                enable_lpd: settings.enableLPD,
                                enable_upnp: settings.enableUPnP,
                                encryption_mode: encInt,
                                download_limit_kbps: Int32(dlLimit),
                                upload_limit_kbps: Int32(ulLimit),
                                max_active_downloads: Int32(settings.maxActiveDownloads),
                                max_active_seeds: Int32(settings.maxActiveSeeds),
                                max_active_torrents: Int32(settings.maxActiveTorrents),
                                proxy_type: proxyInt,
                                proxy_host: hostPtr,
                                proxy_port: Int32(settings.proxyPort),
                                proxy_username: userPtr,
                                proxy_password: passPtr,
                                bound_interface: ifacePtr,
                                fail_closed: failClosed
                            )
                            var errBuf = [CChar](repeating: 0, count: 256)
                            _ = grove_session_apply_settings(s, &cSettings, &errBuf, errBuf.count)
                        }
                    }
                }
            }
        }
    }

    func setFailClosed(_ active: Bool, boundInterface: String, listenPort: Int) {
        queue.async {
            guard let s = self.session else { return }
            boundInterface.withCString { ifacePtr in
                _ = grove_session_set_fail_closed(s, active, ifacePtr, Int32(listenPort))
            }
        }
    }

    func pollSnapshot() async -> BridgePollPayload? {
        await withCheckedContinuation { continuation in
            queue.async {
                guard let s = self.session else {
                    continuation.resume(returning: nil)
                    return
                }
                var rawPtr: UnsafeMutablePointer<CChar>?
                guard grove_session_poll_json(s, &rawPtr), let rawPtr else {
                    GroveLog.write("pollSnapshot: grove_session_poll_json returned false/nil")
                    continuation.resume(returning: nil)
                    return
                }
                defer { grove_free_string(rawPtr) }
                let data = Data(bytes: rawPtr, count: strlen(rawPtr))
                do {
                    let decoded = try JSONDecoder().decode(BridgePollPayload.self, from: data)
                    continuation.resume(returning: decoded)
                } catch {
                    let tail = String(data: data.suffix(250), encoding: .utf8) ?? "<binary>"
                    GroveLog.write("pollSnapshot DECODE ERROR: \(error) | len=\(data.count) | tail=\(tail)")
                    continuation.resume(returning: nil)
                }
            }
        }
    }

    func addMagnet(_ uri: String, savePath: String, sequential: Bool, startPaused: Bool = false, metadataOnly: Bool = false) async throws -> String {
        try await withCheckedThrowingContinuation { continuation in
            queue.async {
                guard let s = self.session else {
                    continuation.resume(throwing: NSError(domain: "GroveEngine", code: 2, userInfo: [NSLocalizedDescriptionKey: "Engine not running"]))
                    return
                }
                var hashBuf = [CChar](repeating: 0, count: 128)
                var errBuf = [CChar](repeating: 0, count: 512)
                let ok = uri.withCString { uriPtr in
                    savePath.withCString { pathPtr in
                        grove_session_add_magnet(s, uriPtr, pathPtr, sequential, startPaused, metadataOnly, &hashBuf, hashBuf.count, &errBuf, errBuf.count)
                    }
                }
                if ok {
                    let h = String(cString: hashBuf)
                    GroveLog.write("addMagnet OK hash=\(h) metadataOnly=\(metadataOnly) paused=\(startPaused) uri=\(uri)")
                    continuation.resume(returning: h)
                } else {
                    let msg = String(cString: errBuf)
                    GroveLog.write("addMagnet FAIL err=\(msg) uri=\(uri)")
                    continuation.resume(throwing: NSError(domain: "GroveEngine", code: 3, userInfo: [NSLocalizedDescriptionKey: msg]))
                }
            }
        }
    }

    func startWithPriorities(_ id: String, priorities: [Int32]) {
        queue.async {
            guard let s = self.session else { return }
            priorities.withUnsafeBufferPointer { buf in
                _ = grove_torrent_start_with_priorities(s, id, buf.baseAddress, buf.count)
            }
        }
    }

    func addTorrentFile(path: String, savePath: String, priorities: [Int32], sequential: Bool, startPaused: Bool = false) async throws -> String {
        try await withCheckedThrowingContinuation { continuation in
            queue.async {
                guard let s = self.session else {
                    continuation.resume(throwing: NSError(domain: "GroveEngine", code: 2, userInfo: [NSLocalizedDescriptionKey: "Engine not running"]))
                    return
                }
                var hashBuf = [CChar](repeating: 0, count: 128)
                var errBuf = [CChar](repeating: 0, count: 512)
                let ok = path.withCString { tPtr in
                    savePath.withCString { sPtr in
                        if priorities.isEmpty {
                            return grove_session_add_torrent_file(s, tPtr, sPtr, nil, 0, sequential, startPaused, &hashBuf, hashBuf.count, &errBuf, errBuf.count)
                        } else {
                            return priorities.withUnsafeBufferPointer { buf in
                                grove_session_add_torrent_file(s, tPtr, sPtr, buf.baseAddress, buf.count, sequential, startPaused, &hashBuf, hashBuf.count, &errBuf, errBuf.count)
                            }
                        }
                    }
                }
                if ok {
                    continuation.resume(returning: String(cString: hashBuf))
                } else {
                    continuation.resume(throwing: NSError(domain: "GroveEngine", code: 4, userInfo: [NSLocalizedDescriptionKey: String(cString: errBuf)]))
                }
            }
        }
    }

    static func inspectTorrentFile(path: String) throws -> BridgeInspectPayload {
        var rawPtr: UnsafeMutablePointer<CChar>?
        var errBuf = [CChar](repeating: 0, count: 512)
        let ok = path.withCString { ptr in
            grove_inspect_torrent_file(ptr, &rawPtr, &errBuf, errBuf.count)
        }
        guard ok, let rawPtr else {
            let msg = String(cString: errBuf)
            throw NSError(domain: "GroveEngine", code: 5, userInfo: [NSLocalizedDescriptionKey: msg.isEmpty ? "Unable to inspect .torrent file" : msg])
        }
        defer { grove_free_string(rawPtr) }
        let data = Data(bytes: rawPtr, count: strlen(rawPtr))
        return try JSONDecoder().decode(BridgeInspectPayload.self, from: data)
    }

    static func createTorrent(sourcePath: String, outputPath: String, trackers: String, comment: String, isPrivate: Bool, pieceSizeBytes: Int32) async throws {
        try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                var errBuf = [CChar](repeating: 0, count: 512)
                let ok = sourcePath.withCString { srcPtr in
                    outputPath.withCString { outPtr in
                        trackers.withCString { trPtr in
                            comment.withCString { cmPtr in
                                grove_create_torrent(srcPtr, outPtr, trPtr, cmPtr, isPrivate, pieceSizeBytes, &errBuf, errBuf.count)
                            }
                        }
                    }
                }
                if ok {
                    continuation.resume()
                } else {
                    continuation.resume(throwing: NSError(domain: "GroveEngine", code: 6, userInfo: [NSLocalizedDescriptionKey: String(cString: errBuf)]))
                }
            }
        }
    }

    func pause(_ id: String) { queue.async { if let s = self.session { _ = grove_torrent_pause(s, id) } } }
    func resume(_ id: String) { queue.async { if let s = self.session { _ = grove_torrent_resume(s, id) } } }
    func recheck(_ id: String) { queue.async { if let s = self.session { _ = grove_torrent_recheck(s, id) } } }
    func remove(_ id: String, deleteFiles: Bool) { queue.async { if let s = self.session { _ = grove_torrent_remove(s, id, deleteFiles) } } }
    func setSequential(_ id: String, enabled: Bool) { queue.async { if let s = self.session { _ = grove_torrent_set_sequential(s, id, enabled) } } }
    func setLimits(_ id: String, dlKBps: Int, ulKBps: Int) { queue.async { if let s = self.session { _ = grove_torrent_set_limits(s, id, Int32(dlKBps), Int32(ulKBps)) } } }
    func setFilePriority(_ id: String, fileIndex: Int, priority: Int) { queue.async { if let s = self.session { _ = grove_torrent_set_file_priority(s, id, Int32(fileIndex), Int32(priority)) } } }
    func moveStorage(_ id: String, to path: String) { queue.async { if let s = self.session { _ = grove_torrent_move_storage(s, id, path) } } }
    func queueMove(_ id: String, delta: Int) { queue.async { if let s = self.session { _ = grove_torrent_queue_move(s, id, Int32(delta)) } } }
    func pauseAll() { queue.async { if let s = self.session { _ = grove_session_pause_all(s) } } }
    func resumeAll() { queue.async { if let s = self.session { _ = grove_session_resume_all(s) } } }
}

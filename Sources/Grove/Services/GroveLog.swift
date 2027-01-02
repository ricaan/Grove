import OSLog

/// Goes to the system log, which rotates itself. Never pass magnet links, names or hashes.
enum GroveLog {
    private static let logger = Logger(subsystem: "app.grove.torrent", category: "app")

    static func error(_ message: String) { logger.error("\(message, privacy: .public)") }
}

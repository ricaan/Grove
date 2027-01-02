import Foundation

enum FileTrash {
    /// Moves a torrent's files to the Trash. A folder goes as a whole only when everything in
    /// it belongs to the torrent; otherwise just its own files go, and yours stay.
    /// - Returns: how many items could not be moved.
    static func trash(files: [String], in savePath: String, using move: (URL) throws -> Void = { try FileManager.default.trashItem(at: $0, resultingItemURL: nil) }) -> Int {
        let fm = FileManager.default
        let root = URL(fileURLWithPath: savePath, isDirectory: true).standardizedFileURL
        let urls = files.map { root.appendingPathComponent($0).standardizedFileURL }
            .filter { $0.path.hasPrefix(root.path + "/") }
        var failures = 0
        func attempt(_ url: URL) {
            do { try move(url) } catch { failures += 1 }
        }
        for (top, group) in Dictionary(grouping: urls, by: { $0.pathComponents[root.pathComponents.count] }) {
            let topURL = root.appendingPathComponent(top)
            var isDirectory: ObjCBool = false
            guard fm.fileExists(atPath: topURL.path, isDirectory: &isDirectory) else { continue }
            if isDirectory.boolValue, containsOnly(Set(group.map(\.path)), in: topURL) {
                attempt(topURL)
            } else {
                group.filter { fm.fileExists(atPath: $0.path) }.forEach(attempt)
            }
        }
        return failures
    }

    private static func containsOnly(_ expected: Set<String>, in folder: URL) -> Bool {
        guard let paths = FileManager.default.subpaths(atPath: folder.path) else { return false }
        for sub in paths where (sub as NSString).lastPathComponent != ".DS_Store" {
            let path = folder.appendingPathComponent(sub).standardizedFileURL.path
            var isDirectory: ObjCBool = false
            FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory)
            if !isDirectory.boolValue && !expected.contains(path) { return false }
        }
        return true
    }
}

import Foundation
import Security

enum ProxyPassword {
    private static let base: [String: Any] = [
        kSecClass as String: kSecClassGenericPassword,
        kSecAttrService as String: "app.grove.torrent.proxy",
        kSecAttrAccount as String: "proxy"
    ]

    static func read() -> String {
        var query = base
        query[kSecReturnData as String] = true
        var out: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &out) == errSecSuccess, let data = out as? Data else { return "" }
        return String(decoding: data, as: UTF8.self)
    }

    @discardableResult
    static func save(_ value: String) -> Bool {
        if value.isEmpty {
            let status = SecItemDelete(base as CFDictionary)
            return status == errSecSuccess || status == errSecItemNotFound
        }
        let data = [kSecValueData as String: Data(value.utf8)]
        let status = SecItemUpdate(base as CFDictionary, data as CFDictionary)
        if status == errSecItemNotFound {
            return SecItemAdd(base.merging(data) { $1 } as CFDictionary, nil) == errSecSuccess
        }
        return status == errSecSuccess
    }
}

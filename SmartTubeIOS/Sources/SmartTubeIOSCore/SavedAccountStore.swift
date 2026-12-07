import Foundation

// MARK: - Családi változat: több Google-fiók
//
// Az eredeti app egyszerre egy Google-fiókot tud (TokenManager egyetlen kulcskarika-rekeszt
// használ). Ez a tároló több fiók belépési adatait őrzi a kulcskarikában (JSON), és a
// fiókváltás (AuthService+Accounts) ezek közül tölti vissza a választottat a TokenManagerbe.

public struct SavedAccount: Codable, Sendable, Identifiable, Hashable {
    public var id: String
    public var name: String?
    public var avatarURL: URL?
    public var accessToken: String?
    public var refreshToken: String?
    public var tokenExpiry: Date?
    public var sapisid: String?
    public var pageId: String?

    public init(
        id: String = UUID().uuidString, name: String?, avatarURL: URL?, accessToken: String?,
        refreshToken: String?, tokenExpiry: Date?, sapisid: String?, pageId: String?
    ) {
        self.id = id
        self.name = name
        self.avatarURL = avatarURL
        self.accessToken = accessToken
        self.refreshToken = refreshToken
        self.tokenExpiry = tokenExpiry
        self.sapisid = sapisid
        self.pageId = pageId
    }
}

public enum SavedAccountStore {
    private static let service = "com.smarttube.accounts"
    private static let accountsKey = "st_accounts"
    private static let activeKey = "st_active_account"

    public static func load() -> [SavedAccount] {
        guard let data = get(accountsKey),
            let list = try? JSONDecoder().decode([SavedAccount].self, from: data)
        else { return [] }
        return list
    }

    public static func save(_ accounts: [SavedAccount]) {
        set(accountsKey, accounts.isEmpty ? nil : try? JSONEncoder().encode(accounts))
    }

    public static var activeID: String? {
        get { get(activeKey).flatMap { String(data: $0, encoding: .utf8) } }
        set { set(activeKey, newValue?.data(using: .utf8)) }
    }

    // MARK: Kulcskarika

    private static func get(_ key: String) -> Data? {
        let query: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: service,
            kSecAttrAccount: key,
            kSecReturnData: true,
            kSecMatchLimit: kSecMatchLimitOne,
        ]
        var result: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess else { return nil }
        return result as? Data
    }

    private static func set(_ key: String, _ data: Data?) {
        let base: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: service,
            kSecAttrAccount: key,
        ]
        SecItemDelete(base as CFDictionary)
        guard let data else { return }
        var add = base
        add[kSecValueData] = data
        add[kSecAttrAccessible] = kSecAttrAccessibleAfterFirstUnlock
        SecItemAdd(add as CFDictionary, nil)
    }
}

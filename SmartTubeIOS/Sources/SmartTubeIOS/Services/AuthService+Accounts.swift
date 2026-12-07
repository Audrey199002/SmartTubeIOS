import Foundation
import SmartTubeIOSCore

#if canImport(WebKit)
import WebKit
#endif

// MARK: - Családi változat: több Google-fiók és fiókváltás
//
// A TokenManager egyszerre egy fiókot tárol. Itt a SavedAccountStore-ban őrizzük az összes
// elmentett fiókot, és váltáskor a választottat töltjük vissza az aktív helyre.

extension AuthService {

    /// Az aktív belépést elmenti (vagy frissíti) a fiókváltó tárában.
    func rememberCurrentAccount() {
        guard refreshToken != nil || accessToken != nil else { return }
        var list = savedAccounts
        let id: String
        if let active = activeAccountID, list.contains(where: { $0.id == active }) {
            id = active
        } else if let refresh = refreshToken, let existing = list.first(where: { $0.refreshToken == refresh }) {
            id = existing.id
        } else {
            id = UUID().uuidString
        }
        let entry = SavedAccount(
            id: id, name: accountName, avatarURL: accountAvatarURL, accessToken: accessToken,
            refreshToken: refreshToken, tokenExpiry: tokenExpiry, sapisid: sapisid, pageId: activePageId)
        if let i = list.firstIndex(where: { $0.id == id }) { list[i] = entry } else { list.append(entry) }
        savedAccounts = list
        activeAccountID = id
        SavedAccountStore.save(list)
        SavedAccountStore.activeID = id
    }

    /// Kijelentkezéskor az aktív fiók kikerül a tárból.
    func forgetCurrentAccount() {
        guard let active = activeAccountID else { return }
        savedAccounts.removeAll { $0.id == active }
        SavedAccountStore.save(savedAccounts)
        activeAccountID = nil
        SavedAccountStore.activeID = nil
    }

    /// Átvált egy elmentett fiókra: betölti a tokenjeit, törli az előző fiók sütijeit,
    /// és újratölteti a listákat (kezdőlap, előzmények, feliratkozások).
    public func switchAccount(to id: String) async {
        guard id != activeAccountID, let target = savedAccounts.first(where: { $0.id == id }) else { return }
        authLog.notice("switchAccount() — váltás elmentett fiókra")
        rememberCurrentAccount()
        clearSession()
        clearWebCookies()

        accessToken = target.accessToken
        refreshToken = target.refreshToken
        tokenExpiry = target.tokenExpiry
        accountName = target.name
        accountAvatarURL = target.avatarURL
        sapisid = nil  // a lejátszó sütijeit ehhez a fiókhoz újra lekérjük
        if let expiry = tokenExpiry, expiry <= Date() { accessToken = nil }
        activeAccountID = id
        SavedAccountStore.activeID = id
        isSignedIn = refreshToken != nil || accessToken != nil

        let snapshot = (accessToken, refreshToken, tokenExpiry, accountName, accountAvatarURL)
        await tokenManager.setToken(
            access: snapshot.0, refresh: snapshot.1, expiry: snapshot.2,
            accountName: snapshot.3, avatarURL: snapshot.4)
        await tokenManager.setSAPISID(nil)
        setActivePageId(target.pageId)  // értesíti a listákat, hogy töltsenek újra
        if isSignedIn {
            scheduleProactiveRefresh()
            await fetchYouTubeWebCookies()
            do { try await fetchUserInfo() } catch {
                authLog.error("switchAccount() fetchUserInfo: \(String(describing: error))")
            }
        }
    }

    /// Előkészít egy új fiók hozzáadását: elmenti és félreteszi az aktív fiókot.
    /// Utána a SignInView indítja a kódos belépést; a sikeres belépés új fiókként mentődik.
    public func prepareAddAccount() async {
        rememberCurrentAccount()
        clearSession()
        clearWebCookies()
        activeAccountID = nil
        SavedAccountStore.activeID = nil
        await tokenManager.clearToken()
    }

    /// Egy elmentett fiók törlése a fiókváltóból (az aktívat nem törli).
    public func removeSavedAccount(id: String) {
        guard id != activeAccountID else { return }
        savedAccounts.removeAll { $0.id == id }
        SavedAccountStore.save(savedAccounts)
    }

    /// Törli a YouTube/Google sütiket, hogy a lejátszó ne az előző fiókkal fusson.
    func clearWebCookies() {
        if let cookies = HTTPCookieStorage.shared.cookies {
            for cookie in cookies where cookie.domain.contains("youtube") || cookie.domain.contains("google") {
                HTTPCookieStorage.shared.deleteCookie(cookie)
            }
        }
        #if canImport(WebKit)
        WKWebsiteDataStore.default().removeData(ofTypes: [WKWebsiteDataTypeCookies], modifiedSince: .distantPast) {}
        #endif
    }
}

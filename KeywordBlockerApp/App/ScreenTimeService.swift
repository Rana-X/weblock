// Screen Time build only (`SCREEN_TIME`). The Safari-only Release never imports FamilyControls.
#if SCREEN_TIME
import FamilyControls
import Foundation
import ManagedSettings

/// Wraps FamilyControls + ManagedSettings.
/// All blocking lives in one named store so it can be re-applied or cleared as a unit.
@MainActor
final class ScreenTimeService {
    nonisolated static let isSimulator: Bool = {
        #if targetEnvironment(simulator)
        return true
        #else
        return false
        #endif
    }()

    nonisolated static let simulatorMessage = "Screen Time may not work in the Simulator. Test on a real iPhone."

    private let store = ManagedSettingsStore(named: ManagedSettingsStore.Name("com.ranax.weblock.main"))
    private let center = AuthorizationCenter.shared

    var isAuthorized: Bool {
        Self.isApproved(center.authorizationStatus)
    }

    var statusText: String {
        switch center.authorizationStatus {
        case .notDetermined: return "Not set up"
        case .denied: return "Turned off"
        case .approved: return "On"
        default: return isAuthorized ? "On" : "Unknown"
        }
    }

    static func isApproved(_ status: AuthorizationStatus) -> Bool {
        if status == .approved { return true }
        if #available(iOS 26.4, *), status == .approvedWithDataAccess { return true }
        return false
    }

    /// Asks iOS for Screen Time access for this person (no parent needed).
    /// Throws a readable error. Never crashes on the Simulator.
    func requestAuthorization() async throws {
        do {
            try await center.requestAuthorization(for: .individual)
        } catch {
            throw ScreenTimeError(underlying: error)
        }
    }

    /// Pushes the FULL blocking state to iOS. Safe to call often. Every field is written
    /// every time, so the store always matches the saved state (launch, foreground,
    /// background refresh, unlock window closing) and can never drift.
    ///
    /// - `allowInstalls`: the vault code was entered and its one change was spent on
    ///   "allow app installs" (2 min). Deleting apps stays denied while blocking is on:
    ///   the only way to delete WebLock is to turn it off (`clearAll` + `revokeAuthorization`).
    func apply(domains: [String], selection: FamilyActivitySelection, isEnabled: Bool, allowInstalls: Bool = false) {
        guard isAuthorized else { return }

        guard isEnabled else {
            store.clearAllSettings()
            return
        }

        // Adds www. variants in spare slots (SDK does not promise subdomain coverage).
        let webDomains = Set(DomainListEditor.filterDomains(for: domains).map { WebDomain(domain: $0) })
        // `.specific(domains)` = block exactly these domains in every browser.
        // SDK (iOS 27.2) doc: "The policy blocks the specified domains. Your app can block up to 50."
        // (`.auto` would also force Apple's adult-content filter on; we don't want that.)
        // Max 50 domains: list ≤ 44 + www. copies (DomainListEditor.filterDomains).
        store.webContent.blockedByFilter = .specific(webDomains)

        store.shield.applications = selection.applicationTokens.isEmpty ? nil : selection.applicationTokens
        store.shield.webDomains = selection.webDomainTokens.isEmpty ? nil : selection.webDomainTokens
        if selection.categoryTokens.isEmpty {
            store.shield.applicationCategories = nil
            store.shield.webDomainCategories = nil
        } else {
            store.shield.applicationCategories = .specific(selection.categoryTokens)
            store.shield.webDomainCategories = .specific(selection.categoryTokens)
        }

        // On: no deleting apps (WebLock included), ever. No installing apps (no new browser,
        // no reinstalling YouTube) except in a code-unlocked 2-minute installs window. SDK (iOS 27.3) `ApplicationSettings`:
        // `denyAppRemoval: Bool?`, `denyAppInstallation: Bool?`. nil = not restricted.
        store.application.denyAppRemoval = true
        store.application.denyAppInstallation = allowInstalls ? nil : true
        // No clock lock: the unlock window and the lockout run on the monotonic clock
        // (`TrustedClock`), so a clock change gains nothing. nil also clears the value
        // older dev builds set in this store.
        store.dateAndTime.requireAutomaticDateAndTime = nil
    }

    func clearAll() {
        store.clearAllSettings()
    }

    /// "Turn off WebLock": gives Screen Time access back to iOS. After this the app can be
    /// deleted. SDK (iOS 27.3) `AuthorizationCenter`:
    /// `func revokeAuthorization(completionHandler: @escaping (Result<Void, any Error>) -> Void)`.
    func revokeAuthorization() async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            center.revokeAuthorization { result in
                continuation.resume(with: result)
            }
        }
    }
}

struct ScreenTimeError: LocalizedError {
    let underlying: Error

    var errorDescription: String? {
        if ScreenTimeService.isSimulator {
            return ScreenTimeService.simulatorMessage
        }

        if let familyError = underlying as? FamilyControlsError {
            switch familyError {
            case .restricted:
                return "Screen Time is locked by a parent or work profile."
            case .unavailable:
                return "Screen Time is not available on this iPhone."
            case .invalidAccountType:
                return "Sign in to iCloud in Settings, then try again."
            case .authorizationCanceled:
                return "You tapped Cancel. Tap Allow to try again."
            case .authorizationConflict:
                return "Another app already controls Screen Time."
            case .networkError:
                return "No internet. Connect and try again."
            case .authenticationMethodUnavailable:
                return "Set a phone passcode first, then try again."
            default:
                return "Screen Time said no. Try again."
            }
        }

        return underlying.localizedDescription
    }
}

/// Stores the picked apps (opaque tokens) in the App Group as JSON.
enum AppSelectionCodec {
    static func decode(_ data: Data?) -> FamilyActivitySelection {
        guard let data, let selection = try? JSONDecoder().decode(FamilyActivitySelection.self, from: data) else {
            return FamilyActivitySelection()
        }
        return selection
    }

    static func encode(_ selection: FamilyActivitySelection) -> Data? {
        try? JSONEncoder().encode(selection)
    }

    /// True if `new` drops anything that `old` blocked (that needs an unlock).
    static func removesAnything(from old: FamilyActivitySelection, to new: FamilyActivitySelection) -> Bool {
        !new.applicationTokens.isSuperset(of: old.applicationTokens)
            || !new.webDomainTokens.isSuperset(of: old.webDomainTokens)
            || !new.categoryTokens.isSuperset(of: old.categoryTokens)
    }
}
#endif

import Combine
import FamilyControls
import Foundation

@MainActor
final class BlockerViewModel: ObservableObject {
    // Saved blocking state
    @Published private(set) var isBlockingEnabled: Bool
    @Published private(set) var blockedDomains: [String]
    @Published private(set) var blockedKeywords: [String]
    @Published private(set) var appSelection: FamilyActivitySelection

    // Lock
    @Published private(set) var lockState: LockState
    @Published private(set) var hasFriendPasscode: Bool
    @Published private(set) var now = Date()
    @Published private(set) var isCheckingPasscode = false

    // Screen Time
    @Published private(set) var isScreenTimeAuthorized = false
    @Published private(set) var screenTimeStatusText = ""
    @Published private(set) var screenTimeError: String?

    // Onboarding
    @Published private(set) var isOnboardingComplete: Bool

    // Input + feedback
    @Published var newDomain = ""
    @Published var newKeyword = ""
    @Published var message: String?

    // Safari extension
    @Published private(set) var extensionIsEnabled: Bool?
    @Published private(set) var lastReloadErrorMessage: String?

    private let storageService: StorageService
    private let passcodeVault: PasscodeVault
    private let screenTime: ScreenTimeService
    private let reloadAction: () async throws -> Void
    private let stateLookupAction: () async throws -> Bool
    private var scheduledReloadTask: Task<Void, Never>?
    private var failedPasscodeAttempts = 0
    private var passcodeBlockedUntil: Date?

    init(
        storageService: StorageService = StorageService(),
        passcodeVault: PasscodeVault = PasscodeVault(),
        screenTime: ScreenTimeService? = nil,
        reloadAction: @escaping () async throws -> Void = {
            try await BlockerReloadService.reloadContentBlocker()
        },
        stateLookupAction: @escaping () async throws -> Bool = {
            try await BlockerReloadService.fetchContentBlockerEnabled()
        }
    ) {
        self.storageService = storageService
        self.passcodeVault = passcodeVault
        self.screenTime = screenTime ?? ScreenTimeService()
        self.reloadAction = reloadAction
        self.stateLookupAction = stateLookupAction

        let settings = storageService.load()
        isBlockingEnabled = settings.isBlockingEnabled
        blockedDomains = DomainListEditor.clamped(settings.blockedDomains)
        blockedKeywords = settings.blockedKeywords
        appSelection = AppSelectionCodec.decode(storageService.loadAppSelectionData())
        lockState = storageService.loadLockState().pruned(at: Date())
        hasFriendPasscode = passcodeVault.hasPasscode
        isOnboardingComplete = storageService.isOnboardingComplete
        extensionIsEnabled = storageService.loadReloadMetadata().lastKnownExtensionEnabled
        refreshScreenTimeStatus()
    }

    // MARK: - Derived

    var isUnlocked: Bool { lockState.isUnlocked(at: now) }
    var unlockRemaining: TimeInterval { lockState.unlockRemaining(at: now) }
    var cooldownStatus: LockState.CooldownStatus { lockState.cooldownStatus(at: now) }
    var domainCountText: String { "\(blockedDomains.count) of \(AppConfiguration.maxBlockedDomains)" }
    var isAtDomainCap: Bool { blockedDomains.count >= AppConfiguration.maxBlockedDomains }
    var blockedAppCount: Int { appSelection.applicationTokens.count + appSelection.categoryTokens.count }
    var isSimulator: Bool { ScreenTimeService.isSimulator }

    var statusTitle: String {
        if !isBlockingEnabled { return "Blocking is OFF" }
        if !isScreenTimeAuthorized { return "Turn on Screen Time" }
        return "Blocked"
    }

    var statusDetail: String {
        if !isBlockingEnabled { return "Nothing is blocked right now." }
        if !isScreenTimeAuthorized {
            return isSimulator
                ? ScreenTimeService.simulatorMessage
                : "Only Safari is blocked. Tap below to block every browser."
        }
        return "Every browser and your picked apps."
    }

    var statusIcon: String {
        if !isBlockingEnabled { return "pause.circle.fill" }
        if !isScreenTimeAuthorized { return "exclamationmark.triangle.fill" }
        return "lock.shield.fill"
    }

    // MARK: - Lifecycle

    /// Called on launch and every time the app comes to the front.
    /// Re-applies everything so nothing can drift.
    func refreshAll() async {
        tick()
        let settings = storageService.load()
        isBlockingEnabled = settings.isBlockingEnabled
        blockedDomains = DomainListEditor.clamped(settings.blockedDomains)
        blockedKeywords = settings.blockedKeywords
        appSelection = AppSelectionCodec.decode(storageService.loadAppSelectionData())
        hasFriendPasscode = passcodeVault.hasPasscode
        refreshScreenTimeStatus()
        applyScreenTime()
        await performReload()
    }

    func tick() {
        now = Date()
        let pruned = lockState.pruned(at: now)
        if pruned != lockState {
            lockState = pruned
            try? storageService.saveLockState(pruned)
        }
    }

    // MARK: - Screen Time

    func requestScreenTimeAccess() async -> Bool {
        screenTimeError = nil
        do {
            try await screenTime.requestAuthorization()
        } catch {
            screenTimeError = error.localizedDescription
        }
        refreshScreenTimeStatus()
        applyScreenTime()
        return isScreenTimeAuthorized
    }

    private func refreshScreenTimeStatus() {
        isScreenTimeAuthorized = screenTime.isAuthorized
        screenTimeStatusText = isSimulator ? "Simulator: not available" : screenTime.statusText
    }

    private func applyScreenTime() {
        // Nothing is enforced until onboarding finishes (so a half-set-up app can't lock the phone).
        screenTime.apply(
            domains: blockedDomains,
            selection: appSelection,
            isEnabled: isBlockingEnabled && isOnboardingComplete
        )
    }

    // MARK: - Apps (picker)

    /// Adding apps is free. Removing apps needs an unlock.
    @discardableResult
    func updateAppSelection(_ newSelection: FamilyActivitySelection) -> Bool {
        tick()
        // During onboarding the list is still being built, so edits are free.
        if isOnboardingComplete,
           AppSelectionCodec.removesAnything(from: appSelection, to: newSelection),
           !isUnlocked {
            message = "Removing an app needs an unlock."
            return false
        }
        appSelection = newSelection
        storageService.saveAppSelectionData(AppSelectionCodec.encode(newSelection))
        applyScreenTime()
        message = "Apps saved."
        return true
    }

    // MARK: - Sites

    func addDomain() {
        switch DomainListEditor.add(newDomain, to: blockedDomains) {
        case .invalid:
            message = "Type a site like youtube.com"
        case .duplicate(let domain):
            message = "\(domain) is already blocked."
            newDomain = ""
        case .limitReached(let max):
            message = "Limit is \(max) sites. iOS allows no more."
        case .added(let domain, let list):
            blockedDomains = list
            newDomain = ""
            message = "Blocked \(domain)."
            persist()
        }
    }

    func removeDomain(_ domain: String) {
        tick()
        switch DomainListEditor.remove(domain, from: blockedDomains, isUnlocked: isUnlocked) {
        case .locked:
            message = "Locked. Unlock first to remove a site."
        case .notFound:
            break
        case .removed(let list):
            blockedDomains = list
            message = "Removed \(domain)."
            persist()
        }
    }

    func addKeyword() {
        guard let keyword = BlockInputNormalizer.normalizeKeyword(newKeyword) else {
            message = "Type a word to block."
            return
        }
        guard !blockedKeywords.contains(keyword) else {
            message = "\"\(keyword)\" is already blocked."
            newKeyword = ""
            return
        }
        blockedKeywords = (blockedKeywords + [keyword]).sorted()
        newKeyword = ""
        message = "Blocked \"\(keyword)\" in Safari."
        persist()
    }

    func removeKeyword(_ keyword: String) {
        tick()
        guard isUnlocked else {
            message = "Locked. Unlock first to remove a word."
            return
        }
        blockedKeywords.removeAll { $0 == keyword }
        message = "Removed \"\(keyword)\"."
        persist()
    }

    // MARK: - On / off

    /// Turning ON is free. Turning OFF needs an unlock.
    func setBlockingEnabled(_ enabled: Bool) {
        tick()
        if !enabled && !isUnlocked {
            message = "Locked. Unlock first to turn off."
            return
        }
        isBlockingEnabled = enabled
        message = enabled ? "Blocking is ON." : "Blocking is OFF."
        persist()
    }

    // MARK: - Unlock

    var passcodeRetryWait: TimeInterval {
        guard let passcodeBlockedUntil else { return 0 }
        return max(0, passcodeBlockedUntil.timeIntervalSince(now))
    }

    func unlock(withFriendPasscode passcode: String) async -> Bool {
        tick()
        if passcodeRetryWait > 0 {
            message = "Too many tries. Wait \(Int(passcodeRetryWait.rounded(.up)))s."
            return false
        }

        isCheckingPasscode = true
        let vault = passcodeVault
        let ok = await Task.detached(priority: .userInitiated) { vault.verify(passcode) }.value
        isCheckingPasscode = false

        if ok {
            failedPasscodeAttempts = 0
            passcodeBlockedUntil = nil
            setLockState(lockState.unlockedByPasscode(at: Date()))
            message = "Unlocked for 10 minutes."
            return true
        }

        failedPasscodeAttempts += 1
        if failedPasscodeAttempts >= 3 {
            // 30s, 60s, 120s ... capped at 1h
            let penalty = min(3600, 30 * pow(2, Double(failedPasscodeAttempts - 3)))
            passcodeBlockedUntil = Date().addingTimeInterval(penalty)
        }
        message = "Wrong code."
        return false
    }

    func requestCooldown() {
        tick()
        setLockState(lockState.requestingCooldown(at: now))
        message = "OK. Come back in 24 hours."
    }

    func cancelCooldown() {
        setLockState(lockState.cancellingCooldown())
        message = "Request canceled. Good call."
    }

    func claimCooldown() {
        tick()
        guard let unlocked = lockState.claimingCooldown(at: now) else {
            message = "Not ready yet."
            return
        }
        setLockState(unlocked)
        message = "Unlocked for 10 minutes."
    }

    func lockNow() {
        setLockState(lockState.relocked())
        message = "Locked."
    }

    private func setLockState(_ state: LockState) {
        lockState = state
        now = Date()
        try? storageService.saveLockState(state)
    }

    // MARK: - Friend passcode

    var canChangeFriendPasscode: Bool { !hasFriendPasscode || isUnlocked }

    func setFriendPasscode(_ passcode: String, confirm: String) async -> Bool {
        tick()
        guard canChangeFriendPasscode else {
            message = "Unlock first to change the friend code."
            return false
        }
        guard PasscodeHasher.isAcceptable(passcode) else {
            message = "Use at least \(PasscodeHasher.minimumLength) characters."
            return false
        }
        guard passcode == confirm else {
            message = "Codes do not match."
            return false
        }

        let vault = passcodeVault
        do {
            try await Task.detached(priority: .userInitiated) { try vault.setPasscode(passcode) }.value
        } catch {
            message = "Could not save the code: \(error.localizedDescription)"
            return false
        }
        hasFriendPasscode = true
        message = "Friend code saved."
        return true
    }

    // MARK: - Onboarding

    func completeOnboarding() async {
        blockedDomains = DomainListEditor.mergingDefaults(into: blockedDomains)
        isBlockingEnabled = true
        storageService.isOnboardingComplete = true
        isOnboardingComplete = true
        persist()
        await refreshAll()
        message = isScreenTimeAuthorized
            ? "You're set. YouTube is blocked."
            : "Saved. Turn on Screen Time to block every browser."
    }

    // MARK: - Safari extension

    var safariStatusText: String {
        switch extensionIsEnabled {
        case .some(true): return "On"
        case .some(false): return "Off"
        case .none: return "Unknown"
        }
    }

    func refreshExtensionState() async {
        do {
            extensionIsEnabled = try await stateLookupAction()
        } catch {
            extensionIsEnabled = nil
        }
        persistReloadMetadata()
    }

    // MARK: - Persistence

    private func currentSettings() -> BlockSettings {
        BlockSettings(
            blockedDomains: blockedDomains,
            blockedKeywords: blockedKeywords,
            isBlockingEnabled: isBlockingEnabled
        ).normalized()
    }

    private func persist() {
        do {
            try storageService.save(currentSettings())
        } catch {
            message = "Could not save: \(error.localizedDescription)"
            return
        }
        applyScreenTime()
        scheduleReload()
    }

    private func scheduleReload() {
        scheduledReloadTask?.cancel()
        scheduledReloadTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(400))
            guard !Task.isCancelled, let self else { return }
            await self.performReload()
        }
    }

    private func performReload() async {
        do {
            try await reloadAction()
            lastReloadErrorMessage = nil
        } catch {
            lastReloadErrorMessage = error.localizedDescription
        }
        await refreshExtensionState()
    }

    private func persistReloadMetadata() {
        let old = storageService.loadReloadMetadata()
        let metadata = ReloadMetadata(
            lastSuccessfulReloadAt: lastReloadErrorMessage == nil ? Date() : old.lastSuccessfulReloadAt,
            lastReloadErrorMessage: lastReloadErrorMessage,
            lastKnownExtensionEnabled: extensionIsEnabled
        )
        try? storageService.saveReloadMetadata(metadata)
    }
}

enum DurationText {
    /// "23h 12m", "9m 04s", "45s"
    static func short(_ interval: TimeInterval) -> String {
        let total = max(0, Int(interval.rounded(.up)))
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        let seconds = total % 60
        if hours > 0 { return "\(hours)h \(minutes)m" }
        if minutes > 0 { return String(format: "%dm %02ds", minutes, seconds) }
        return "\(seconds)s"
    }
}

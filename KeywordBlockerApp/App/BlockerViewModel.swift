import Combine
import CoreGraphics
#if SCREEN_TIME
import FamilyControls
#endif
import Foundation

@MainActor
final class BlockerViewModel: ObservableObject {
    // Saved blocking state
    @Published private(set) var isBlockingEnabled: Bool
    @Published private(set) var blockedDomains: [String]
    @Published private(set) var blockedKeywords: [String]
    #if SCREEN_TIME
    @Published private(set) var appSelection: FamilyActivitySelection
    #endif

    // Lock
    #if SCREEN_TIME
    /// Vault code (salted hash in the Keychain) + brute-force lockout. The only unlock in
    /// the Screen Time build. No 1000-tap path here.
    private let vault: VaultLockService
    /// 2-minute, one-change window the right code opens. In memory only: relaunch = locked.
    @Published private(set) var unlockWindow = UnlockWindow()
    @Published private(set) var isVaultPaired: Bool
    /// Wait left after too many wrong codes (0 = none). Ticks on the monotonic clock.
    @Published private(set) var lockoutRemaining: TimeInterval = 0
    @Published private(set) var vaultTriesLeft: Int
    /// Monotonic + wall clock at the last tick (drives the window and lockout timers).
    @Published private(set) var clockNow: ClockReading
    #else
    /// "Tap Disable 1000 times" unlock. In memory only: a relaunch starts from 0.
    @Published private(set) var tapUnlock: TapUnlock
    #endif
    @Published private(set) var now = Date()

    #if SCREEN_TIME
    // Screen Time
    @Published private(set) var isScreenTimeAuthorized = false
    @Published private(set) var screenTimeStatusText = ""
    @Published private(set) var screenTimeError: String?
    #endif

    // Onboarding
    @Published private(set) var isOnboardingComplete: Bool
    /// Blocking is already on; the last setup screen (the tip) is still showing.
    @Published var isShowingSetupTip = false

    // Input + feedback
    @Published var newDomain = ""
    @Published var newKeyword = ""
    @Published var message: String?

    // Safari extension
    @Published private(set) var extensionIsEnabled: Bool?
    @Published private(set) var lastReloadErrorMessage: String?
    /// On-device answer to "did Safari actually load our list?" (shown on Home).
    @Published private(set) var safariDiagnostics = SafariDiagnostics(
        extensionRun: nil, lastReloadAt: nil, lastReloadError: nil, currentBuild: nil
    )

    private let storageService: StorageService
    #if SCREEN_TIME
    private let screenTime: ScreenTimeService
    private let relockNotice: RelockNotice
    private let revokeScreenTime: () async throws -> Void
    #endif
    private let reloadAction: () async throws -> Void
    private let stateLookupAction: () async throws -> Bool
    private let retryDelays: [TimeInterval]
    private let retrySleep: (TimeInterval) async -> Void
    private let osVersion: String
    private let currentBuild: String?
    private let minimumReloadGap: TimeInterval
    private var scheduledReloadTask: Task<Void, Never>?
    /// Launch fires `.task` and `scenePhase == .active` together: they share one refresh.
    private var refreshInFlight: Task<Void, Never>?

    /// One reload at a time, ≥ 3 s apart; a reload asked for while one runs waits for a
    /// single shared follow-up (FB17959360: overlapping / quick repeat reloads can leave
    /// Safari with stale rules).
    private lazy var reloads = ReloadCoalescer(
        minimumGap: minimumReloadGap,
        sleep: { [weak self] seconds in await self?.retrySleep(seconds) },
        isStillNeeded: { [weak self] in self?.reloadReason != nil },
        operation: { [weak self] in
            guard let self else { return ReloadPolicy.Outcome(attempts: 0, errorMessage: "WebLock closed.") }
            return await self.runReload()
        }
    )

    #if DEBUG && SCREEN_TIME
    /// DEBUG only: fake "Screen Time approved" so screens can be shot in the Simulator.
    private var isDemo = false
    #endif

    /// - `tapUnlock`: Safari-only build. Ignored in the Screen Time build.
    /// - `vaultService`: Screen Time build (default: Keychain). Ignored in the Safari-only build.
    init(
        storageService: StorageService = StorageService(),
        tapUnlock: TapUnlock = TapUnlock(),
        vaultService: VaultLockService? = nil,
        relockNotice: RelockNotice? = nil,
        revokeScreenTime: (() async throws -> Void)? = nil,
        reloadAction: @escaping () async throws -> Void = {
            try await BlockerReloadService.reloadContentBlocker()
        },
        stateLookupAction: @escaping () async throws -> Bool = {
            try await BlockerReloadService.fetchContentBlockerEnabled()
        },
        retryDelays: [TimeInterval] = ReloadPolicy.retryDelays,
        retrySleep: @escaping (TimeInterval) async -> Void = { seconds in
            try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
        },
        osVersion: String = ReloadPolicy.osVersionString(),
        currentBuild: String? = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String,
        minimumReloadGap: TimeInterval = ReloadPolicy.minimumGap
    ) {
        self.storageService = storageService
        #if SCREEN_TIME
        let screenTime = ScreenTimeService()
        self.screenTime = screenTime
        self.relockNotice = relockNotice ?? RelockNotifier.live
        self.revokeScreenTime = revokeScreenTime ?? { try await screenTime.revokeAuthorization() }
        let vault = vaultService ?? VaultLockService()
        self.vault = vault
        isVaultPaired = vault.isPaired
        vaultTriesLeft = vault.triesLeft
        clockNow = vault.now()
        #else
        self.tapUnlock = tapUnlock
        #endif
        self.reloadAction = reloadAction
        self.stateLookupAction = stateLookupAction
        self.retryDelays = retryDelays
        self.retrySleep = retrySleep
        self.osVersion = osVersion
        self.currentBuild = currentBuild
        self.minimumReloadGap = minimumReloadGap

        let settings = storageService.load()
        isBlockingEnabled = settings.isBlockingEnabled
        blockedDomains = DomainListEditor.clamped(settings.blockedDomains)
        blockedKeywords = settings.blockedKeywords
        #if SCREEN_TIME
        appSelection = AppSelectionCodec.decode(storageService.loadAppSelectionData())
        #endif
        storageService.removeLegacyLockState()
        isOnboardingComplete = storageService.isOnboardingComplete
        extensionIsEnabled = storageService.loadReloadMetadata().lastKnownExtensionEnabled
        refreshDiagnostics()
        #if SCREEN_TIME
        refreshScreenTimeStatus()
        vault.checkpoint()
        refreshVaultState()
        // Launch: the store is rebuilt from saved state before any screen shows.
        applyScreenTime()
        #endif
    }

    // MARK: - Derived

    #if SCREEN_TIME
    /// The right vault code opened a 2-min window and its one change is unused.
    var isUnlocked: Bool { unlockWindow.isOpen(at: clockNow) }
    /// The one change was spent on "allow app installs" (2-minute installs window).
    var areInstallsAllowed: Bool { unlockWindow.allowsInstalls(at: clockNow) }
    var unlockRemaining: TimeInterval { unlockWindow.remaining(at: clockNow) }
    var isLockedOut: Bool { lockoutRemaining > 0 }
    /// Main lines of "set up first" (onboarding) vs "ready" (home).
    var isSetUp: Bool { isOnboardingComplete && isVaultPaired }
    #else
    /// The only unlock: 1000 taps open a 2-min, one-action window.
    var isUnlocked: Bool { tapUnlock.isWindowOpen }
    var isTapWindowOpen: Bool { tapUnlock.isWindowOpen }
    var unlockRemaining: TimeInterval { tapUnlock.windowRemaining }
    var tapCount: Int { tapUnlock.count }
    var tapTarget: Int { tapUnlock.target }
    var isSetUp: Bool { isOnboardingComplete }
    #endif
    var domainCountText: String {
        "\(blockedDomains.count) of \(AppConfiguration.maxListDomains) · \(DomainListEditor.slotsLeft(blockedDomains)) left"
    }
    var isAtDomainCap: Bool { blockedDomains.count >= AppConfiguration.maxListDomains }
    var domainCapText: String {
        #if SCREEN_TIME
        return "Full. iOS allows \(AppConfiguration.maxBlockedDomains), with www. copies."
        #else
        return "Full. Up to \(AppConfiguration.maxListDomains) sites."
        #endif
    }

    #if SCREEN_TIME
    var blockedAppCount: Int { appSelection.applicationTokens.count + appSelection.categoryTokens.count }
    var isSimulator: Bool { ScreenTimeService.isSimulator }

    /// Blocking is on and actually enforced.
    var isProtected: Bool { isBlockingEnabled && isScreenTimeAuthorized }

    var statusTitle: String {
        if !isBlockingEnabled { return "Paused" }
        if !isScreenTimeAuthorized { return "Almost there" }
        return "Protected"
    }

    var statusDetail: String {
        if !isBlockingEnabled { return "Nothing is blocked. You can delete WebLock." }
        if !isScreenTimeAuthorized {
            return isSimulator
                ? ScreenTimeService.simulatorMessage
                : "Only Safari is blocked for now."
        }
        return "YouTube and anime are blocked everywhere."
    }

    var statusIcon: String {
        if !isBlockingEnabled { return "pause.circle.fill" }
        if !isScreenTimeAuthorized { return "exclamationmark.triangle.fill" }
        return "lock.shield.fill"
    }
    #else
    // Safari-only build: status comes from the Safari content blocker switch.
    private var safariHomeCopy: SafariBlockerStatus.HomeCopy {
        safariStatus.homeCopy(isBlockingEnabled: isBlockingEnabled)
    }

    /// Blocking is on and the Safari switch is on.
    var isProtected: Bool { safariHomeCopy.isProtected }
    var statusTitle: String { safariHomeCopy.title }
    var statusDetail: String { safariHomeCopy.detail }
    #endif

    // MARK: - Lifecycle

    /// Called on launch and every time the app comes to the front.
    /// Re-applies everything so nothing can drift. Asks Safari to reload only when needed
    /// (see `reloadReason`); calls that overlap share one refresh.
    func refreshAll() async {
        if let running = refreshInFlight {
            await running.value
            return
        }
        let task = Task { @MainActor in await self.runRefreshAll() }
        refreshInFlight = task
        await task.value
        refreshInFlight = nil
    }

    private func runRefreshAll() async {
        tick()
        let settings = storageService.load()
        isBlockingEnabled = settings.isBlockingEnabled
        blockedDomains = DomainListEditor.clamped(settings.blockedDomains)
        blockedKeywords = settings.blockedKeywords
        #if SCREEN_TIME
        appSelection = AppSelectionCodec.decode(storageService.loadAppSelectionData())
        refreshScreenTimeStatus()
        vault.checkpoint()
        refreshVaultState()
        #endif
        applyScreenTime()
        await refreshExtensionState()
    }

    func tick() {
        now = Date()
        #if SCREEN_TIME
        clockNow = vault.now()
        lockoutRemaining = vault.lock.lockoutRemaining(at: clockNow)
        if unlockWindow.expireIfNeeded(at: clockNow) {
            // 2 min ran out. Lock again and push the full block (no installs) back to iOS.
            applyScreenTime()
            message = "Locked again."
        }
        #else
        if tapUnlock.expireIfNeeded() {
            // 2 min ran out. Lock again and push the full block back to iOS.
            applyScreenTime()
            message = "Locked again."
        }
        #endif
    }

    /// App went to the background. Safari-only: tap progress is lost.
    /// Screen Time: bank the lockout time served so far (Keychain).
    func appDidEnterBackground() {
        #if SCREEN_TIME
        // An installs window that already ran out is closed here and installs are denied
        // again before iOS suspends the app. A window still running stays open (the alert
        // at its end asks the user to come back).
        tick()
        vault.checkpoint()
        applyScreenTime()
        #else
        tapUnlock.appDidEnterBackground()
        #endif
    }

    /// `BGAppRefreshTask`: asks Safari to recompile the list while the app is closed.
    /// No public API says whether Safari holds a compiled list, and after an iOS update
    /// (or a failed self-recompile) only our reload fixes it, so do it regularly.
    /// iOS spaces these hours apart; it still goes through the one-at-a-time queue.
    func backgroundRefresh() async {
        #if SCREEN_TIME
        // Also re-assert Screen Time (filter, shields, no deletes / installs) and close an
        // unlock window that ran out while the app was away.
        tick()
        vault.checkpoint()
        applyScreenTime()
        #endif
        await reloads.request(force: true)
    }

    // MARK: - Screen Time

    #if SCREEN_TIME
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
        #if DEBUG
        if isDemo {
            isScreenTimeAuthorized = true
            screenTimeStatusText = "On"
        }
        #endif
    }

    #endif

    /// Pushes the block to Screen Time. No-op in the Safari-only build
    /// (Safari reads the saved list through the content blocker instead).
    private func applyScreenTime() {
        #if SCREEN_TIME
        #if DEBUG
        if isDemo { return } // Demo data never touches real Screen Time.
        #endif
        // Nothing is enforced until setup finishes (so a half-set-up app, or one with no
        // vault code to unlock it, can't lock the phone).
        let now = vault.now()
        screenTime.apply(
            domains: blockedDomains,
            selection: appSelection,
            isEnabled: isBlockingEnabled && isSetUp,
            allowInstalls: unlockWindow.allowsInstalls(at: now)
        )
        #endif
    }

    // MARK: - Apps (picker)

    #if SCREEN_TIME
    /// Adding apps is free. Removing apps needs an unlock.
    @discardableResult
    func updateAppSelection(_ newSelection: FamilyActivitySelection) -> Bool {
        tick()
        // During setup the list is still being built, so edits are free.
        let removes = isSetUp
            && AppSelectionCodec.removesAnything(from: appSelection, to: newSelection)
        if removes && !isUnlocked {
            message = "Removing an app needs an unlock."
            return false
        }
        appSelection = newSelection
        storageService.saveAppSelectionData(AppSelectionCodec.encode(newSelection))
        applyScreenTime()
        message = "Apps saved."
        if removes { useUpUnlock() }
        return true
    }
    #endif

    // MARK: - Sites

    func addDomain() {
        switch DomainListEditor.add(newDomain, to: blockedDomains) {
        case .invalid:
            message = "Type a site like youtube.com"
        case .duplicate(let domain):
            message = "\(domain) is already blocked."
            newDomain = ""
        case .limitReached:
            message = domainCapText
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
            message = "Unlock first to remove a site."
        case .notFound:
            break
        case .removed(let list):
            blockedDomains = list
            message = "Removed \(domain)."
            persist()
            useUpUnlock()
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
            message = "Unlock first to remove a word."
            return
        }
        blockedKeywords.removeAll { $0 == keyword }
        message = "Removed \"\(keyword)\"."
        persist()
        useUpUnlock()
    }

    // MARK: - On / off

    /// Turning ON is free. Turning OFF needs an unlock.
    /// Screen Time build: OFF = "Turn off WebLock" (clear all + revoke Screen Time access).
    func setBlockingEnabled(_ enabled: Bool) {
        #if SCREEN_TIME
        if !enabled {
            guard beginTurnOff() else { return }
            Task { await finishTurnOff() }
            return
        }
        #endif
        tick()
        if !enabled && !isUnlocked {
            message = "Unlock first to turn it off."
            return
        }
        isBlockingEnabled = enabled
        message = enabled ? "Blocking is on." : "Blocking is off."
        persist()
        if !enabled { useUpUnlock() }
    }

    // MARK: - Unlock

    #if SCREEN_TIME
    /// Checks a code typed on the unlock screen. Right → 2-min, one-change window.
    /// Wrong tries are saved to the Keychain before this returns.
    @discardableResult
    func enterVaultCode(_ code: String) -> VaultLock.AttemptResult {
        let result = vault.attempt(code)
        refreshVaultState()
        if result == .correct {
            unlockWindow.open(at: vault.now())
            clockNow = vault.now()
            message = "Unlocked. 2 minutes. One change."
        }
        return result
    }

    /// Onboarding only: stores the vault code (salted hash, Keychain, this device only).
    /// Refused once setup is done: changing it would be an unlock without the code.
    func pairVaultCode(_ code: String) -> Bool {
        guard !isSetUp else { return false }
        // Keep onboarding on screen (the passcode tip comes next), even for users updating
        // from 1.1 whose old "onboarding done" flag would otherwise jump to Home.
        isShowingSetupTip = true
        guard vault.pair(code) else {
            isShowingSetupTip = false
            message = vault.lastSaveError == nil
                ? "Use 4 digits."
                : "Couldn't save the code. Try again."
            return false
        }
        refreshVaultState()
        return true
    }

    /// Spends the one change on a 2-minute window where iOS may install apps (updates,
    /// new apps). Deleting stays denied. A local alert fires when it ends.
    func allowInstalls() {
        tick()
        guard unlockWindow.spendOnInstalls(at: clockNow) else {
            message = "Unlock first."
            return
        }
        clockNow = vault.now()
        applyScreenTime()
        relockNotice.schedule(unlockRemaining)
        message = "Installs open for 2 minutes."
    }

    /// Onboarding: ask once so the "re-locked" alert can show.
    func requestRelockAlerts() async {
        await relockNotice.requestPermission()
    }

    /// "Turn off WebLock" (vault code, uses the one change): clears every ManagedSettings
    /// and gives Screen Time access back to iOS. Only then can WebLock be deleted.
    @discardableResult
    func turnOffWebLock() async -> Bool {
        guard beginTurnOff() else { return false }
        await finishTurnOff()
        return true
    }

    private func beginTurnOff() -> Bool {
        tick()
        guard isUnlocked else {
            message = "Unlock first to turn it off."
            return false
        }
        isBlockingEnabled = false
        persist() // apply → not enabled → clearAllSettings()
        useUpUnlock()
        relockNotice.cancel()
        #if DEBUG
        if isDemo { return true }
        #endif
        screenTime.clearAll()
        return true
    }

    private func finishTurnOff() async {
        #if DEBUG
        if isDemo { return }
        #endif
        do {
            try await revokeScreenTime()
            message = "WebLock is off. You can delete it now."
        } catch {
            message = "Blocking is off. Revoke Screen Time in Settings to delete."
        }
        refreshScreenTimeStatus()
    }

    private func refreshVaultState() {
        isVaultPaired = vault.isPaired
        vaultTriesLeft = vault.triesLeft
        clockNow = vault.now()
        lockoutRemaining = vault.lock.lockoutRemaining(at: clockNow)
    }
    #else
    /// One tap on the jumping Disable button.
    func tapDisable() {
        tick()
        switch tapUnlock.tap() {
        case .windowOpened:
            message = "Unlocked. 2 minutes. One change."
        case .counted, .tooFast, .alreadyOpen:
            break
        }
    }

    /// Where the Disable button jumps next.
    func nextDisableButtonCenter(in area: CGSize, buttonSize: CGSize) -> CGPoint {
        tapUnlock.nextButtonCenter(in: area, buttonSize: buttonSize)
    }
    #endif

    /// The unlock window allows exactly one change. Close it and re-apply everything.
    private func useUpUnlock() {
        #if SCREEN_TIME
        guard unlockWindow.consume(at: vault.now()) else { return }
        #else
        guard tapUnlock.consumeAction() else { return }
        #endif
        applyScreenTime()
    }

    func lockNow() {
        #if SCREEN_TIME
        if unlockWindow.allowsInstalls(at: vault.now()) { relockNotice.cancel() }
        unlockWindow.close()
        clockNow = vault.now()
        #else
        tapUnlock.close()
        #endif
        now = Date()
        applyScreenTime()
        message = "Locked."
    }

    // MARK: - Onboarding

    /// Turns blocking ON right away. Called when setup step 2 ends; there is no
    /// skippable "start" step. The tip screen shows after this, with blocking already on.
    func completeOnboarding() async {
        #if SCREEN_TIME
        // Locks right away. Without a paired code there would be no way back in.
        guard isVaultPaired else {
            message = "Pair your vault code first."
            return
        }
        #endif
        isShowingSetupTip = true
        blockedDomains = DomainListEditor.mergingDefaults(into: blockedDomains)
        isBlockingEnabled = true
        storageService.isOnboardingComplete = true
        isOnboardingComplete = true
        persist()
        await refreshAll()
        #if SCREEN_TIME
        message = isScreenTimeAuthorized
            ? "Locked. YouTube and anime are blocked."
            : "Saved. Turn on Screen Time next."
        #else
        message = safariStatus.isOn
            ? "You're set. YouTube is blocked in Safari."
            : "Saved. Turn on WebLock in Safari next."
        #endif
    }

    // MARK: - Safari extension

    var safariStatus: SafariBlockerStatus { SafariBlockerStatus(isEnabled: extensionIsEnabled) }
    var safariStatusText: String { safariStatus.label }

    /// Checks the Safari switch. Reloads only if it just turned on, or Safari needs the
    /// list (`reloadReason`). Switch off → no reload (Safari ignores the list; the reload
    /// comes when the switch turns on).
    ///
    /// Why reload at all: Safari compiles a content blocker on its own only ONCE, ever
    /// ("Already attempted to re-compile ... once" in the Safari log). Build 4 used that one
    /// try on an empty list and failed, so Safari kept no list. After that, turning WebLock
    /// on in Settings, relaunching Safari or updating the app never compiles it again: only
    /// `reloadContentBlocker` does.
    func refreshExtensionState() async {
        let wasOn = extensionIsEnabled == true
        await lookUpExtensionState()
        guard extensionIsEnabled != false else { return }
        let turnedOn = extensionIsEnabled == true && !wasOn
        if turnedOn || reloadReason != nil {
            await reloads.request(force: turnedOn)
        }
    }

    /// The user's "Reload in Safari" button: always reloads (still one at a time, ≥ 3 s apart).
    func reloadInSafari() async {
        await reloads.request(force: true)
    }

    /// Why Safari needs a reload right now, or `nil` if it already has this list from
    /// this build on this iOS.
    var reloadReason: ReloadPolicy.Reason? {
        ReloadPolicy.reloadReason(
            diagnostics: safariDiagnostics,
            lastListFingerprint: storageService.loadReloadMetadata().lastSuccessfulReloadListFingerprint,
            currentListFingerprint: currentListFingerprint()
        )
    }

    var safariNeedsList: Bool { reloadReason != nil }

    /// Fingerprint of exactly what the extension hands Safari for the saved settings.
    private func currentListFingerprint() -> String {
        ReloadPolicy.fingerprint(ContentBlockerRules.output(storage: storageService).data)
    }

    private func lookUpExtensionState() async {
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

    /// List edits: wait 400 ms so quick edits make one reload, then reload if the list
    /// Safari has is now different (and the switch isn't known to be off).
    private func scheduleReload() {
        scheduledReloadTask?.cancel()
        scheduledReloadTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(400))
            guard !Task.isCancelled, let self else { return }
            guard self.extensionIsEnabled != false, self.reloadReason != nil else { return }
            await self.reloads.request()
        }
    }

    /// One reload (run by `reloads`, never directly). Transient "couldn't communicate with
    /// a helper" errors: retry after 3 s, 6 s, 15 s. Success → remember iOS, build and list.
    private func runReload() async -> ReloadPolicy.Outcome {
        let fingerprint = currentListFingerprint() // what the extension will read now
        let outcome = await ReloadPolicy.runWithRetry(
            delays: retryDelays,
            sleep: retrySleep,
            operation: reloadAction
        )
        lastReloadErrorMessage = outcome.errorMessage
        lastReloadAttempts = outcome.attempts
        persistReloadMetadata(didReloadSucceed: outcome.succeeded, listFingerprint: fingerprint)
        await lookUpExtensionState()
        return outcome
    }

    /// Tries the last reload took (shown on Home when > 1).
    private var lastReloadAttempts: Int?

    private func persistReloadMetadata(didReloadSucceed: Bool = false, listFingerprint: String? = nil) {
        let old = storageService.loadReloadMetadata()
        let metadata = ReloadMetadata(
            lastSuccessfulReloadAt: didReloadSucceed ? Date() : old.lastSuccessfulReloadAt,
            lastReloadErrorMessage: lastReloadErrorMessage,
            lastKnownExtensionEnabled: extensionIsEnabled,
            lastSuccessfulReloadOSVersion: didReloadSucceed ? osVersion : old.lastSuccessfulReloadOSVersion,
            lastSuccessfulReloadBuild: didReloadSucceed ? currentBuild : old.lastSuccessfulReloadBuild,
            lastReloadAttempts: lastReloadAttempts ?? old.lastReloadAttempts,
            lastSuccessfulReloadListFingerprint: didReloadSucceed
                ? (listFingerprint ?? old.lastSuccessfulReloadListFingerprint)
                : old.lastSuccessfulReloadListFingerprint
        )
        try? storageService.saveReloadMetadata(metadata)
        refreshDiagnostics()
    }

    private func refreshDiagnostics() {
        let metadata = storageService.loadReloadMetadata()
        safariDiagnostics = SafariDiagnostics(
            extensionRun: storageService.loadExtensionRun(),
            lastReloadAt: metadata.lastSuccessfulReloadAt,
            lastReloadError: metadata.lastReloadErrorMessage,
            currentBuild: currentBuild,
            lastReloadAttempts: metadata.lastReloadAttempts,
            reloadOutdated: ReloadPolicy.versionChanged(since: metadata, osVersion: osVersion, build: currentBuild)
        )
    }
}

// MARK: - DEBUG demo (compiled out of Release)

#if DEBUG
/// Launch arguments for Simulator screenshots. Screen Time auth does not work there.
///  -demoHome        home screen with sample data
///  -demoTap         Safari-only: tap-to-unlock screen at 412 taps
///  -demoUnlock      Screen Time: vault-code unlock screen (code 1234)
///  -demoOnboarding  fresh onboarding, step 1 (Safari-only build: Safari switch shows Off)
/// Modifiers (App Store screenshots):
///  -demoSafariOn    onboarding: Safari switch shows On
///  -demoTip         onboarding: open on the final tip screen
///  -demoPair        Screen Time onboarding: open on "pair vault code"
///  -demoContentBlockers onboarding: open on the "Check Safari's Content Blockers" step (Safari-only build)
///  -demoLockout     Screen Time: 5 wrong codes entered → 1 h lockout
///  -demoUnlocked    Screen Time home: right code entered (2-min window open)
///  -demoInstalls    Screen Time home: installs window open (big countdown)
///  -demoExtraSites  home: add a few user sites to the sample list
///  -demoScrollY 0.9 home: initial scroll position, 0 = top, 1 = bottom
enum DemoMode: String {
    case home = "-demoHome"
    case tap = "-demoTap"
    case unlock = "-demoUnlock"
    case onboarding = "-demoOnboarding"

    static let current: DemoMode? = ProcessInfo.processInfo.arguments.lazy.compactMap(DemoMode.init(rawValue:)).first

    static func has(_ flag: String) -> Bool { ProcessInfo.processInfo.arguments.contains(flag) }

    /// Value after `-demoScrollY`, clamped to 0...1.
    static var scrollY: Double? {
        let args = ProcessInfo.processInfo.arguments
        guard let i = args.firstIndex(of: "-demoScrollY"), i + 1 < args.count,
              let y = Double(args[i + 1]) else { return nil }
        return min(max(y, 0), 1)
    }
}

/// Frozen clock for the demo tap screen.
private final class DemoClock {
    var now = Date()
}

extension BlockerViewModel {
    static func makeForLaunch() -> BlockerViewModel {
        guard let mode = DemoMode.current else { return BlockerViewModel() }
        return demo(mode)
    }

    static func demo(_ mode: DemoMode) -> BlockerViewModel {
        let suite = "com.ranax.weblock.demo"
        UserDefaults().removePersistentDomain(forName: suite)
        let storage = StorageService(suiteName: suite)
        let isSetUp = mode != .onboarding
        if isSetUp {
            try? storage.save(BlockSettings(
                blockedDomains: AppConfiguration.defaultBlockedDomains
                    + (DemoMode.has("-demoExtraSites") ? ["bsky.app", "espn.com", "facebook.com"] : []),
                blockedKeywords: ["shorts", "trailer"],
                isBlockingEnabled: true
            ))
            storage.isOnboardingComplete = true
        }

        var tapUnlock = TapUnlock()
        if mode == .tap {
            let clock = DemoClock()
            tapUnlock = TapUnlock(clock: { clock.now })
            for _ in 0..<412 {
                clock.now = clock.now.addingTimeInterval(0.3)
                tapUnlock.tap()
            }
        }

        // Demo vault lives in memory: never touches the real Keychain. Code 1234.
        let vault = VaultLockService(store: InMemorySecureStore(), iterations: 1_000)
        if isSetUp {
            vault.pair("1234")
            if DemoMode.has("-demoLockout") {
                for _ in 0..<LockoutPolicy.triesPerRound { _ = vault.attempt("0000") }
            }
        }

        let safariOn = mode != .onboarding || DemoMode.has("-demoSafariOn")
        let model = BlockerViewModel(
            storageService: storage,
            tapUnlock: tapUnlock,
            vaultService: vault,
            relockNotice: RelockNotice.none,
            revokeScreenTime: {},
            reloadAction: {},
            stateLookupAction: { safariOn }
        )
        #if SCREEN_TIME
        // Demo data never touches real Screen Time.
        model.isDemo = true
        model.refreshScreenTimeStatus()
        if mode == .home && (DemoMode.has("-demoUnlocked") || DemoMode.has("-demoInstalls")) {
            model.enterVaultCode("1234")
            if DemoMode.has("-demoInstalls") { model.allowInstalls() }
            model.message = nil
        }
        #endif
        return model
    }
}
#endif

enum DurationText {
    /// "1h 05m", "1m 04s", "45s"
    static func short(_ interval: TimeInterval) -> String {
        let total = max(0, Int(interval.rounded(.up)))
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        let seconds = total % 60
        if hours > 0 { return "\(hours)h \(minutes)m" }
        if minutes > 0 { return String(format: "%dm %02ds", minutes, seconds) }
        return "\(seconds)s"
    }

    /// Big countdown: "1:52", "0:07".
    static func clock(_ interval: TimeInterval) -> String {
        let total = max(0, Int(interval.rounded(.up)))
        return String(format: "%d:%02d", total / 60, total % 60)
    }

    /// VoiceOver: "1 hour 5 minutes", "4 minutes 2 seconds".
    static func spoken(_ interval: TimeInterval) -> String {
        let formatter = DateComponentsFormatter()
        formatter.unitsStyle = .full
        formatter.allowedUnits = interval >= 3600 ? [.day, .hour, .minute] : [.minute, .second]
        return formatter.string(from: max(0, interval.rounded(.up))) ?? short(interval)
    }
}

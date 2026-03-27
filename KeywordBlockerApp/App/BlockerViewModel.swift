import Combine
import Foundation

@MainActor
final class BlockerViewModel: ObservableObject {
    @Published var isBlockingEnabled: Bool
    @Published var blockedDomains: [String]
    @Published var blockedKeywords: [String]
    @Published var newDomain = ""
    @Published var newKeyword = ""
    @Published var transientMessage: String?
    @Published private(set) var isReloading = false
    @Published private(set) var isReloadScheduled = false
    @Published private(set) var isCheckingExtensionState = false
    @Published private(set) var extensionIsEnabled: Bool?
    @Published private(set) var extensionStateErrorMessage: String?
    @Published private(set) var lastSuccessfulReloadAt: Date?
    @Published private(set) var lastReloadErrorMessage: String?

    private let storageService: StorageService
    private let reloadAction: () async throws -> Void
    private let stateLookupAction: () async throws -> Bool
    private var scheduledReloadTask: Task<Void, Never>?

    init(
        storageService: StorageService = StorageService(),
        reloadAction: @escaping () async throws -> Void = {
            try await BlockerReloadService.reloadContentBlocker()
        },
        stateLookupAction: @escaping () async throws -> Bool = {
            try await BlockerReloadService.fetchContentBlockerEnabled()
        }
    ) {
        self.storageService = storageService
        self.reloadAction = reloadAction
        self.stateLookupAction = stateLookupAction

        let initialSettings = storageService.load()
        let reloadMetadata = storageService.loadReloadMetadata()
        self.isBlockingEnabled = initialSettings.isBlockingEnabled
        self.blockedDomains = initialSettings.blockedDomains
        self.blockedKeywords = initialSettings.blockedKeywords
        self.transientMessage = Self.loadedMessage(for: initialSettings)
        self.extensionIsEnabled = reloadMetadata.lastKnownExtensionEnabled
        self.lastSuccessfulReloadAt = reloadMetadata.lastSuccessfulReloadAt
        self.lastReloadErrorMessage = reloadMetadata.lastReloadErrorMessage
    }

    func setBlockingEnabled(_ enabled: Bool) {
        isBlockingEnabled = enabled
        transientMessage = enabled
            ? "Blocking turned on. Safari will refresh automatically."
            : "Blocking turned off. Your saved list stays on this iPhone."
        persistAndScheduleReload()
    }

    func addDomain() {
        guard let normalized = BlockInputNormalizer.normalizeDomain(newDomain) else {
            transientMessage = "Enter a valid website like netflix.com."
            return
        }

        guard !blockedDomains.contains(normalized) else {
            transientMessage = "\(normalized) is already blocked."
            newDomain = ""
            return
        }

        blockedDomains.append(normalized)
        blockedDomains.sort()
        newDomain = ""
        transientMessage = "Added \(normalized). Safari will refresh automatically."
        persistAndScheduleReload()
    }

    func addKeyword() {
        guard let normalized = BlockInputNormalizer.normalizeKeyword(newKeyword) else {
            transientMessage = "Enter a keyword or phrase to block."
            return
        }

        guard !blockedKeywords.contains(normalized) else {
            transientMessage = "\"\(normalized)\" is already blocked."
            newKeyword = ""
            return
        }

        blockedKeywords.append(normalized)
        blockedKeywords.sort()
        newKeyword = ""
        transientMessage = "Added keyword \"\(normalized)\". Safari will refresh automatically."
        persistAndScheduleReload()
    }

    func deleteDomains(at offsets: IndexSet) {
        for offset in offsets.sorted(by: >) {
            blockedDomains.remove(at: offset)
        }
        transientMessage = "Removed website. Safari will refresh automatically."
        persistAndScheduleReload()
    }

    func deleteKeywords(at offsets: IndexSet) {
        for offset in offsets.sorted(by: >) {
            blockedKeywords.remove(at: offset)
        }
        transientMessage = "Removed keyword. Safari will refresh automatically."
        persistAndScheduleReload()
    }

    var statusIconName: String {
        if isCheckingExtensionState {
            return "arrow.triangle.2.circlepath"
        }

        if extensionIsEnabled == false {
            return "shield.slash"
        }

        if !isBlockingEnabled {
            return "hand.raised"
        }

        if lastReloadErrorMessage != nil {
            return "exclamationmark.shield"
        }

        return "checkmark.shield.fill"
    }

    var statusTitle: String {
        if isCheckingExtensionState {
            return "Checking Safari status"
        }

        if extensionIsEnabled == false {
            return "Enable the Safari extension"
        }

        if !isBlockingEnabled {
            return "Blocking is paused"
        }

        if lastReloadErrorMessage != nil {
            return "Saved locally, Safari needs a retry"
        }

        return "Blocking is active in Safari"
    }

    var statusDetail: String {
        if let extensionStateErrorMessage {
            return extensionStateErrorMessage
        }

        if extensionIsEnabled == false {
            return "Open Settings > Apps > Safari > Extensions and turn on Keyword Blocker."
        }

        if !isBlockingEnabled {
            return "Your rules stay saved on this iPhone, but Safari will not block anything until you turn blocking back on."
        }

        if let lastReloadErrorMessage {
            return "Your latest changes are saved on this iPhone, but Safari could not reload them yet: \(lastReloadErrorMessage)"
        }

        if let lastSuccessfulReloadAt {
            return "Safari is using your saved rules. Last updated \(Self.statusDateFormatter.localizedString(for: lastSuccessfulReloadAt, relativeTo: .now))."
        }

        return "Add websites or keywords and Safari will update automatically."
    }

    var runtimeFootnote: String {
        "Saved only on this iPhone. Affects Safari only. Keeps working after you close the app."
    }

    var showsSetupInstructions: Bool {
        extensionIsEnabled == false
    }

    var canRetryReload: Bool {
        lastReloadErrorMessage != nil
    }

    var showsActivityIndicator: Bool {
        isReloadScheduled || isReloading || isCheckingExtensionState
    }

    var activityText: String {
        if isCheckingExtensionState {
            return "Checking Safari extension..."
        }

        if isReloading {
            return "Updating Safari rules..."
        }

        return "Saving your changes..."
    }

    func refreshRuntimeState() async {
        isCheckingExtensionState = true
        defer { isCheckingExtensionState = false }

        do {
            extensionIsEnabled = try await stateLookupAction()
            extensionStateErrorMessage = nil
        } catch {
            extensionIsEnabled = nil
            extensionStateErrorMessage = "Could not read Safari extension status right now. Open Safari settings if this keeps happening."
        }

        persistReloadMetadata()
    }

    func retryReload() async {
        scheduledReloadTask?.cancel()
        isReloadScheduled = false
        await performReload()
    }

    private func currentSettings() -> BlockSettings {
        BlockSettings(
            blockedDomains: blockedDomains,
            blockedKeywords: blockedKeywords,
            isBlockingEnabled: isBlockingEnabled
        ).normalized()
    }

    private static func loadedMessage(for settings: BlockSettings) -> String {
        "Loaded \(settings.blockedDomains.count) websites and \(settings.blockedKeywords.count) keywords."
    }

    private func persistAndScheduleReload() {
        do {
            try storageService.save(currentSettings())
        } catch {
            transientMessage = "Could not save your changes on this iPhone: \(error.localizedDescription)"
            return
        }

        scheduleAutomaticReload()
    }

    private func scheduleAutomaticReload() {
        scheduledReloadTask?.cancel()
        isReloadScheduled = true

        scheduledReloadTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(450))
            guard !Task.isCancelled, let self else {
                return
            }

            await self.performReload()
        }
    }

    private func performReload() async {
        isReloadScheduled = false
        isReloading = true
        defer { isReloading = false }

        do {
            try await reloadAction()
            lastSuccessfulReloadAt = .now
            lastReloadErrorMessage = nil
            transientMessage = "Safari updated automatically."
        } catch {
            lastReloadErrorMessage = error.localizedDescription
            transientMessage = "Saved on this iPhone, but Safari could not reload yet."
        }

        persistReloadMetadata()
        await refreshRuntimeState()
    }

    private func persistReloadMetadata() {
        let metadata = ReloadMetadata(
            lastSuccessfulReloadAt: lastSuccessfulReloadAt,
            lastReloadErrorMessage: lastReloadErrorMessage,
            lastKnownExtensionEnabled: extensionIsEnabled
        )

        try? storageService.saveReloadMetadata(metadata)
    }

    private static let statusDateFormatter: RelativeDateTimeFormatter = {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .full
        return formatter
    }()
}

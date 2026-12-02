import Foundation

public final class StorageService {
    private let suiteName: String
    private let defaultsProvider: (String) -> UserDefaults?
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    public init(
        suiteName: String = AppConfiguration.appGroupIdentifier,
        defaultsProvider: @escaping (String) -> UserDefaults? = { UserDefaults(suiteName: $0) }
    ) {
        self.suiteName = suiteName
        self.defaultsProvider = defaultsProvider
    }

    public func load() -> BlockSettings {
        loadSaved() ?? .defaultValue
    }

    /// The saved settings, or `nil` when nothing is saved or the blob can't be decoded.
    public func loadSaved() -> BlockSettings? {
        guard let data = defaults.data(forKey: AppConfiguration.storageKey),
              let settings = try? decoder.decode(BlockSettings.self, from: data) else {
            return nil
        }

        return settings.normalized()
    }

    public func save(_ settings: BlockSettings) throws {
        let data = try encoder.encode(settings.normalized())
        defaults.set(data, forKey: AppConfiguration.storageKey)
    }

    public func loadReloadMetadata() -> ReloadMetadata {
        guard let data = defaults.data(forKey: AppConfiguration.reloadMetadataKey),
              let metadata = try? decoder.decode(ReloadMetadata.self, from: data) else {
            return .empty
        }

        return metadata
    }

    public func saveReloadMetadata(_ metadata: ReloadMetadata) throws {
        let data = try encoder.encode(metadata)
        defaults.set(data, forKey: AppConfiguration.reloadMetadataKey)
    }

    /// Last time Safari ran the content blocker extension (written by the extension).
    public func loadExtensionRun() -> ExtensionRunRecord? {
        guard let data = defaults.data(forKey: AppConfiguration.extensionRunKey) else { return nil }
        return try? decoder.decode(ExtensionRunRecord.self, from: data)
    }

    public func saveExtensionRun(_ record: ExtensionRunRecord) {
        guard let data = try? encoder.encode(record) else { return }
        defaults.set(data, forKey: AppConfiguration.extensionRunKey)
    }

    /// Drops the old 24h-wait lock state saved by earlier builds. Never decoded, so any
    /// old or corrupt value is harmless; this only tidies the App Group. Safe to call often.
    public func removeLegacyLockState() {
        defaults.removeObject(forKey: AppConfiguration.legacyLockStateKey)
    }

    /// Raw encoded `FamilyActivitySelection` (kept opaque so the extension and tests
    /// do not need FamilyControls).
    public func loadAppSelectionData() -> Data? {
        defaults.data(forKey: AppConfiguration.appSelectionKey)
    }

    public func saveAppSelectionData(_ data: Data?) {
        defaults.set(data, forKey: AppConfiguration.appSelectionKey)
    }

    public var isOnboardingComplete: Bool {
        get { defaults.bool(forKey: AppConfiguration.onboardingCompleteKey) }
        set { defaults.set(newValue, forKey: AppConfiguration.onboardingCompleteKey) }
    }

    private var defaults: UserDefaults {
        defaultsProvider(suiteName) ?? .standard
    }
}

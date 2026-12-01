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
        guard let data = defaults.data(forKey: AppConfiguration.storageKey),
              let settings = try? decoder.decode(BlockSettings.self, from: data) else {
            return .defaultValue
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

    public func loadLockState() -> LockState {
        guard let data = defaults.data(forKey: AppConfiguration.lockStateKey),
              let state = try? decoder.decode(LockState.self, from: data) else {
            return .locked
        }

        return state
    }

    public func saveLockState(_ state: LockState) throws {
        let data = try encoder.encode(state)
        defaults.set(data, forKey: AppConfiguration.lockStateKey)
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

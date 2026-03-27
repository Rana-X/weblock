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

    private var defaults: UserDefaults {
        defaultsProvider(suiteName) ?? .standard
    }
}

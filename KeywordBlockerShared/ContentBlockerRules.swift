import Foundation

/// What the Safari content blocker extension hands to Safari. Shared so tests run the
/// exact same path as `ContentBlockerRequestHandler`.
public enum ContentBlockerRules {
    /// Rules JSON plus where it came from and how many rules it holds.
    public struct Output: Equatable, Sendable {
        public let data: Data
        public let ruleCount: Int
        public let source: ExtensionRunRecord.Source

        public init(data: Data, ruleCount: Int, source: ExtensionRunRecord.Source) {
            self.data = data
            self.ruleCount = ruleCount
            self.source = source
        }
    }

    /// Name of the static fallback list inside the extension bundle (`blockerList.json`).
    /// It holds the 21 defaults in exactly the format `BlockRuleCompiler` produces;
    /// `BundledFallbackListTests` keeps it in sync.
    public static let bundledResourceName = "blockerList"
    public static let bundledResourceExtension = "json"

    static let lastResortJSON = #"[{"action":{"type":"block"},"trigger":{"url-filter":"^weblock-placeholder:never-matches$"}}]"#

    /// The JSON the bundled `blockerList.json` must contain: the defaults, compiled.
    public static func defaultListJSON(compiler: BlockRuleCompiler = BlockRuleCompiler()) throws -> Data {
        try compiler.compileJSONData(from: .defaultValue)
    }

    /// Rules for the saved settings. Never empty, never throws:
    /// missing/corrupt settings → the 21 defaults; paused → one placeholder rule;
    /// encoding fails → the bundled static list; that missing too → last resort.
    public static func output(
        storage: StorageService = StorageService(),
        compiler: BlockRuleCompiler = BlockRuleCompiler(),
        bundledFallback: () -> Data? = { nil }
    ) -> Output {
        let saved = storage.loadSaved()
        let settings = saved ?? .defaultValue
        let rules = compiler.compileRules(from: settings)
        if let data = try? compiler.compileJSONData(from: settings) {
            let isPlaceholder = rules == [BlockRuleCompiler.placeholderRule]
            let source: ExtensionRunRecord.Source = isPlaceholder ? .placeholder : (saved == nil ? .defaults : .saved)
            return Output(data: data, ruleCount: rules.count, source: source)
        }
        if let data = try? compiler.compileJSONData(from: .defaultValue) {
            return Output(data: data, ruleCount: compiler.compileRules(from: .defaultValue).count, source: .defaults)
        }
        return fallbackOutput(bundled: bundledFallback())
    }

    /// Used when the computed list can't be handed to Safari. Prefers the bundled
    /// static list; the hand-written last-resort rule only if that is unreadable too.
    public static func fallbackOutput(bundled: Data?) -> Output {
        if let bundled, let count = ruleCount(in: bundled), count > 0 {
            return Output(data: bundled, ruleCount: count, source: .bundled)
        }
        return Output(data: Data(lastResortJSON.utf8), ruleCount: 1, source: .lastResort)
    }

    /// Number of rules in a JSON array, or nil if it isn't one.
    public static func ruleCount(in data: Data) -> Int? {
        (try? JSONSerialization.jsonObject(with: data) as? [Any])?.count
    }

    /// Rules JSON for the saved settings (see `output`).
    public static func jsonData(
        storage: StorageService = StorageService(),
        compiler: BlockRuleCompiler = BlockRuleCompiler()
    ) -> Data {
        output(storage: storage, compiler: compiler).data
    }
}

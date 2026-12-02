import Foundation

/// What the Safari content blocker extension hands to Safari. Shared so tests run the
/// exact same path as `ContentBlockerRequestHandler`.
public enum ContentBlockerRules {
    /// Rules JSON plus where it came from and how many rules it holds.
    public struct Output: Equatable, Sendable {
        public let data: Data
        public let ruleCount: Int
        public let source: ExtensionRunRecord.Source
    }

    static let lastResortJSON = #"[{"action":{"type":"block"},"trigger":{"url-filter":"^weblock-placeholder:never-matches$"}}]"#

    /// Rules for the saved settings. Never empty, never throws:
    /// missing/corrupt settings → the 21 defaults; paused → one placeholder rule.
    public static func output(
        storage: StorageService = StorageService(),
        compiler: BlockRuleCompiler = BlockRuleCompiler()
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
        // Last resort, hand-written so it can't fail: still a valid, non-empty list.
        return Output(data: Data(lastResortJSON.utf8), ruleCount: 1, source: .lastResort)
    }

    /// Rules JSON for the saved settings (see `output`).
    public static func jsonData(
        storage: StorageService = StorageService(),
        compiler: BlockRuleCompiler = BlockRuleCompiler()
    ) -> Data {
        output(storage: storage, compiler: compiler).data
    }
}

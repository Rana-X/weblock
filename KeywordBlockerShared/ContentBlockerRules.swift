import Foundation

/// What the Safari content blocker extension hands to Safari. Shared so tests run the
/// exact same path as `ContentBlockerRequestHandler`.
public enum ContentBlockerRules {
    /// Rules JSON for the saved settings. Never empty, never throws:
    /// missing/corrupt settings → the 21 defaults; paused → one placeholder rule.
    public static func jsonData(
        storage: StorageService = StorageService(),
        compiler: BlockRuleCompiler = BlockRuleCompiler()
    ) -> Data {
        if let data = try? compiler.compileJSONData(from: storage.load()) {
            return data
        }
        if let data = try? compiler.compileJSONData(from: .defaultValue) {
            return data
        }
        // Last resort, hand-written so it can't fail: still a valid, non-empty list.
        return Data(#"[{"action":{"type":"block"},"trigger":{"url-filter":"^weblock-placeholder:never-matches$"}}]"#.utf8)
    }
}

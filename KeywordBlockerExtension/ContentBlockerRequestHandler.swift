import Foundation
import os

final class ContentBlockerRequestHandler: NSObject, NSExtensionRequestHandling {
    private static let log = Logger(subsystem: "com.ranax.weblock", category: "ContentBlocker")

    /// Never calls `cancelRequest`. Safari tries to compile a content blocker on its own only
    /// once; a cancelled or failed request burns that try and leaves Safari with no list
    /// until the app reloads it. So on any failure (temp-file write before first unlock,
    /// App Group read, encoding) this hands Safari the static `blockerList.json` shipped in
    /// this bundle, which is always readable.
    func beginRequest(with context: NSExtensionContext) {
        // Always a valid, non-empty list (defaults if nothing is saved yet). Safari
        // rejects the whole list when it is empty or any rule is invalid.
        let storage = StorageService()
        var output = ContentBlockerRules.output(storage: storage, bundledFallback: Self.bundledData)

        var attachment: NSItemProvider?
        do {
            attachment = try Self.attachment(writing: output.data)
        } catch {
            Self.log.error("Writing Safari rules failed: \(error.localizedDescription, privacy: .public). Using bundled list.")
        }
        if attachment == nil {
            output = ContentBlockerRules.fallbackOutput(bundled: Self.bundledData())
            attachment = Self.bundledAttachment(for: output)
        }

        // Breadcrumb for the app's Home screen: proves on device that Safari ran us.
        storage.saveExtensionRun(ExtensionRunRecord(
            ranAt: Date(),
            ruleCount: output.ruleCount,
            byteCount: output.data.count,
            source: output.source,
            buildNumber: Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String
        ))

        Self.log.info("Returning \(output.ruleCount) rules (\(output.data.count) bytes, \(output.source.rawValue, privacy: .public)).")
        let item = NSExtensionItem()
        item.attachments = attachment.map { [$0] } ?? []
        context.completeRequest(returningItems: [item], completionHandler: nil)
    }

    // MARK: - Attachments

    private static var bundledURL: URL? {
        Bundle.main.url(
            forResource: ContentBlockerRules.bundledResourceName,
            withExtension: ContentBlockerRules.bundledResourceExtension
        )
    }

    private static func bundledData() -> Data? {
        bundledURL.flatMap { try? Data(contentsOf: $0) }
    }

    /// Normal path: write the computed list to a temp file and attach it.
    private static func attachment(writing data: Data) throws -> NSItemProvider {
        let outputURL = FileManager.default.temporaryDirectory.appendingPathComponent("blockerList.json")
        try data.write(to: outputURL, options: .atomic)
        guard let provider = NSItemProvider(contentsOf: outputURL) else {
            throw NSError(
                domain: "KeywordBlockerExtension",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: "Could not create the Safari rules attachment."]
            )
        }
        return provider
    }

    /// Fallback path: the read-only file in this bundle, else the same bytes in memory.
    private static func bundledAttachment(for output: ContentBlockerRules.Output) -> NSItemProvider {
        if output.source == .bundled, let url = bundledURL, let provider = NSItemProvider(contentsOf: url) {
            return provider
        }
        return NSItemProvider(item: output.data as NSData, typeIdentifier: "public.json")
    }
}

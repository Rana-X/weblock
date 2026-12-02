import Foundation
import os

final class ContentBlockerRequestHandler: NSObject, NSExtensionRequestHandling {
    private static let log = Logger(subsystem: "com.ranax.weblock", category: "ContentBlocker")

    func beginRequest(with context: NSExtensionContext) {
        // Always a valid, non-empty list (defaults if nothing is saved yet). Safari
        // rejects the whole list when it is empty or any rule is invalid.
        let data = ContentBlockerRules.jsonData()
        do {
            let outputURL = try makeRulesFile(with: data)
            guard let attachment = NSItemProvider(contentsOf: outputURL) else {
                throw NSError(
                    domain: "KeywordBlockerExtension",
                    code: 1,
                    userInfo: [NSLocalizedDescriptionKey: "Could not create the Safari rules attachment."]
                )
            }
            Self.log.info("Returning \(data.count) bytes of Safari rules.")
            let item = NSExtensionItem()
            item.attachments = [attachment]
            context.completeRequest(returningItems: [item], completionHandler: nil)
        } catch {
            Self.log.error("Returning Safari rules failed: \(error.localizedDescription, privacy: .public)")
            context.cancelRequest(withError: error)
        }
    }

    private func makeRulesFile(with data: Data) throws -> URL {
        let outputURL = FileManager.default.temporaryDirectory.appendingPathComponent("blockerList.json")
        try data.write(to: outputURL, options: .atomic)
        return outputURL
    }
}

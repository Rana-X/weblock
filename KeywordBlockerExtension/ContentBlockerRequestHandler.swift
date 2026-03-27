import Foundation

final class ContentBlockerRequestHandler: NSObject, NSExtensionRequestHandling {
    private let storageService = StorageService()
    private let compiler = BlockRuleCompiler()

    func beginRequest(with context: NSExtensionContext) {
        do {
            let settings = storageService.load()
            let data = try compiler.compileJSONData(from: settings)
            let outputURL = try makeRulesFile(with: data)

            guard let attachment = NSItemProvider(contentsOf: outputURL) else {
                throw NSError(
                    domain: "KeywordBlockerExtension",
                    code: 1,
                    userInfo: [NSLocalizedDescriptionKey: "Could not create the Safari rules attachment."]
                )
            }

            let item = NSExtensionItem()
            item.attachments = [attachment]
            context.completeRequest(returningItems: [item], completionHandler: nil)
        } catch {
            context.cancelRequest(withError: error)
        }
    }

    private func makeRulesFile(with data: Data) throws -> URL {
        let folder = FileManager.default.temporaryDirectory
        let outputURL = folder.appendingPathComponent("blockerList.json")
        try data.write(to: outputURL, options: .atomic)
        return outputURL
    }
}

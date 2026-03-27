import Foundation
import SafariServices

enum BlockerReloadService {
    static func reloadContentBlocker() async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            SFContentBlockerManager.reloadContentBlocker(
                withIdentifier: AppConfiguration.blockerExtensionIdentifier
            ) { error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume(returning: ())
                }
            }
        }
    }

    static func fetchContentBlockerEnabled() async throws -> Bool {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Bool, Error>) in
            SFContentBlockerManager.getStateOfContentBlocker(
                withIdentifier: AppConfiguration.blockerExtensionIdentifier
            ) { state, error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume(returning: state?.isEnabled ?? false)
                }
            }
        }
    }
}

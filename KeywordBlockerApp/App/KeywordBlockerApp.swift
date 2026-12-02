import BackgroundTasks
import SwiftUI
import os

@main
struct KeywordBlockerApp: App {
    @StateObject private var viewModel = KeywordBlockerApp.makeViewModel()
    @Environment(\.scenePhase) private var scenePhase

    private static func makeViewModel() -> BlockerViewModel {
        #if DEBUG
        return BlockerViewModel.makeForLaunch()
        #else
        return BlockerViewModel()
        #endif
    }

    var body: some Scene {
        let model = viewModel
        WindowGroup {
            ContentView(viewModel: viewModel)
                .tint(Theme.accent)
                .task {
                    BackgroundReload.schedule()
                    await viewModel.refreshAll()
                }
                .onChange(of: scenePhase) { _, phase in
                    // Re-apply on every foreground so settings can never drift.
                    if phase == .active {
                        Task { await viewModel.refreshAll() }
                    } else if phase == .background {
                        // Leaving the app wipes "tap Disable" progress.
                        viewModel.appDidEnterBackground()
                        BackgroundReload.schedule()
                    }
                }
        }
        // Reloads Safari's list while the app is closed (after iOS updates, or when Safari
        // lost its compiled list). iOS decides when; it's best effort.
        .backgroundTask(.appRefresh(ReloadPolicy.backgroundTaskIdentifier)) {
            BackgroundReload.schedule() // keep the chain going
            await model.backgroundRefresh()
        }
    }
}

/// `BGAppRefreshTask` scheduling for the Safari list reload.
enum BackgroundReload {
    private static let log = Logger(subsystem: "com.ranax.weblock", category: "Background")

    /// Asks iOS for the next background reload. Replaces any pending request.
    /// Fails on the Simulator (no background tasks there); that's fine.
    static func schedule() {
        let request = BGAppRefreshTaskRequest(identifier: ReloadPolicy.backgroundTaskIdentifier)
        request.earliestBeginDate = Date(timeIntervalSinceNow: ReloadPolicy.backgroundInterval)
        do {
            try BGTaskScheduler.shared.submit(request)
        } catch {
            log.error("Background reload not scheduled: \(String(describing: error), privacy: .public)")
        }
    }
}

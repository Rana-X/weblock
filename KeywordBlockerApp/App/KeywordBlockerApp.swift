import SwiftUI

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
        WindowGroup {
            ContentView(viewModel: viewModel)
                .tint(Theme.accent)
                .task { await viewModel.refreshAll() }
                .onChange(of: scenePhase) { _, phase in
                    // Re-apply on every foreground so settings can never drift.
                    if phase == .active {
                        Task { await viewModel.refreshAll() }
                    } else if phase == .background {
                        // Leaving the app wipes "tap Disable" progress.
                        viewModel.appDidEnterBackground()
                    }
                }
        }
    }
}

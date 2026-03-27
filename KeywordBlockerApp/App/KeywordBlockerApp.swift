import SwiftUI

@main
struct KeywordBlockerApp: App {
    @StateObject private var viewModel = BlockerViewModel()

    var body: some Scene {
        WindowGroup {
            ContentView(viewModel: viewModel)
        }
    }
}

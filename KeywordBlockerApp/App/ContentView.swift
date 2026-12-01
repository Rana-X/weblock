import SwiftUI

struct ContentView: View {
    @ObservedObject var viewModel: BlockerViewModel

    var body: some View {
        if viewModel.isOnboardingComplete && !viewModel.isShowingSetupTip {
            HomeView(viewModel: viewModel)
        } else {
            OnboardingView(viewModel: viewModel)
        }
    }
}

/// Big, simple, high-contrast primary button.
struct BigButton: View {
    let title: String
    var systemImage: String?
    var role: ButtonRole?
    let action: () -> Void

    init(_ title: String, systemImage: String? = nil, role: ButtonRole? = nil, action: @escaping () -> Void) {
        self.title = title
        self.systemImage = systemImage
        self.role = role
        self.action = action
    }

    var body: some View {
        Button(role: role, action: action) {
            HStack {
                if let systemImage { Image(systemName: systemImage) }
                Text(title)
            }
            .font(.title3.bold())
            .frame(maxWidth: .infinity, minHeight: 56)
        }
        .buttonStyle(.borderedProminent)
        .buttonBorderShape(.roundedRectangle(radius: 14))
    }
}

#Preview {
    ContentView(viewModel: BlockerViewModel())
}

import SwiftUI

struct ContentView: View {
    @ObservedObject var viewModel: BlockerViewModel

    var body: some View {
        Group {
            #if DEBUG && SCREEN_TIME
            if DemoMode.current == .unlock {
                VaultUnlockView(viewModel: viewModel)
            } else {
                router
            }
            #elseif DEBUG
            if DemoMode.current == .tap {
                TapUnlockView(viewModel: viewModel)
            } else {
                router
            }
            #else
            router
            #endif
        }
        .background(Theme.bg.ignoresSafeArea())
        .animation(Theme.spring, value: viewModel.isSetUp && !viewModel.isShowingSetupTip)
    }

    @ViewBuilder
    private var router: some View {
        // Screen Time build: also needs a paired vault code (users updating from the
        // Safari-only 1.1 go through setup once).
        if viewModel.isSetUp && !viewModel.isShowingSetupTip {
            HomeView(viewModel: viewModel)
                .transition(.opacity)
        } else {
            OnboardingView(viewModel: viewModel)
                .transition(.opacity)
        }
    }
}

/// Calm one-line toast at the bottom. Tap to dismiss. Fades after a few seconds.
struct MessageToast: View {
    @Binding var message: String?

    var body: some View {
        if let message {
            Text(message)
                .textRole(.body, weight: .medium)
                .foregroundStyle(Theme.ink)
                .multilineTextAlignment(.center)
                .wraps()
                .padding(.horizontal, 20)
                .padding(.vertical, 14)
                .frame(maxWidth: .infinity)
                .background(Theme.surface, in: RoundedRectangle(cornerRadius: Theme.buttonRadius, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: Theme.buttonRadius, style: .continuous)
                        .strokeBorder(Theme.hairline, lineWidth: 1)
                }
                .padding(.horizontal, Theme.margin)
                .padding(.bottom, 8)
                .transition(.opacity.combined(with: .move(edge: .bottom)))
                .onTapGesture { withAnimation(Theme.spring) { self.message = nil } }
                .accessibilityAddTraits(.isStaticText)
                .accessibilityHint("Tap to close.")
                .task(id: message) {
                    try? await Task.sleep(for: .seconds(4))
                    guard !Task.isCancelled else { return }
                    withAnimation(Theme.spring) { self.message = nil }
                }
        }
    }
}

#Preview {
    ContentView(viewModel: BlockerViewModel())
}

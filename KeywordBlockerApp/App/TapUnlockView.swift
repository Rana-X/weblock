import Combine
import SwiftUI

/// Full-screen "tap Disable 1000 times" unlock.
/// The button jumps to a new random spot after every tap.
struct TapUnlockView: View {
    @ObservedObject var viewModel: BlockerViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var buttonCenter: CGPoint?

    private let buttonSize = CGSize(width: 200, height: 96)
    private let ticker = Timer.publish(every: 0.5, on: .main, in: .common).autoconnect()

    var body: some View {
        VStack(spacing: 12) {
            HStack {
                Spacer()
                Button("Quit") { dismiss() }
                    .font(.title3.bold())
                    .frame(minWidth: 44, minHeight: 44)
            }

            if viewModel.isTapWindowOpen {
                unlockedContent
            } else {
                tappingContent
            }
        }
        .padding(16)
        .onReceive(ticker) { _ in viewModel.tick() }
    }

    // MARK: Tapping

    @ViewBuilder
    private var tappingContent: some View {
        Text("\(viewModel.tapCount) / \(viewModel.tapTarget)")
            .font(.system(size: 64, weight: .heavy, design: .rounded))
            .monospacedDigit()
            .minimumScaleFactor(0.5)
            .lineLimit(1)
            .accessibilityLabel("\(viewModel.tapCount) of \(viewModel.tapTarget) taps")

        Text("Urge passes. Keep tapping or quit.")
            .font(.title2.bold())
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)

        Text("Stop for 10s and it goes back to 0.")
            .font(.title3)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)

        GeometryReader { geo in
            Button {
                viewModel.tapDisable()
                buttonCenter = viewModel.nextDisableButtonCenter(in: geo.size, buttonSize: buttonSize)
            } label: {
                Text("Disable")
                    .font(.largeTitle.bold())
                    .foregroundStyle(.white)
                    .frame(width: buttonSize.width, height: buttonSize.height)
                    .background(Color.red, in: RoundedRectangle(cornerRadius: 20))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            // Same view identity on every jump, so VoiceOver focus stays on the button.
            .position(buttonCenter ?? CGPoint(x: geo.size.width / 2, y: geo.size.height / 2))
            .accessibilityLabel("Disable")
            .accessibilityValue("\(viewModel.tapCount) of \(viewModel.tapTarget)")
            .accessibilityHint("Tap \(viewModel.tapTarget) times to unlock.")
        }
    }

    // MARK: Unlocked

    @ViewBuilder
    private var unlockedContent: some View {
        Spacer()
        Image(systemName: "lock.open.fill")
            .font(.system(size: 64, weight: .bold))
            .foregroundStyle(.orange)
            .accessibilityHidden(true)
        Text("Unlocked")
            .font(.largeTitle.bold())
        Text("\(DurationText.short(viewModel.unlockRemaining)) left. One change.")
            .font(.title2)
            .multilineTextAlignment(.center)
        Spacer()
        BigButton("Go", systemImage: "arrow.right") { dismiss() }
    }
}

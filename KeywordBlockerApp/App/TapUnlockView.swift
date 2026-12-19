// Safari-only build. The Screen Time build unlocks with the vault code (VaultUnlockView).
#if !SCREEN_TIME
import Combine
import SwiftUI

/// Full-screen "tap 1000 times" unlock.
/// The Tap button jumps to a new random spot after every tap.
struct TapUnlockView: View {
    @ObservedObject var viewModel: BlockerViewModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var buttonCenter: CGPoint?

    @ScaledMetric(relativeTo: .title) private var buttonWidth: CGFloat = 168
    @ScaledMetric(relativeTo: .title) private var buttonHeight: CGFloat = 72

    private var buttonSize: CGSize { CGSize(width: buttonWidth, height: buttonHeight) }
    private let ticker = Timer.publish(every: 0.5, on: .main, in: .common).autoconnect()

    private var progress: Double {
        guard viewModel.tapTarget > 0 else { return 0 }
        return viewModel.isTapWindowOpen ? 1 : Double(viewModel.tapCount) / Double(viewModel.tapTarget)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            progressBar

            HStack {
                Button("I'm good") { dismiss() }
                    .buttonStyle(.quiet)
                    .accessibilityHint("Closes. Stays locked.")
                Spacer()
            }
            .padding(.horizontal, Theme.margin)
            .padding(.top, 8)

            if viewModel.isTapWindowOpen {
                unlockedContent
            } else {
                tappingContent
            }
        }
        .background(Theme.bg.ignoresSafeArea())
        .onReceive(ticker) { _ in viewModel.tick() }
    }

    // MARK: Progress

    private var progressBar: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Rectangle().fill(Theme.hairline)
                Rectangle()
                    .fill(Theme.accent)
                    .frame(width: geo.size.width * progress)
                    .animation(Theme.spring, value: progress)
            }
        }
        .frame(height: 4)
        .accessibilityHidden(true)
    }

    // MARK: Tapping

    @ViewBuilder
    private var tappingContent: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(verbatim: "\(viewModel.tapCount)")
                    .textRole(.counter)
                    .foregroundStyle(Theme.ink)
                    .contentTransition(.numericText())
                    .animation(Theme.hop, value: viewModel.tapCount)
                Text(verbatim: "/ \(viewModel.tapTarget)")
                    .textRole(.title, weight: .regular)
                    .foregroundStyle(Theme.muted)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(viewModel.tapCount) of \(viewModel.tapTarget) taps")

            Text("The urge passes. Keep going or leave.")
                .textRole(.body)
                .foregroundStyle(Theme.ink)
                .wraps()
            Text("Stop for 10 seconds and it resets.")
                .textRole(.label)
                .foregroundStyle(Theme.muted)
                .wraps()
        }
        .padding(.horizontal, Theme.margin)
        .padding(.top, 24)

        GeometryReader { geo in
            Button {
                viewModel.tapDisable()
                let next = viewModel.nextDisableButtonCenter(in: geo.size, buttonSize: buttonSize)
                if reduceMotion {
                    buttonCenter = next
                } else {
                    withAnimation(Theme.hop) { buttonCenter = next }
                }
            } label: {
                Text("Tap")
                    .textRole(.title)
                    .foregroundStyle(Theme.ink)
                    .frame(width: buttonSize.width, height: buttonSize.height)
                    .background(Theme.surface, in: Capsule())
                    .overlay(Capsule().strokeBorder(Theme.hairline, lineWidth: 1))
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            // Same view identity on every jump, so VoiceOver focus stays on the button.
            .position(buttonCenter ?? CGPoint(x: geo.size.width / 2, y: geo.size.height / 2))
            .accessibilityLabel("Tap")
            .accessibilityValue("\(viewModel.tapCount) of \(viewModel.tapTarget)")
            .accessibilityHint("Tap \(viewModel.tapTarget) times to unlock.")
        }
        .padding(.horizontal, 8)
        .padding(.bottom, 8)
    }

    // MARK: Unlocked

    @ViewBuilder
    private var unlockedContent: some View {
        Spacer()
        VStack(alignment: .leading, spacing: 16) {
            LockGlyph(height: 96, isOpen: true)
                .padding(.bottom, 8)
            Text("Unlocked")
                .textRole(.hero)
                .foregroundStyle(Theme.ink)
                .accessibilityAddTraits(.isHeader)
            Text("\(DurationText.short(viewModel.unlockRemaining)) left. One change.")
                .textRole(.body)
                .foregroundStyle(Theme.muted)
                .wraps()
        }
        .padding(.horizontal, Theme.margin)
        .riseIn()
        Spacer()
        Button("Go") { dismiss() }
            .buttonStyle(.primary)
            .padding(.horizontal, Theme.margin)
            .padding(.bottom, 8)
    }
}
#endif

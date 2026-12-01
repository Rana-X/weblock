import FamilyControls
import SwiftUI

/// 2 short steps + 1 "make it stick" tip. Big text, few words, one thing per screen.
struct OnboardingView: View {
    @ObservedObject var viewModel: BlockerViewModel

    enum Step: Int, CaseIterable {
        case screenTime, pickApps, strongest
    }

    @State private var step: Step = .screenTime
    @State private var isPickerPresented = false
    @State private var draftSelection = FamilyActivitySelection()
    @State private var isWorking = false

    var body: some View {
        VStack(spacing: 0) {
            topBar
                .padding(.horizontal, Theme.margin)
                .padding(.top, 12)

            ScrollView {
                VStack(alignment: .leading, spacing: Theme.blockGap) {
                    content
                }
                .padding(.horizontal, Theme.margin)
                .padding(.top, 32)
                .padding(.bottom, 24)
                .frame(maxWidth: .infinity, alignment: .leading)
                .id(step)
                .transition(.opacity.combined(with: .offset(y: 8)))
            }
            .scrollBounceBehavior(.basedOnSize)

            VStack(spacing: 8) {
                if let message = bottomMessage {
                    Text(message)
                        .textRole(.label)
                        .foregroundStyle(Theme.muted)
                        .multilineTextAlignment(.center)
                        .wraps()
                        .frame(maxWidth: .infinity)
                }
                actions
            }
            .padding(.horizontal, Theme.margin)
            .padding(.top, 12)
            .padding(.bottom, 8)
            .background(Theme.bg)
        }
        .background(Theme.bg.ignoresSafeArea())
        .animation(Theme.spring, value: step)
        .familyActivityPicker(
            headerText: "Pick YouTube and any other app.",
            isPresented: $isPickerPresented,
            selection: $draftSelection
        )
        .onChange(of: isPickerPresented) { _, presented in
            if !presented { viewModel.updateAppSelection(draftSelection) }
        }
        .onAppear { draftSelection = viewModel.appSelection }
    }

    private var bottomMessage: String? {
        step == .screenTime ? (viewModel.screenTimeError ?? viewModel.message) : viewModel.message
    }

    // MARK: Top bar

    @ViewBuilder
    private var topBar: some View {
        HStack(spacing: 8) {
            if step == .strongest {
                Chip(text: "Blocking is on", systemImage: "checkmark", tint: Theme.accent)
            } else {
                ForEach(0..<2) { index in
                    Capsule()
                        .fill(index <= step.rawValue ? Theme.accent : Theme.hairline)
                        .frame(width: index == step.rawValue ? 28 : 8, height: 8)
                }
                Text("Step \(step.rawValue + 1) of 2")
                    .textRole(.label)
                    .foregroundStyle(Theme.muted)
                    .padding(.leading, 4)
            }
            Spacer()
        }
        .frame(minHeight: 44)
        .accessibilityElement(children: .combine)
    }

    // MARK: Content

    @ViewBuilder
    private var content: some View {
        switch step {
        case .screenTime:
            LockGlyph(height: 112)
                .padding(.bottom, 4)
                .riseIn()
            header("Allow Screen Time", lines: [
                "It lets WebLock block every browser.",
                "Safari, Chrome, all of them.",
            ])
            .riseIn(delay: 0.05)
            stepsCard([
                "Tap **Allow** below.",
                "Then tap **Continue**.",
            ])
            .riseIn(delay: 0.1)

        case .pickApps:
            header("Pick the YouTube app", lines: [
                "Its app gets a calm lock screen.",
            ])
            .riseIn()
            stepsCard([
                "Tap **Pick apps**.",
                "Find **YouTube**. Tick it.",
                "Tap **Done**.",
            ])
            .riseIn(delay: 0.05)
            if viewModel.blockedAppCount > 0 {
                Chip(
                    text: viewModel.blockedAppCount == 1 ? "1 app picked" : "\(viewModel.blockedAppCount) apps picked",
                    systemImage: "checkmark",
                    tint: Theme.accent
                )
            }
            if !viewModel.isScreenTimeAuthorized {
                note("Needs Screen Time first. You can do this later.")
            }

        case .strongest:
            header("You're protected. Make it stick.", lines: [
                "One step makes it much stronger.",
            ])
            .riseIn()

            VStack(alignment: .leading, spacing: 12) {
                Text("Ask a friend")
                    .textRole(.body, weight: .semibold)
                    .foregroundStyle(Theme.ink)
                Text("They set a Screen Time passcode.")
                    .textRole(.body)
                    .foregroundStyle(Theme.ink)
                    .wraps()
                Text("Settings → Screen Time → Lock Screen Time Settings")
                    .textRole(.label)
                    .foregroundStyle(Theme.muted)
                    .wraps()
                Text("They type the code. Not you.")
                    .textRole(.body)
                    .foregroundStyle(Theme.ink)
                    .wraps()
            }
            .card()
            .riseIn(delay: 0.05)

            VStack(alignment: .leading, spacing: 16) {
                fact("hand.tap", "To unlock: tap 1000 times.")
                fact("hourglass", "Or wait 24 hours.")
                fact("trash.slash", "While on, apps can't be deleted.")
                fact("arrow.uturn.backward", "To delete one: unlock, turn off.")
            }
            .riseIn(delay: 0.1)
        }
    }

    // MARK: Actions

    @ViewBuilder
    private var actions: some View {
        switch step {
        case .screenTime:
            Button {
                Task {
                    isWorking = true
                    let ok = await viewModel.requestScreenTimeAccess()
                    isWorking = false
                    if ok { step = .pickApps }
                }
            } label: {
                Text("Allow")
            }
            .buttonStyle(.primary)
            .disabled(isWorking)
            .accessibilityHint("Asks iOS for Screen Time access.")

            if !viewModel.isScreenTimeAuthorized {
                Button("Skip for now") { step = .pickApps }
                    .buttonStyle(.quiet)
            }

        case .pickApps:
            Button("Pick apps") {
                draftSelection = viewModel.appSelection
                isPickerPresented = true
            }
            .buttonStyle(.secondary)
            .disabled(!viewModel.isScreenTimeAuthorized)

            Button("Block now") {
                Task {
                    isWorking = true
                    await viewModel.completeOnboarding()
                    isWorking = false
                    step = .strongest
                }
            }
            .buttonStyle(.primary)
            .disabled(isWorking)
            .accessibilityHint("Turns blocking on right away.")

        case .strongest:
            Button("Done") {
                viewModel.isShowingSetupTip = false
            }
            .buttonStyle(.primary)
        }
    }

    // MARK: Pieces

    private func header(_ title: String, lines: [LocalizedStringKey]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .textRole(.hero)
                .foregroundStyle(Theme.ink)
                .wraps()
                .accessibilityAddTraits(.isHeader)
            ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                Text(line)
                    .textRole(.body)
                    .foregroundStyle(Theme.muted)
                    .wraps()
            }
        }
    }

    /// Numbered steps on a surface card, hairline between rows.
    private func stepsCard(_ steps: [LocalizedStringKey]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(steps.enumerated()), id: \.offset) { index, text in
                if index > 0 { Hairline() }
                HStack(alignment: .firstTextBaseline, spacing: 16) {
                    Text("\(index + 1)")
                        .textRole(.body, weight: .semibold)
                        .foregroundStyle(Theme.accent)
                        .frame(minWidth: 20, alignment: .leading)
                        .accessibilityHidden(true)
                    Text(text)
                        .textRole(.body)
                        .foregroundStyle(Theme.ink)
                        .wraps()
                }
                .padding(.vertical, 16)
                .accessibilityElement(children: .combine)
            }
        }
        .padding(.horizontal, Theme.cardPadding)
        .padding(.vertical, 4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
    }

    private func fact(_ icon: String, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 14) {
            Image(systemName: icon)
                .foregroundStyle(Theme.muted)
                .frame(width: 24)
                .accessibilityHidden(true)
            Text(text)
                .foregroundStyle(Theme.ink)
                .wraps()
        }
        .textRole(.body)
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .textRole(.label)
            .foregroundStyle(Theme.muted)
            .wraps()
    }
}

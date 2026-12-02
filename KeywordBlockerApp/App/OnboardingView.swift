#if SCREEN_TIME
import FamilyControls
#endif
import SwiftUI

/// Screen Time build: 2 short steps + 1 "make it stick" tip.
/// Safari-only build: 1 step (turn on the Safari switch) + Content Blockers check + 1 tip.
/// Big text, few words, one thing per screen.
struct OnboardingView: View {
    @ObservedObject var viewModel: BlockerViewModel

    #if SCREEN_TIME
    enum Step: Int, CaseIterable {
        case screenTime, pickApps, strongest
    }

    @State private var step: Step = .screenTime
    @State private var isPickerPresented = false
    @State private var draftSelection = FamilyActivitySelection()
    #else
    enum Step: Int, CaseIterable {
        case safari, contentBlockers, strongest
    }

    #if DEBUG
    @State private var step: Step = DemoMode.has("-demoTip")
        ? .strongest
        : (DemoMode.has("-demoContentBlockers") ? .contentBlockers : .safari)
    #else
    @State private var step: Step = .safari
    #endif
    #endif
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
        #if SCREEN_TIME
        .familyActivityPicker(
            headerText: "Pick YouTube and any other app.",
            isPresented: $isPickerPresented,
            selection: $draftSelection
        )
        .onChange(of: isPickerPresented) { _, presented in
            if !presented { viewModel.updateAppSelection(draftSelection) }
        }
        .onAppear { draftSelection = viewModel.appSelection }
        #endif
    }

    private var bottomMessage: String? {
        #if SCREEN_TIME
        step == .screenTime ? (viewModel.screenTimeError ?? viewModel.message) : viewModel.message
        #else
        viewModel.message
        #endif
    }

    // MARK: Top bar

    @ViewBuilder
    private var topBar: some View {
        HStack(spacing: 8) {
            if isBlockingOnStep {
                Chip(text: "Blocking is on", systemImage: "checkmark", tint: Theme.accent)
            } else {
                #if SCREEN_TIME
                ForEach(0..<2) { index in
                    Capsule()
                        .fill(index <= step.rawValue ? Theme.accent : Theme.hairline)
                        .frame(width: index == step.rawValue ? 28 : 8, height: 8)
                }
                Text("Step \(step.rawValue + 1) of 2")
                    .textRole(.label)
                    .foregroundStyle(Theme.muted)
                    .padding(.leading, 4)
                #else
                safariStateChip
                #endif
            }
            Spacer()
        }
        .frame(minHeight: 44)
        .accessibilityElement(children: .combine)
    }

    /// Steps shown after "Block now" (blocking is already on).
    private var isBlockingOnStep: Bool {
        #if SCREEN_TIME
        step == .strongest
        #else
        step == .strongest || step == .contentBlockers
        #endif
    }

    // MARK: Content

    #if SCREEN_TIME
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
                // No skip: blocking needs Screen Time. After a denial, just try again.
                Text(viewModel.screenTimeError == nil ? "Allow" : "Try again")
            }
            .buttonStyle(.primary)
            .disabled(isWorking)
            .accessibilityHint("Asks iOS for Screen Time access.")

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
    #else
    // MARK: Safari-only content

    private var safariOn: Bool { viewModel.safariStatus.isOn }

    /// Steps for this iPhone's iOS (iOS 18+ moved Safari under Settings → Apps).
    private var safariSteps: [LocalizedStringKey] {
        if ProcessInfo.processInfo.operatingSystemVersion.majorVersion >= 18 {
            return [
                "Open **Settings**.",
                "Tap **Apps**, then **Safari**.",
                "Tap **Extensions**, then **WebLock**.",
                "Turn on **Allow Extension**.",
            ]
        }
        return [
            "Open **Settings**.",
            "Tap **Safari**.",
            "Tap **Extensions**, then **WebLock**.",
            "Turn on **Allow Extension**.",
        ]
    }

    /// Safari's own Content Blockers setting (under "Settings for Websites").
    /// Off = Safari ignores WebLock even with Allow Extension on.
    private var contentBlockerSteps: [LocalizedStringKey] {
        if ProcessInfo.processInfo.operatingSystemVersion.majorVersion >= 18 {
            return [
                "Open **Settings**.",
                "Tap **Apps**, then **Safari**.",
                "Tap **Content Blockers**.",
                "Turn on **All Websites** (or **Other Websites**).",
            ]
        }
        return [
            "Open **Settings**.",
            "Tap **Safari**.",
            "Tap **Content Blockers**.",
            "Turn on **All Websites** (or **Other Websites**).",
        ]
    }

    @ViewBuilder
    private var content: some View {
        switch step {
        case .safari:
            LockGlyph(height: 88, bodyColor: safariOn ? Theme.accent : Theme.muted)
                .padding(.bottom, 4)
                .riseIn()
            header("Turn on WebLock in Safari", lines: [
                "It blocks YouTube in Safari.",
                "One switch. Takes a minute.",
            ])
            .riseIn(delay: 0.05)
            stepsCard(safariSteps)
                .riseIn(delay: 0.1)
            note("Then come back. WebLock checks by itself.")
                .riseIn(delay: 0.15)

        case .contentBlockers:
            header("Check Safari's Content Blockers", lines: [
                "Safari has its own switch.",
                "If it's off, nothing is blocked.",
            ])
            .riseIn()
            stepsCard(contentBlockerSteps)
                .riseIn(delay: 0.05)
            note(SafariBlockerStatus.perSiteGuidance)
                .riseIn(delay: 0.1)

        case .strongest:
            header(safariOn ? "You're set in Safari." : "Saved. One switch left.", lines: [
                "Chrome and app blocking come soon.",
            ])
            .riseIn()

            if !safariOn {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Turn on WebLock in Safari")
                        .textRole(.body, weight: .semibold)
                        .foregroundStyle(Theme.ink)
                        .wraps()
                    Text(AppVariant.safariSettingsPath)
                        .textRole(.label)
                        .foregroundStyle(Theme.muted)
                        .wraps()
                }
                .card()
                .riseIn(delay: 0.05)
            }

            VStack(alignment: .leading, spacing: 16) {
                fact("hand.tap", "To unlock: tap 1000 times.")
                fact("safari", "Keep WebLock on in Safari.")
                fact("person.2", SafariBlockerStatus.profilesGuidance)
                fact("trash", SafariBlockerStatus.youTubeAppGuidance)
            }
            .riseIn(delay: 0.1)
        }
    }

    /// Live Safari switch state (top bar). Re-checked every time the app comes back.
    private var safariStateChip: some View {
        Group {
            if safariOn {
                Chip(text: "Safari: On", systemImage: "checkmark", tint: Theme.accent)
            } else {
                Chip(text: "Safari: \(viewModel.safariStatusText)")
            }
        }
        .accessibilityLabel("WebLock in Safari: \(viewModel.safariStatusText)")
    }

    // MARK: Safari-only actions

    @ViewBuilder
    private var actions: some View {
        switch step {
        case .safari:
            if safariOn {
                Button("Block now") { finishSetup() }
                    .buttonStyle(.primary)
                    .disabled(isWorking)
                    .accessibilityHint("Turns blocking on right away.")
            } else {
                Button("Check again") {
                    Task {
                        isWorking = true
                        await viewModel.refreshExtensionState()
                        isWorking = false
                    }
                }
                .buttonStyle(.primary)
                .disabled(isWorking)
                .accessibilityHint("Checks if WebLock is on in Safari.")
                Button("Do it later") { finishSetup() }
                    .buttonStyle(.quiet)
                    .frame(maxWidth: .infinity)
                    .disabled(isWorking)
            }

        case .contentBlockers:
            Button("It's on") { step = .strongest }
                .buttonStyle(.primary)
                .accessibilityHint("Goes to the last setup screen.")

        case .strongest:
            Button("Done") {
                viewModel.isShowingSetupTip = false
            }
            .buttonStyle(.primary)
        }
    }

    /// Blocking goes on right away; then the Content Blockers check, then the tip.
    private func finishSetup() {
        Task {
            isWorking = true
            await viewModel.completeOnboarding()
            isWorking = false
            step = .contentBlockers
        }
    }
    #endif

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

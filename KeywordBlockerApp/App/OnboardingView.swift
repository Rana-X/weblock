#if SCREEN_TIME
import FamilyControls
#endif
import SwiftUI

/// Screen Time build: Screen Time → pick YouTube → pair vault code (locks right away)
/// → Screen Time passcode tip. No skip.
/// Safari-only build: 1 step (turn on the Safari switch) + Content Blockers check + 1 tip.
/// Big text, few words, one thing per screen.
struct OnboardingView: View {
    @ObservedObject var viewModel: BlockerViewModel

    #if SCREEN_TIME
    enum Step: Int, CaseIterable {
        case screenTime, pickApps, pairCode, passcode
    }

    #if DEBUG
    @State private var step: Step = DemoMode.has("-demoTip")
        ? .passcode
        : (DemoMode.has("-demoPair") ? .pairCode : .screenTime)
    #else
    @State private var step: Step = .screenTime
    #endif
    @State private var isPickerPresented = false
    @State private var draftSelection = FamilyActivitySelection()
    /// Pairing: digits typed so far, and the first entry while confirming.
    @State private var pairDigits = ""
    @State private var firstCode: String?
    @State private var pairNote: String?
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
        switch step {
        case .screenTime: viewModel.screenTimeError ?? viewModel.message
        case .pairCode: pairNote ?? viewModel.message
        default: viewModel.message
        }
        #else
        viewModel.message
        #endif
    }

    // MARK: Top bar

    @ViewBuilder
    private var topBar: some View {
        HStack(spacing: 8) {
            if isBlockingOnStep {
                #if SCREEN_TIME
                Chip(text: "Locked", systemImage: "lock.fill", tint: Theme.accent)
                #else
                Chip(text: "Blocking is on", systemImage: "checkmark", tint: Theme.accent)
                #endif
            } else {
                #if SCREEN_TIME
                ForEach(0..<3) { index in
                    Capsule()
                        .fill(index <= step.rawValue ? Theme.accent : Theme.hairline)
                        .frame(width: index == step.rawValue ? 28 : 8, height: 8)
                }
                Text("Step \(step.rawValue + 1) of 3")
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
        step == .passcode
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

        case .pairCode:
            header(firstCode == nil ? "Pair your vault code" : "Type it again", lines: firstCode == nil ? [
                "On your Mac, open **Focus Locker**.",
                "Time Vault → **iPhone Screen Time code**.",
                "Type its 4 digits here.",
            ] : [
                "Same 4 digits. Just to be sure.",
            ])
            .id(firstCode == nil)
            .riseIn()
            CodeEntry(code: $pairDigits, isDisabled: isWorking) { pairEntered($0) }
                .padding(.top, 8)
            note("WebLock keeps only a scrambled copy.")

        case .passcode:
            header("Lock Screen Time too", lines: [
                "Use the same 4 digits.",
                "Then Settings can't switch WebLock off.",
            ])
            .riseIn()
            stepsCard([
                "Open **Settings** → **Screen Time**.",
                "Tap **Lock Screen Time Settings**.",
                "Type the **same 4 digits**.",
            ])
            .riseIn(delay: 0.05)
            VStack(alignment: .leading, spacing: 16) {
                fact("lock.fill", "WebLock is locked now.")
                fact("arrow.down.app", "While locked, no app installs.")
                fact("trash.slash", "While on, no app deletes.")
                fact("key", "Any change needs the vault code.")
                fact("bell", "Next: allow alerts. We say when it re-locks.")
            }
            .riseIn(delay: 0.1)
        }
    }

    /// First entry → ask again. Match → save the hash and lock right away.
    private func pairEntered(_ entered: String) {
        pairDigits = ""
        guard let first = firstCode else {
            firstCode = entered
            pairNote = nil
            return
        }
        firstCode = nil
        guard entered == first else {
            pairNote = "Didn't match. Start again."
            return
        }
        guard viewModel.pairVaultCode(entered) else { return }
        pairNote = nil
        Task {
            isWorking = true
            await viewModel.completeOnboarding()
            isWorking = false
            step = .passcode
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

            Button("Next") { step = .pairCode }
                .buttonStyle(.primary)
                .accessibilityHint("Next: pair your vault code.")

        case .pairCode:
            if firstCode != nil {
                Button("Start again") {
                    firstCode = nil
                    pairDigits = ""
                }
                .buttonStyle(.quiet)
                .frame(maxWidth: .infinity)
            }

        case .passcode:
            Button("Done") {
                Task {
                    // Lets the "WebLock re-locked. Open to confirm." alert show later.
                    await viewModel.requestRelockAlerts()
                    viewModel.isShowingSetupTip = false
                }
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

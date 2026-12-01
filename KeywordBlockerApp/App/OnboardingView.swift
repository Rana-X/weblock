import FamilyControls
import SwiftUI

/// 2 short steps + 1 "strongest lock" tip. Big text, few words.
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
            if step != .strongest {
                Text("Step \(step.rawValue + 1) of 2")
                    .font(.headline)
                    .foregroundStyle(.secondary)
                    .padding(.top, 24)
            }

            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    content
                }
                .padding(24)
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            if let message = bottomMessage {
                Text(message)
                    .font(.body.weight(.semibold))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 24)
                    .padding(.bottom, 8)
            }
        }
        .familyActivityPicker(
            headerText: "Pick YouTube (and any other app).",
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

    @ViewBuilder
    private var content: some View {
        switch step {
        case .screenTime:
            header("Allow Screen Time", icon: "hourglass")
            bullet("This lets the app block YouTube in **every browser**.")
            bullet("Safari, Chrome, all of them.")
            bullet("Tap **Allow**, then **Continue** on the next screen.")
            if viewModel.isSimulator {
                bullet("Simulator: Screen Time may not work here. Tap **Skip** if stuck.")
            }
            BigButton("Allow", systemImage: "checkmark.shield") {
                Task {
                    isWorking = true
                    let ok = await viewModel.requestScreenTimeAccess()
                    isWorking = false
                    if ok { step = .pickApps }
                }
            }
            .disabled(isWorking)
            if !viewModel.isScreenTimeAuthorized {
                Button { step = .pickApps } label: {
                    Text("Skip for now").font(.title3).frame(maxWidth: .infinity, minHeight: 44)
                }
            }

        case .pickApps:
            header("Pick the YouTube app", icon: "play.slash")
            bullet("Tap **Pick apps**.")
            bullet("Find **YouTube**. Tick it.")
            bullet("Tap **Done**.")
            if viewModel.blockedAppCount > 0 {
                Label("\(viewModel.blockedAppCount) picked", systemImage: "checkmark.circle.fill")
                    .font(.title3.bold())
                    .foregroundStyle(.green)
            }
            BigButton("Pick apps", systemImage: "square.grid.2x2") {
                draftSelection = viewModel.appSelection
                isPickerPresented = true
            }
            .disabled(!viewModel.isScreenTimeAuthorized)
            if !viewModel.isScreenTimeAuthorized {
                bullet("Needs Screen Time first. You can do this later.")
            }
            BigButton("Block now", systemImage: "lock.shield.fill") {
                Task {
                    isWorking = true
                    await viewModel.completeOnboarding()
                    isWorking = false
                    step = .strongest
                }
            }
            .disabled(isWorking)

        case .strongest:
            header("Blocking is ON. Make it stick.", icon: "lock.fill")
            bullet("**Strongest step:** ask a friend to set Settings → Screen Time → Lock Screen Time Settings passcode. Then you can't remove WebLock's access.")
            bullet("Right now **you** can still turn off Screen Time access in Settings.")
            bullet("**Your friend** types a new 4-digit code. Not you.")
            Divider()
            bullet("To unlock in this app: tap **Disable 1000 times**. Or wait **24 hours**.")
            bullet("While blocking is on, **no app can be deleted**. That keeps this app safe.")
            bullet("To delete apps: unlock, turn off, then delete.")
            BigButton("Done", systemImage: "checkmark") {
                viewModel.isShowingSetupTip = false
            }
        }
    }

    private func header(_ title: String, icon: String) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 48, weight: .bold))
                .foregroundStyle(.tint)
            Text(title)
                .font(.largeTitle.bold())
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func bullet(_ text: LocalizedStringKey) -> some View {
        Text(text)
            .font(.title3)
            .fixedSize(horizontal: false, vertical: true)
    }
}

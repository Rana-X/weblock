import SwiftUI

/// Status, the "make it stick" tip, and about. Opened from the gear on home.
struct SettingsView: View {
    @ObservedObject var viewModel: BlockerViewModel
    @Environment(\.dismiss) private var dismiss

    private var version: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.blockGap) {
                HStack {
                    Text("Settings")
                        .textRole(.hero)
                        .foregroundStyle(Theme.ink)
                        .accessibilityAddTraits(.isHeader)
                    Spacer()
                    Button("Done") { dismiss() }
                        .buttonStyle(QuietButtonStyle(color: Theme.accent))
                        .fontWeight(.semibold)
                }

                VStack(alignment: .leading, spacing: 12) {
                    SectionHeader(title: "Status")
                    VStack(spacing: 0) {
                        row("Screen Time", viewModel.screenTimeStatusText)
                        Hairline()
                        row("Safari layer", viewModel.safariStatusText)
                    }
                    .padding(.horizontal, Theme.cardPadding)
                    .background(Theme.surface, in: RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))

                    if viewModel.extensionIsEnabled != true {
                        Text("To turn on the Safari layer:")
                            .textRole(.body)
                            .foregroundStyle(Theme.ink)
                            .wraps()
                        Text("Settings → Apps → Safari → Extensions → WebLock")
                            .textRole(.label)
                            .foregroundStyle(Theme.muted)
                            .wraps()
                    }
                }

                VStack(alignment: .leading, spacing: 12) {
                    SectionHeader(title: "Make it stick")
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Ask a friend to set a Screen Time passcode.")
                            .textRole(.body)
                            .foregroundStyle(Theme.ink)
                            .wraps()
                        Text("Settings → Screen Time → Lock Screen Time Settings")
                            .textRole(.label)
                            .foregroundStyle(Theme.muted)
                            .wraps()
                        Text("Then WebLock can't be switched off.")
                            .textRole(.body)
                            .foregroundStyle(Theme.ink)
                            .wraps()
                    }
                    .card()
                    Text("While blocking is on, apps can't be deleted.")
                        .textRole(.label)
                        .foregroundStyle(Theme.muted)
                        .wraps()
                }

                VStack(alignment: .leading, spacing: 8) {
                    SectionHeader(title: "About")
                    Text("WebLock \(version)")
                        .textRole(.body)
                        .foregroundStyle(Theme.ink)
                    Text("Calm blocking for YouTube.")
                        .textRole(.body)
                        .foregroundStyle(Theme.muted)
                        .wraps()
                }
            }
            .padding(.horizontal, Theme.margin)
            .padding(.top, 24)
            .padding(.bottom, 40)
        }
        .background(Theme.bg.ignoresSafeArea())
        .presentationDragIndicator(.visible)
    }

    private func row(_ title: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).foregroundStyle(Theme.ink)
            Spacer(minLength: 12)
            Text(value).foregroundStyle(Theme.muted).multilineTextAlignment(.trailing)
        }
        .textRole(.body)
        .padding(.vertical, 14)
        .accessibilityElement(children: .combine)
    }
}

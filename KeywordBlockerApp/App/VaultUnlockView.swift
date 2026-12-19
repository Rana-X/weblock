// Screen Time build only. The Safari-only build keeps the 1000-tap unlock (TapUnlockView).
#if SCREEN_TIME
import Combine
import SwiftUI
import UIKit

/// Full-screen "type the vault code" unlock, with a calm lockout timer.
struct VaultUnlockView: View {
    @ObservedObject var viewModel: BlockerViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var code = ""
    @State private var feedback: String?

    private let ticker = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Button("I'm good") { dismiss() }
                    .buttonStyle(.quiet)
                    .accessibilityHint("Closes. Stays locked.")
                Spacer()
            }
            .padding(.horizontal, Theme.margin)
            .padding(.top, 8)

            if viewModel.isUnlocked || viewModel.areAppChangesAllowed {
                unlockedContent
            } else if viewModel.isLockedOut {
                lockedOutContent
            } else {
                entryContent
            }
        }
        .background(Theme.bg.ignoresSafeArea())
        .animation(Theme.spring, value: viewModel.isLockedOut)
        .animation(Theme.spring, value: viewModel.isUnlocked)
        .onAppear { viewModel.tick() }
        .onReceive(ticker) { _ in viewModel.tick() }
    }

    // MARK: Entry

    @ViewBuilder
    private var entryContent: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Vault code")
                .textRole(.hero)
                .foregroundStyle(Theme.ink)
                .accessibilityAddTraits(.isHeader)
            Text("Type the 4 digits from your Mac.")
                .textRole(.body)
                .foregroundStyle(Theme.muted)
                .wraps()
            Text(feedback ?? "The urge passes. You can leave.")
                .textRole(.label)
                .foregroundStyle(feedback == nil ? Theme.muted : Theme.ink)
                .wraps()
                .accessibilityAddTraits(.updatesFrequently)
        }
        .padding(.horizontal, Theme.margin)
        .padding(.top, 24)
        .riseIn()

        Spacer(minLength: 24)

        CodeEntry(code: $code) { submit($0) }
            .padding(.horizontal, Theme.margin)
            .padding(.bottom, 16)
    }

    private func submit(_ entered: String) {
        let result = viewModel.enterVaultCode(entered)
        switch result {
        case .correct:
            feedback = nil
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        case .wrong(let left):
            feedback = left == 1 ? "Not that one. 1 try left." : "Not that one. \(left) tries left."
            UINotificationFeedbackGenerator().notificationOccurred(.warning)
        case .lockedOut:
            feedback = nil
            UINotificationFeedbackGenerator().notificationOccurred(.warning)
        case .notPaired:
            feedback = "No code paired yet."
        case .badFormat:
            feedback = "Use 4 digits."
        }
        code = ""
    }

    // MARK: Locked out

    @ViewBuilder
    private var lockedOutContent: some View {
        Spacer()
        VStack(alignment: .leading, spacing: 16) {
            LockGlyph(height: 96)
                .padding(.bottom, 8)
            Text("Too many tries")
                .textRole(.hero)
                .foregroundStyle(Theme.ink)
                .wraps()
                .accessibilityAddTraits(.isHeader)
            Text("Try again in \(DurationText.short(viewModel.lockoutRemaining)).")
                .textRole(.title, weight: .regular)
                .foregroundStyle(Theme.ink)
                .contentTransition(.numericText())
                .wraps()
                .accessibilityLabel("Try again in \(DurationText.spoken(viewModel.lockoutRemaining)).")
            Text("The urge passes. Go do something else.")
                .textRole(.body)
                .foregroundStyle(Theme.muted)
                .wraps()
        }
        .padding(.horizontal, Theme.margin)
        .riseIn()
        Spacer()
        Button("Close") { dismiss() }
            .buttonStyle(.primary)
            .padding(.horizontal, Theme.margin)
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

/// Four dots and a big number pad. Calls `onComplete` once 4 digits are in.
/// Used by the unlock screen and by onboarding (pairing).
struct CodeEntry: View {
    @Binding var code: String
    var isDisabled = false
    let onComplete: (String) -> Void

    @ScaledMetric(relativeTo: .title) private var keyHeight: CGFloat = 64

    private let rows: [[String]] = [
        ["1", "2", "3"],
        ["4", "5", "6"],
        ["7", "8", "9"],
        ["", "0", "delete"],
    ]

    var body: some View {
        VStack(spacing: 28) {
            dots
            VStack(spacing: 12) {
                ForEach(rows, id: \.self) { row in
                    HStack(spacing: 12) {
                        ForEach(row, id: \.self) { key in
                            keyView(key)
                        }
                    }
                }
            }
        }
        .disabled(isDisabled)
    }

    private var dots: some View {
        HStack(spacing: 20) {
            ForEach(0..<VaultCode.length, id: \.self) { index in
                let filled = index < code.count
                Circle()
                    .fill(filled ? Theme.accent : Color.clear)
                    .overlay(Circle().strokeBorder(filled ? Theme.accent : Theme.muted, lineWidth: 2))
                    .frame(width: 18, height: 18)
            }
        }
        .frame(maxWidth: .infinity)
        .animation(Theme.hop, value: code.count)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(code.count) of \(VaultCode.length) digits")
    }

    @ViewBuilder
    private func keyView(_ key: String) -> some View {
        if key.isEmpty {
            Color.clear.frame(maxWidth: .infinity).frame(height: keyHeight)
                .accessibilityHidden(true)
        } else if key == "delete" {
            Button {
                if !code.isEmpty { code.removeLast() }
            } label: {
                Image(systemName: "delete.left")
                    .font(.system(size: 24, weight: .regular))
                    .foregroundStyle(Theme.muted)
                    .frame(maxWidth: .infinity, minHeight: keyHeight)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Delete")
        } else {
            Button {
                press(key)
            } label: {
                Text(verbatim: key)
                    .textRole(.title, weight: .regular)
                    .foregroundStyle(Theme.ink)
                    .frame(maxWidth: .infinity, minHeight: keyHeight)
                    .background(Theme.surface, in: RoundedRectangle(cornerRadius: Theme.buttonRadius, style: .continuous))
                    .contentShape(RoundedRectangle(cornerRadius: Theme.buttonRadius, style: .continuous))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(key)
        }
    }

    private func press(_ digit: String) {
        guard code.count < VaultCode.length else { return }
        code.append(digit)
        if code.count == VaultCode.length {
            let entered = code
            // Let the 4th dot fill before checking.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { onComplete(entered) }
        }
    }
}
#endif

import Combine
#if SCREEN_TIME
import FamilyControls
#endif
import SwiftUI

struct HomeView: View {
    @ObservedObject var viewModel: BlockerViewModel

    #if SCREEN_TIME
    @State private var isPickerPresented = false
    @State private var draftSelection = FamilyActivitySelection()
    #endif
    @State private var isUnlockPresented = false
    @State private var isTurnOffConfirmPresented = false
    @State private var isSettingsPresented = false
    @State private var isNotBlockingPresented = false
    @State private var showAllSites = false

    private let collapsedSiteCount = 6
    private let ticker = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.blockGap + 8) {
                topBar
                statusHero.riseIn()
                lockSection.riseIn(delay: 0.04)
                sitesSection.riseIn(delay: 0.08)
                #if SCREEN_TIME
                appsSection
                #endif
                wordsSection
            }
            .padding(.horizontal, Theme.margin)
            .padding(.top, 8)
            .padding(.bottom, 40)
        }
        .scrollDismissesKeyboard(.immediately)
        #if DEBUG
        .defaultScrollAnchor(
            DemoMode.scrollY.map { UnitPoint(x: 0.5, y: $0) }
                ?? (DemoMode.has("-demoScrollBottom") ? .bottom : .top)
        )
        #endif
        .refreshable { await viewModel.refreshAll() }
        .background(Theme.bg.ignoresSafeArea())
        // Solid strip behind the status bar so rows never scroll under the clock.
        .safeAreaInset(edge: .top, spacing: 0) {
            Color.clear.frame(height: 0).background(Theme.bg)
        }
        .safeAreaInset(edge: .bottom) {
            MessageToast(message: $viewModel.message)
                .animation(Theme.spring, value: viewModel.message)
        }
        .onReceive(ticker) { _ in viewModel.tick() }
        #if SCREEN_TIME
        .familyActivityPicker(
            headerText: "Adding is free. Removing needs the vault code.",
            isPresented: $isPickerPresented,
            selection: $draftSelection
        )
        .onChange(of: isPickerPresented) { _, presented in
            if !presented {
                if !viewModel.updateAppSelection(draftSelection) {
                    draftSelection = viewModel.appSelection
                }
            }
        }
        #endif
        .fullScreenCover(isPresented: $isUnlockPresented) {
            #if SCREEN_TIME
            VaultUnlockView(viewModel: viewModel)
            #else
            TapUnlockView(viewModel: viewModel)
            #endif
        }
        .sheet(isPresented: $isSettingsPresented) {
            SettingsView(viewModel: viewModel)
        }
        #if !SCREEN_TIME
        .sheet(isPresented: $isNotBlockingPresented) {
            NotBlockingChecklistView()
        }
        #endif
        #if SCREEN_TIME
        .confirmationDialog("Turn off WebLock?", isPresented: $isTurnOffConfirmPresented, titleVisibility: .visible) {
            Button("Turn off") { Task { await viewModel.turnOffWebLock() } }
            Button("Keep it on", role: .cancel) {}
        } message: {
            Text("Clears every block and Screen Time access. Then you can delete WebLock.")
        }
        #else
        .confirmationDialog("Turn off all blocking?", isPresented: $isTurnOffConfirmPresented, titleVisibility: .visible) {
            Button("Turn off") { viewModel.setBlockingEnabled(false) }
            Button("Keep it on", role: .cancel) {}
        } message: {
            Text("YouTube opens again in Safari.")
        }
        #endif
    }

    private var isProtected: Bool { viewModel.isProtected }

    // MARK: Top bar

    private var topBar: some View {
        HStack {
            Text("WebLock")
                .textRole(.label, weight: .semibold)
                .foregroundStyle(Theme.muted)
                .accessibilityAddTraits(.isHeader)
            Spacer()
            Button {
                isSettingsPresented = true
            } label: {
                Image(systemName: "gearshape")
                    .font(.system(size: 20, weight: .regular))
                    .foregroundStyle(Theme.muted)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("Settings")
        }
    }

    // MARK: Status hero

    private var statusHero: some View {
        VStack(alignment: .leading, spacing: 20) {
            LockGlyph(
                height: 84,
                isOpen: viewModel.isUnlocked,
                bodyColor: isProtected ? Theme.accent : Theme.muted
            )

            VStack(alignment: .leading, spacing: 8) {
                Text(viewModel.statusTitle)
                    .textRole(.hero)
                    .foregroundStyle(Theme.ink)
                    .wraps()
                Text(viewModel.statusDetail)
                    .textRole(.body)
                    .foregroundStyle(Theme.muted)
                    .wraps()
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)

            chips

            #if SCREEN_TIME
            if !viewModel.isBlockingEnabled {
                // After "Turn off WebLock" Screen Time access is gone too: ask again, then lock.
                Button("Turn WebLock on") {
                    Task {
                        if !viewModel.isScreenTimeAuthorized { _ = await viewModel.requestScreenTimeAccess() }
                        viewModel.setBlockingEnabled(true)
                    }
                }
                .buttonStyle(.primary)
            } else if !viewModel.isScreenTimeAuthorized {
                Button("Turn on Screen Time") {
                    Task { _ = await viewModel.requestScreenTimeAccess() }
                }
                .buttonStyle(.primary)
            }
            if let error = viewModel.screenTimeError {
                Text(error)
                    .textRole(.label)
                    .foregroundStyle(Theme.muted)
                    .wraps()
            }
            #else
            if viewModel.isBlockingEnabled && !viewModel.safariStatus.isOn {
                Text(AppVariant.safariSettingsPath)
                    .textRole(.label)
                    .foregroundStyle(Theme.muted)
                    .wraps()
                Button("Check again") {
                    Task { await viewModel.refreshExtensionState() }
                }
                .buttonStyle(.primary)
                .accessibilityHint("Checks if WebLock is on in Safari.")
            }

            // Safari reports "on" even when it has no list loaded, so show what really happened:
            // when Safari last ran the extension, how many rules, which build, last reload result.
            if viewModel.safariStatus.isOn {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(viewModel.safariDiagnostics.lines(formatTime: Self.diagnosticTime), id: \.self) { line in
                        Text(line)
                            .textRole(.label)
                            .foregroundStyle(Theme.muted)
                            .wraps()
                    }
                }
                .accessibilityElement(children: .combine)
                if !viewModel.safariDiagnostics.looksHealthy {
                    Button("Reload in Safari") {
                        Task { await viewModel.reloadInSafari() }
                    }
                    .buttonStyle(.secondary)
                    .accessibilityHint("Asks Safari to load the block list again.")
                }
            }

            // Everything looks loaded, yet a page still opens: almost always a Safari
            // setting (Content Blockers off, globally or for one site) or a non-Safari browser.
            if isProtected && viewModel.safariDiagnostics.looksHealthy {
                Button("Not blocking?") { isNotBlockingPresented = true }
                    .buttonStyle(QuietButtonStyle(color: Theme.accent))
                    .accessibilityHint("Shows three Safari settings to check.")
            }

            if !viewModel.isBlockingEnabled {
                Button("Turn blocking on") { viewModel.setBlockingEnabled(true) }
                    .buttonStyle(.primary)
            }

            Text("Chrome and app blocking come soon.")
                .textRole(.label)
                .foregroundStyle(Theme.muted)
                .wraps()

            // Safari Profiles: the switch is per profile, and iOS reports "on" if any
            // profile has it. Universal links send YouTube taps to the YouTube app.
            VStack(alignment: .leading, spacing: 4) {
                ForEach(SafariBlockerStatus.guidanceLines, id: \.self) { line in
                    Text(line)
                        .textRole(.label)
                        .foregroundStyle(Theme.muted)
                        .wraps()
                }
            }
            #endif
        }
        .card(padding: 24, raised: true)
    }

    /// "Today 3:04 PM" style, short.
    private static func diagnosticTime(_ date: Date) -> String {
        date.formatted(date: Calendar.current.isDateInToday(date) ? .omitted : .abbreviated, time: .shortened)
    }

    private var chips: some View {
        FlowChips {
            #if SCREEN_TIME
            Chip(text: "\(viewModel.blockedDomains.count) sites · all browsers")
            if shownAppCount > 0 {
                Chip(text: shownAppCount == 1 ? "1 app" : "\(shownAppCount) apps")
            }
            #else
            Chip(text: "\(viewModel.blockedDomains.count) sites · Safari")
            #endif
            if viewModel.isUnlocked {
                Chip(
                    text: "Open · \(DurationText.short(viewModel.unlockRemaining))",
                    systemImage: "lock.open",
                    tint: Theme.accent
                )
            }
            #if SCREEN_TIME
            if viewModel.areInstallsAllowed {
                Chip(
                    text: "Installs open · \(DurationText.short(viewModel.unlockRemaining))",
                    systemImage: "arrow.down.app",
                    tint: Theme.accent
                )
            } else if viewModel.isProtected {
                Chip(text: "No installs or deletes", systemImage: "lock.fill")
            }
            #endif
        }
    }

    // MARK: Lock

    #if SCREEN_TIME
    @ViewBuilder
    private var lockSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            if viewModel.areInstallsAllowed {
                SectionHeader(title: "Installs open")
                Text(verbatim: DurationText.clock(viewModel.unlockRemaining))
                    .textRole(.counter)
                    .foregroundStyle(Theme.accent)
                    .contentTransition(.numericText())
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .accessibilityLabel("\(DurationText.spoken(viewModel.unlockRemaining)) left")
                Text("Update or install apps now.\nDeleting stays blocked.")
                    .textRole(.body)
                    .foregroundStyle(Theme.muted)
                    .wraps()
                Button("Lock now") { viewModel.lockNow() }
                    .buttonStyle(.primary)
            } else if viewModel.isUnlocked {
                SectionHeader(title: "Unlocked", detail: "\(DurationText.short(viewModel.unlockRemaining)) left")
                Text("One change, then it locks.")
                    .textRole(.body)
                    .foregroundStyle(Theme.muted)
                    .wraps()
                Button("Lock now") { viewModel.lockNow() }
                    .buttonStyle(.primary)
                Button {
                    viewModel.allowInstalls()
                } label: {
                    Label("Allow app installs · 2 min", systemImage: "arrow.down.app")
                }
                .buttonStyle(.secondary)
                .accessibilityHint("Uses your one change. For updates and new apps.")
                if viewModel.isBlockingEnabled {
                    Button("Turn off WebLock") { isTurnOffConfirmPresented = true }
                        .buttonStyle(.secondary)
                        .accessibilityHint("Clears every block. Then you can delete WebLock.")
                }
            } else {
                SectionHeader(title: "Need a change?")
                Text("Adding is free.\nRemoving needs the vault code.")
                    .textRole(.body)
                    .foregroundStyle(Theme.muted)
                    .wraps()
                Button {
                    isUnlockPresented = true
                } label: {
                    Label("Unlock with vault code", systemImage: "key")
                }
                .buttonStyle(.secondary)
                .accessibilityHint("Opens the code screen.")
                if viewModel.isLockedOut {
                    note("Too many tries. Wait \(DurationText.short(viewModel.lockoutRemaining)).")
                }
            }
        }
    }
    #else
    @ViewBuilder
    private var lockSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            if viewModel.isUnlocked {
                SectionHeader(title: "Unlocked", detail: "\(DurationText.short(viewModel.unlockRemaining)) left")
                Text("One change, then it locks.")
                    .textRole(.body)
                    .foregroundStyle(Theme.muted)
                    .wraps()
                Button("Lock now") { viewModel.lockNow() }
                    .buttonStyle(.primary)
                if viewModel.isBlockingEnabled {
                    Button("Turn off blocking") { isTurnOffConfirmPresented = true }
                        .buttonStyle(.secondary)
                }
            } else {
                SectionHeader(title: "Need a change?")
                Text("Adding is free.\nRemoving needs an unlock.")
                    .textRole(.body)
                    .foregroundStyle(Theme.muted)
                    .wraps()
                Button {
                    isUnlockPresented = true
                } label: {
                    Label("Tap 1000 times", systemImage: "hand.tap")
                }
                .buttonStyle(.secondary)
                .accessibilityHint("Opens the tap screen.")
            }
        }
    }
    #endif

    // MARK: Sites

    private var sitesSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            SectionHeader(title: "Sites", detail: viewModel.domainCountText)

            AddField(
                placeholder: "Add a site",
                text: $viewModel.newDomain,
                keyboard: .URL,
                isDisabled: viewModel.isAtDomainCap
            ) { viewModel.addDomain() }

            if viewModel.isAtDomainCap {
                note(viewModel.domainCapText)
            }

            if !viewModel.blockedDomains.isEmpty {
                let shown = showAllSites
                    ? viewModel.blockedDomains
                    : Array(viewModel.blockedDomains.prefix(collapsedSiteCount))
                listCard(shown) { domain in
                    removeTapped { viewModel.removeDomain(domain) }
                }

                if viewModel.blockedDomains.count > collapsedSiteCount {
                    Button(showAllSites ? "Show less" : "Show all \(viewModel.blockedDomains.count)") {
                        withAnimation(Theme.spring) { showAllSites.toggle() }
                    }
                    .buttonStyle(QuietButtonStyle(color: Theme.accent))
                }
            }

            note(AppVariant.hasScreenTime ? "Blocked in every browser." : "Blocked in Safari.")
        }
    }

    // MARK: Apps

    #if SCREEN_TIME
    /// DEBUG `-demoApps`: sample app names for screenshots (real tokens can't be faked).
    private var demoAppNames: [String] {
        #if DEBUG
        DemoMode.has("-demoApps") ? ["YouTube", "Crunchyroll"] : []
        #else
        []
        #endif
    }

    private var shownAppCount: Int { viewModel.blockedAppCount + demoAppNames.count }

    private var appsSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            SectionHeader(
                title: "Apps",
                detail: shownAppCount > 0 ? "\(shownAppCount) picked" : nil
            )

            if shownAppCount == 0 {
                Text("No apps yet. Pick YouTube.")
                    .textRole(.body)
                    .foregroundStyle(Theme.muted)
                    .wraps()
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    let apps = Array(viewModel.appSelection.applicationTokens)
                    let categories = Array(viewModel.appSelection.categoryTokens)
                    ForEach(Array(demoAppNames.enumerated()), id: \.element) { index, name in
                        if index > 0 { Hairline() }
                        Label(name, systemImage: "play.rectangle.fill")
                            .textRole(.body)
                            .foregroundStyle(Theme.ink)
                            .padding(.vertical, 14)
                    }
                    ForEach(Array(apps.enumerated()), id: \.element) { index, token in
                        if index > 0 || !demoAppNames.isEmpty { Hairline() }
                        Label(token)
                            .textRole(.body)
                            .foregroundStyle(Theme.ink)
                            .padding(.vertical, 14)
                    }
                    ForEach(Array(categories.enumerated()), id: \.element) { index, token in
                        if index > 0 || !apps.isEmpty { Hairline() }
                        Label(token)
                            .textRole(.body)
                            .foregroundStyle(Theme.ink)
                            .padding(.vertical, 14)
                    }
                }
                .padding(.horizontal, Theme.cardPadding)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Theme.surface, in: RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
            }

            Button {
                draftSelection = viewModel.appSelection
                isPickerPresented = true
            } label: {
                Label("Pick apps", systemImage: "square.grid.2x2")
            }
            .buttonStyle(.secondary)
            .disabled(!viewModel.isScreenTimeAuthorized)

            note("Picked apps get a lock screen.")
        }
    }
    #endif

    // MARK: Words

    private var wordsSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            SectionHeader(title: "Words", detail: "Safari only")

            AddField(placeholder: "Add a word", text: $viewModel.newKeyword) {
                viewModel.addKeyword()
            }

            if !viewModel.blockedKeywords.isEmpty {
                listCard(viewModel.blockedKeywords) { keyword in
                    removeTapped { viewModel.removeKeyword(keyword) }
                }
            }

            note("Blocks Safari links with these words.")
        }
    }

    // MARK: Pieces

    /// Remove while unlocked. While locked, "Remove" opens the unlock screen.
    private func removeTapped(_ remove: () -> Void) {
        if viewModel.isUnlocked {
            withAnimation(Theme.spring) { remove() }
        } else {
            isUnlockPresented = true
        }
    }

    private func listCard(_ items: [String], onRemove: @escaping (String) -> Void) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(items.enumerated()), id: \.element) { index, item in
                if index > 0 { Hairline() }
                HStack(spacing: 12) {
                    Text(item)
                        .textRole(.body)
                        .foregroundStyle(Theme.ink)
                        .lineLimit(2)
                        .truncationMode(.middle)
                    Spacer(minLength: 8)
                    Button("Remove") { onRemove(item) }
                        .buttonStyle(QuietButtonStyle(role: .label))
                        .accessibilityLabel("Remove \(item)")
                        .accessibilityHint(viewModel.isUnlocked ? "" : "Locked. Opens the unlock screen.")
                }
                .padding(.vertical, 6)
                .frame(minHeight: 52)
            }
        }
        .padding(.horizontal, Theme.cardPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .textRole(.label)
            .foregroundStyle(Theme.muted)
            .wraps()
    }
}

/// Lays chips in a row; wraps to a column when they don't fit (large text).
private struct FlowChips<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) { content }
            VStack(alignment: .leading, spacing: 8) { content }
        }
    }
}

/// Type-erased button style, so one button can switch styles.
struct AnyButtonStyle: ButtonStyle {
    private let make: (Configuration) -> AnyView

    init<S: ButtonStyle>(_ style: S) {
        make = { AnyView(style.makeBody(configuration: $0)) }
    }

    func makeBody(configuration: Configuration) -> some View {
        make(configuration)
    }
}

#if !SCREEN_TIME
/// "Not blocking?" sheet: three things to check when Safari has the list but a page
/// still loads. Big text, one card, one button.
struct NotBlockingChecklistView: View {
    @Environment(\.dismiss) private var dismiss

    private var items: [SafariBlockerStatus.ChecklistItem] {
        SafariBlockerStatus.notBlockingChecklist(
            iOSMajorVersion: ProcessInfo.processInfo.operatingSystemVersion.majorVersion
        )
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.blockGap) {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Not blocking?")
                            .textRole(.title)
                            .foregroundStyle(Theme.ink)
                            .wraps()
                            .accessibilityAddTraits(.isHeader)
                        Text("WebLock is loaded. Check these three.")
                            .textRole(.body)
                            .foregroundStyle(Theme.muted)
                            .wraps()
                    }

                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                            if index > 0 { Hairline() }
                            HStack(alignment: .firstTextBaseline, spacing: 16) {
                                Text("\(index + 1)")
                                    .textRole(.body, weight: .semibold)
                                    .foregroundStyle(Theme.accent)
                                    .frame(minWidth: 20, alignment: .leading)
                                    .accessibilityHidden(true)
                                VStack(alignment: .leading, spacing: 6) {
                                    Text(item.title)
                                        .textRole(.body, weight: .semibold)
                                        .foregroundStyle(Theme.ink)
                                        .wraps()
                                    Text(item.detail)
                                        .textRole(.label)
                                        .foregroundStyle(Theme.muted)
                                        .wraps()
                                }
                            }
                            .padding(.vertical, 16)
                            .accessibilityElement(children: .combine)
                        }
                    }
                    .padding(.horizontal, Theme.cardPadding)
                    .padding(.vertical, 4)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Theme.surface, in: RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))

                    Text("Then reload the page in Safari.")
                        .textRole(.label)
                        .foregroundStyle(Theme.muted)
                        .wraps()
                }
                .padding(.horizontal, Theme.margin)
                .padding(.top, 32)
                .padding(.bottom, 24)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollBounceBehavior(.basedOnSize)

            Button("Done") { dismiss() }
                .buttonStyle(.primary)
                .padding(.horizontal, Theme.margin)
                .padding(.vertical, 12)
        }
        .background(Theme.bg.ignoresSafeArea())
    }
}
#endif

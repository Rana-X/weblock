import Combine
import FamilyControls
import SwiftUI

struct HomeView: View {
    @ObservedObject var viewModel: BlockerViewModel

    @State private var isPickerPresented = false
    @State private var draftSelection = FamilyActivitySelection()
    @State private var isTapUnlockPresented = false
    @State private var isTurnOffConfirmPresented = false

    private let ticker = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        NavigationStack {
            List {
                statusSection
                lockSection
                sitesSection
                appsSection
                keywordsSection
                safariSection
                tipsSection
            }
            .navigationTitle("Blocker")
            .scrollDismissesKeyboard(.immediately)
            .refreshable { await viewModel.refreshAll() }
            .safeAreaInset(edge: .bottom) {
                if let message = viewModel.message {
                    Text(message)
                        .font(.body.weight(.semibold))
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                        .frame(maxWidth: .infinity)
                        .background(.thinMaterial)
                        .onTapGesture { viewModel.message = nil }
                }
            }
        }
        .onReceive(ticker) { _ in viewModel.tick() }
        .familyActivityPicker(
            headerText: "Adding is free. Removing needs an unlock.",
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
        .fullScreenCover(isPresented: $isTapUnlockPresented) {
            TapUnlockView(viewModel: viewModel)
        }
        .confirmationDialog("Turn off ALL blocking?", isPresented: $isTurnOffConfirmPresented, titleVisibility: .visible) {
            Button("Turn off", role: .destructive) { viewModel.setBlockingEnabled(false) }
            Button("Keep it on", role: .cancel) {}
        }
    }

    // MARK: Status

    private var statusSection: some View {
        Section {
            VStack(alignment: .leading, spacing: 8) {
                Label(viewModel.statusTitle, systemImage: viewModel.statusIcon)
                    .font(.largeTitle.bold())
                    .foregroundStyle(viewModel.isBlockingEnabled && viewModel.isScreenTimeAuthorized ? .green : .orange)
                Text(viewModel.statusDetail)
                    .font(.title3)
            }
            .padding(.vertical, 8)

            if !viewModel.isScreenTimeAuthorized {
                Button {
                    Task { _ = await viewModel.requestScreenTimeAccess() }
                } label: {
                    Label("Turn on Screen Time", systemImage: "hourglass")
                        .font(.title3.bold())
                }
                if let error = viewModel.screenTimeError {
                    Text(error).font(.body).foregroundStyle(.red)
                }
            }

            if !viewModel.isBlockingEnabled {
                Button {
                    viewModel.setBlockingEnabled(true)
                } label: {
                    Label("Turn blocking ON", systemImage: "lock.shield.fill")
                        .font(.title3.bold())
                }
            }
        }
    }

    // MARK: Lock

    private var lockSection: some View {
        Section {
            if viewModel.isUnlocked {
                Label("Unlocked: \(DurationText.short(viewModel.unlockRemaining))", systemImage: "lock.open.fill")
                    .font(.title3.bold())
                    .foregroundStyle(.orange)
                if viewModel.isTapWindowOpen {
                    Text("One change, then it locks.").font(.body)
                }
                Button {
                    viewModel.lockNow()
                } label: {
                    Label("Lock now", systemImage: "lock.fill").font(.title3)
                }
                if viewModel.isBlockingEnabled {
                    Button(role: .destructive) {
                        isTurnOffConfirmPresented = true
                    } label: {
                        Label("Turn blocking off", systemImage: "pause.circle").font(.title3)
                    }
                }
            } else {
                Label("Locked", systemImage: "lock.fill")
                    .font(.title3.bold())
                Button {
                    isTapUnlockPresented = true
                } label: {
                    Label("Disable (1000 taps)", systemImage: "hand.tap.fill").font(.title3)
                }
                cooldownRow
            }
        } header: {
            Text("Lock").font(.headline)
        } footer: {
            Text("Adding is free. Removing or turning off needs 1000 taps or a 24h wait.")
                .font(.body)
        }
    }

    @ViewBuilder
    private var cooldownRow: some View {
        switch viewModel.cooldownStatus {
        case .waiting(let remaining):
            Label("Wait: \(DurationText.short(remaining))", systemImage: "hourglass")
                .font(.title3)
            Button("Cancel request") { viewModel.cancelCooldown() }
                .font(.title3)
        case .ready(let expiresIn):
            Button {
                viewModel.claimCooldown()
            } label: {
                Label("Unlock now (\(DurationText.short(expiresIn)) left)", systemImage: "lock.open")
                    .font(.title3.bold())
            }
            Button("Cancel request") { viewModel.cancelCooldown() }
                .font(.title3)
        case .none, .expired:
            Button {
                viewModel.requestCooldown()
            } label: {
                Label("Start 24h wait", systemImage: "hourglass").font(.title3)
            }
        }
    }

    // MARK: Sites

    private var sitesSection: some View {
        Section {
            HStack {
                TextField("Add a site", text: $viewModel.newDomain)
                    .font(.title3)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.URL)
                    .submitLabel(.done)
                    .onSubmit { viewModel.addDomain() }
                Button("Add") { viewModel.addDomain() }
                    .font(.title3.bold())
                    .disabled(viewModel.isAtDomainCap)
            }
            if viewModel.isAtDomainCap {
                Text("Full. iOS allows \(AppConfiguration.maxBlockedDomains) sites max.")
                    .foregroundStyle(.orange)
            }
            ForEach(viewModel.blockedDomains, id: \.self) { domain in
                HStack {
                    Text(domain).font(.title3)
                    Spacer()
                    if viewModel.isUnlocked {
                        Button(role: .destructive) {
                            viewModel.removeDomain(domain)
                        } label: {
                            Image(systemName: "trash")
                        }
                        .buttonStyle(.borderless)
                        .accessibilityLabel("Remove \(domain)")
                    } else {
                        Image(systemName: "lock.fill")
                            .foregroundStyle(.secondary)
                            .accessibilityLabel("Locked")
                    }
                }
            }
        } header: {
            Text("Blocked sites  \(viewModel.domainCountText)").font(.headline)
        } footer: {
            Text("Blocks the site and all its sub-sites in every browser.").font(.body)
        }
    }

    // MARK: Apps

    private var appsSection: some View {
        Section {
            if viewModel.appSelection.applicationTokens.isEmpty && viewModel.appSelection.categoryTokens.isEmpty {
                Text("No apps blocked yet.").font(.title3).foregroundStyle(.secondary)
            } else {
                ForEach(Array(viewModel.appSelection.applicationTokens), id: \.self) { token in
                    Label(token).font(.title3)
                }
                ForEach(Array(viewModel.appSelection.categoryTokens), id: \.self) { token in
                    Label(token).font(.title3)
                }
            }
            Button {
                draftSelection = viewModel.appSelection
                isPickerPresented = true
            } label: {
                Label("Pick apps", systemImage: "square.grid.2x2").font(.title3.bold())
            }
            .disabled(!viewModel.isScreenTimeAuthorized)
        } header: {
            Text("Blocked apps").font(.headline)
        } footer: {
            Text("Pick YouTube here. It gets a lock screen.").font(.body)
        }
    }

    // MARK: Keywords

    private var keywordsSection: some View {
        Section {
            HStack {
                TextField("Add a word", text: $viewModel.newKeyword)
                    .font(.title3)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.done)
                    .onSubmit { viewModel.addKeyword() }
                Button("Add") { viewModel.addKeyword() }
                    .font(.title3.bold())
            }
            ForEach(viewModel.blockedKeywords, id: \.self) { keyword in
                HStack {
                    Text(keyword).font(.title3)
                    Spacer()
                    if viewModel.isUnlocked {
                        Button(role: .destructive) {
                            viewModel.removeKeyword(keyword)
                        } label: {
                            Image(systemName: "trash")
                        }
                        .buttonStyle(.borderless)
                    } else {
                        Image(systemName: "lock.fill").foregroundStyle(.secondary)
                    }
                }
            }
        } header: {
            Text("Blocked words (Safari only)").font(.headline)
        } footer: {
            Text("Blocks Safari links and searches with these words.").font(.body)
        }
    }

    // MARK: Safari

    private var safariSection: some View {
        Section {
            LabeledContent("Safari extra layer", value: viewModel.safariStatusText)
                .font(.title3)
            LabeledContent("Screen Time", value: viewModel.screenTimeStatusText)
                .font(.title3)
            if viewModel.extensionIsEnabled != true {
                Text("Turn it on: **Settings → Apps → Safari → Extensions → WebLock**.")
                    .font(.body)
            }
        } header: {
            Text("Status").font(.headline)
        }
    }

    private var tipsSection: some View {
        Section {
            Text("**Strongest step:** ask a friend to set Settings → Screen Time → Lock Screen Time Settings passcode. Then you can't remove WebLock's access.")
                .font(.body)
            Text("While blocking is on, no app can be deleted.")
                .font(.body)
        } header: {
            Text("Make it stick").font(.headline)
        }
    }
}

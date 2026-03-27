import SwiftUI

struct ContentView: View {
    @ObservedObject var viewModel: BlockerViewModel

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    VStack(alignment: .leading, spacing: 10) {
                        Label(viewModel.statusTitle, systemImage: viewModel.statusIconName)
                            .font(.headline)

                        Text(viewModel.statusDetail)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)

                        Text(viewModel.runtimeFootnote)
                            .font(.footnote)
                            .foregroundStyle(.secondary)

                        if let transientMessage = viewModel.transientMessage {
                            Text(transientMessage)
                                .font(.footnote)
                        }

                        if viewModel.showsActivityIndicator {
                            HStack {
                                ProgressView()
                                Text(viewModel.activityText)
                            }
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                        }

                        if viewModel.canRetryReload {
                            Button("Retry Safari Reload") {
                                Task {
                                    await viewModel.retryReload()
                                }
                            }
                        }

                        Button("Refresh Safari Status") {
                            Task {
                                await viewModel.refreshRuntimeState()
                            }
                        }
                        .font(.footnote)
                    }
                }

                Section("Blocking") {
                    Toggle(
                        "Enable blocking",
                        isOn: Binding(
                            get: { viewModel.isBlockingEnabled },
                            set: { viewModel.setBlockingEnabled($0) }
                        )
                    )

                    LabeledContent("Blocked websites", value: "\(viewModel.blockedDomains.count)")
                    LabeledContent("Blocked keywords", value: "\(viewModel.blockedKeywords.count)")
                }

                Section("Blocked Websites") {
                    HStack {
                        TextField("example.com", text: $viewModel.newDomain)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .submitLabel(.done)
                            .onSubmit {
                                viewModel.addDomain()
                            }

                        Button("Add") {
                            viewModel.addDomain()
                        }
                    }

                    if viewModel.blockedDomains.isEmpty {
                        Text("No blocked websites yet.")
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(viewModel.blockedDomains, id: \.self) { domain in
                            Text(domain)
                        }
                        .onDelete(perform: viewModel.deleteDomains)
                    }
                }

                Section("Blocked Keywords") {
                    Text("Keywords match the URL and search query only, not the full page text.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)

                    HStack {
                        TextField("anime", text: $viewModel.newKeyword)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .submitLabel(.done)
                            .onSubmit {
                                viewModel.addKeyword()
                            }

                        Button("Add") {
                            viewModel.addKeyword()
                        }
                    }

                    if viewModel.blockedKeywords.isEmpty {
                        Text("No blocked keywords yet.")
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(viewModel.blockedKeywords, id: \.self) { keyword in
                            Text(keyword)
                        }
                        .onDelete(perform: viewModel.deleteKeywords)
                    }
                }

                if viewModel.showsSetupInstructions {
                    Section("Enable In Safari") {
                        Text("1. Build the app to your iPhone.")
                        Text("2. Open Settings > Apps > Safari > Extensions.")
                        Text("3. Turn on Keyword Blocker.")
                        Text("4. Return here. The app will check Safari and keep your rules local to this iPhone.")
                    }
                } else {
                    Section("Privacy & Performance") {
                        Text("This app stores your blocked list only on this iPhone and does not use a VPN, background service, or cloud sync.")
                        Text("The blocker only affects Safari. Other apps and system traffic stay untouched.")
                    }
                }
            }
            .navigationTitle("Keyword Blocker")
            .task {
                await viewModel.refreshRuntimeState()
            }
            .refreshable {
                await viewModel.refreshRuntimeState()
            }
        }
    }
}

#Preview {
    ContentView(viewModel: BlockerViewModel())
}

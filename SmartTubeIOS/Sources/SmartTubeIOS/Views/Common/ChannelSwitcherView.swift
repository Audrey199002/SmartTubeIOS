import SmartTubeIOSCore
import SwiftUI

// MARK: - ChannelSwitcherView
//
// Családi változat: felül az eszközön elmentett Google-fiókok (fiókváltás, új fiók hozzáadása),
// alatta az aktív fiók csatornái (elsődleges + márkafiókok). A listák a
// `.activeChannelDidChange` értesítésre töltődnek újra.

struct ChannelSwitcherView: View {
    @Environment(AuthService.self) private var auth
    @State private var showSignIn = false
    @State private var isLoading = false
    @State private var isSwitching = false

    var body: some View {
        List {
            if !auth.savedAccounts.isEmpty {
                Section("Fiókok") {
                    ForEach(auth.savedAccounts) { account in
                        accountRow(account)
                    }
                    .onDelete { offsets in
                        for i in offsets {
                            let account = auth.savedAccounts[i]
                            if account.id != auth.activeAccountID { auth.removeSavedAccount(id: account.id) }
                        }
                    }
                }
            }
            Section {
                Button {
                    Task {
                        await auth.prepareAddAccount()
                        showSignIn = true
                    }
                } label: {
                    Label(auth.savedAccounts.isEmpty ? "Bejelentkezés" : "Másik fiók hozzáadása", systemImage: "person.badge.plus")
                }
            }
            if auth.isSignedIn {
                Section("Csatornák") {
                    if auth.channels.isEmpty {
                        if isLoading {
                            ProgressView()
                        } else {
                            Text("A fiók csatornáit nem sikerült betölteni.")
                                .foregroundStyle(.secondary)
                        }
                    } else {
                        ForEach(auth.channels.filter(\.isPrimary) + auth.channels.filter { !$0.isPrimary }) { channel in
                            channelRow(channel)
                        }
                    }
                }
            }
        }
        .overlay { if isSwitching { ProgressView() } }
        .navigationTitle("Fiókok")
        .sheet(isPresented: $showSignIn) { SignInView() }
        .task(id: auth.isSignedIn) {
            isLoading = true
            await auth.loadChannelsIfNeeded()
            isLoading = false
        }
    }

    private func accountRow(_ account: SavedAccount) -> some View {
        Button {
            guard account.id != auth.activeAccountID else { return }
            isSwitching = true
            Task {
                await auth.switchAccount(to: account.id)
                isSwitching = false
            }
        } label: {
            HStack(spacing: 12) {
                avatar(account.avatarURL)
                Text(account.name ?? "Google-fiók")
                    .foregroundStyle(.primary)
                Spacer()
                if account.id == auth.activeAccountID {
                    Image(systemName: AppSymbol.checkmark)
                        .foregroundStyle(Color.accentColor)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(isSwitching)
    }

    private func channelRow(_ channel: YouTubeChannel) -> some View {
        Button {
            auth.selectChannel(channel)
        } label: {
            HStack(spacing: 12) {
                avatar(channel.avatarURL)
                VStack(alignment: .leading, spacing: 2) {
                    Text(channel.name)
                        .foregroundStyle(.primary)
                    if channel.isPrimary {
                        Text("Elsődleges csatorna")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer()
                if channel.pageId == auth.activePageId {
                    Image(systemName: AppSymbol.checkmark)
                        .foregroundStyle(Color.accentColor)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func avatar(_ url: URL?) -> some View {
        AsyncImage(url: url) { phase in
            if case .success(let image) = phase {
                image.resizable().scaledToFill()
            } else {
                Circle().fill(Color.secondary.opacity(0.3))
                    .overlay(Image(systemName: "person.fill").foregroundStyle(.secondary))
            }
        }
        .frame(width: 40, height: 40)
        .clipShape(Circle())
    }
}

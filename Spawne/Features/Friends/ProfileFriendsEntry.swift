// F2 reusable components. Profile owner installs ProfileFriendsStats().
import SwiftUI

struct ProfileFriendsStats: View {
    @StateObject private var social = FriendsService()
    @StateObject private var follow = FollowService()

    var body: some View {
        HStack(spacing: 0) {
            cell("Friends", count: social.isReady ? social.visibleFriendCount : nil, filter: .friends)
            Rectangle().fill(PT.stroke).frame(width: 1)
            cell("Followers", count: follow.isReady ? follow.followers.count : nil, filter: .followers)
            Rectangle().fill(PT.stroke).frame(width: 1)
            cell("Following", count: follow.isReady ? follow.following.count : nil, filter: .following)
        }
        .onAppear { social.start(); follow.start() }
        .onDisappear { social.stop(); follow.stop() }
    }

    private func cell(_ name: String, count: Int?, filter: SocialListFilter) -> some View {
        NavigationLink {
            FriendsListView(showsBackButton: true, initialFilter: filter)
        } label: {
            VStack(spacing: 3) {
                Text(count.map { String($0) } ?? "—")
                    .font(.system(size: 18, weight: .bold)).foregroundStyle(PT.text)
                HStack(spacing: 3) {
                    Text(name)
                    Image(systemName: "chevron.right").font(.system(size: 8, weight: .semibold))
                }
                .font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary)
                .lineLimit(1).minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(name), \(count.map { String($0) } ?? "count unavailable")")
        .accessibilityHint("Opens your \(name.lowercased()) list")
    }
}

// Backward-compatible component for a teammate who already installed the old entry.
struct ProfileFriendsEntry: View {
    @StateObject private var social = FriendsService()
    var body: some View {
        NavigationLink {
            FriendsListView(showsBackButton: true, initialFilter: .friends)
        } label: {
            VStack(spacing: 3) {
                Text(social.isReady ? String(social.visibleFriendCount) : "—")
                    .font(.system(size: 18, weight: .bold)).foregroundStyle(PT.text)
                Text("Friends").font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary)
            }.frame(maxWidth: .infinity, minHeight: 44)
        }.buttonStyle(.plain)
        .onAppear { social.start() }.onDisappear { social.stop() }
    }
}

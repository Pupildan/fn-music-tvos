import SwiftUI

/// 根视图：复刻 tvOS 版 Apple Music 的整体框架 ——
/// 顶部一排圆角 tab（听歌 Discover / 搜索 / 资料库），下面是横向瀑布流，
/// 底部一个可唤起的「正在播放」迷你条，点开进入全屏播放页。
/// 未登录时先盖一层登录页。
struct RootView: View {
    @EnvironmentObject var session: SessionStore
    @EnvironmentObject var player: PlayerManager
    @State private var tab: Tab = .discover
    @State private var showPlayer = false
    @FocusState private var tabFocus: Tab?
    @FocusState private var playerBarFocused: Bool

    enum Tab: Hashable { case discover, search, library }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            if !session.connected {
                LoginView()
            } else if session.loadingLibrary {
                VStack(spacing: 24) {
                    ProgressView().progressViewStyle(.circular).scaleEffect(1.4)
                    Text("正在载入曲库…").font(.headline).foregroundColor(.secondary)
                }
            } else {
                VStack(spacing: 0) {
                    topBar
                    Divider().overlay(Color.white.opacity(0.08))
                    NavigationStack {
                        content
                    }
                    if player.current != nil { miniPlayerBar }
                }
                .onAppear {
                    if session.tracks.isEmpty { Task { await session.loadLibrary() } }
                }
            }
        }
        .task { await session.autoLogin() }
        .fullScreenCover(isPresented: $showPlayer) {
            NowPlayingView()
                .environmentObject(player)
                .environmentObject(session)
        }
    }

    // MARK: 顶部 tab 栏（Apple Music 的胶囊 tab）
    private var topBar: some View {
        HStack(spacing: 18) {
            tabButton(.discover, "发现")
            tabButton(.search, "搜索")
            tabButton(.library, "资料库")
            Spacer()
            Text("飞牛音乐").font(.title3).foregroundColor(.secondary)
        }
        .padding(.horizontal, 60)
        .padding(.vertical, 22)
        .background(Color.black.opacity(0.9))
    }

    private func tabButton(_ t: Tab, _ label: String) -> some View {
        Button {
            tab = t
            tabFocus = t
        } label: {
            Text(label)
                .font(.system(size: 34, weight: .semibold))
                .foregroundColor(tab == t ? .white : .gray)
                .padding(.horizontal, 22).padding(.vertical, 10)
                .background(
                    Capsule().fill(tabFocus == t ? Color.white.opacity(0.92) : Color.clear)
                )
                .scaleEffect(tabFocus == t ? 1.08 : 1)
        }
        .buttonStyle(.plain)
        .focused($tabFocus, equals: t)
        .onAppear { if tabFocus == nil && tab == t { tabFocus = t } }
    }

    @ViewBuilder
    private var content: some View {
        switch tab {
        case .discover: DiscoverView(onOpenPlayer: { showPlayer = true })
        case .search: SearchView()
        case .library: LibraryView()
        }
    }

    // MARK: 底部迷你播放条
    private var miniPlayerBar: some View {
        Button {
            showPlayer = true
        } label: {
            HStack(spacing: 16) {
                CoverImage(coverId: player.current?.coverId ?? "", cornerRadius: 6)
                    .frame(width: 46, height: 46)
                VStack(alignment: .leading, spacing: 3) {
                    Text(player.current?.title ?? "")
                        .font(.headline).lineLimit(1).foregroundColor(.white)
                    Text(player.current?.artist ?? "")
                        .font(.subheadline).lineLimit(1).foregroundColor(.secondary)
                }
                Spacer()
                Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                    .font(.title2).foregroundColor(.white)
                Image(systemName: "chevron.up").font(.title3).foregroundColor(.secondary)
            }
            .padding(.horizontal, 60).padding(.vertical, 10)
            .background(Color(white: 0.08))
            .scaleEffect(playerBarFocused ? 1.02 : 1)
        }
        .buttonStyle(.plain)
        .focused($playerBarFocused)
    }
}

import SwiftUI

/// 发现页：复刻 tvOS Apple Music 的横向瀑布流。
/// 每一排 = 一个标题 + 横向滚动的封面卡片；卡片聚焦时放大 + 亮边。
struct DiscoverView: View {
    @EnvironmentObject var session: SessionStore
    @EnvironmentObject var player: PlayerManager
    var onOpenPlayer: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 44) {
                shelf("最近添加", width: 210) {
                    ForEach(session.tracks.prefix(20)) { t in
                        TrackCard(track: t, width: 210, showTitle: true)
                    }
                }
                shelf("专辑", width: 230) {
                    ForEach(session.albums.prefix(30)) { a in
                        DetailCard(kind: "album", guid: a.guid, name: a.name,
                                   subtitle: a.artist, coverId: a.coverId, width: 230, cornerRadius: 10)
                    }
                }
                shelf("歌手", width: 230) {
                    ForEach(session.artists.prefix(30)) { a in
                        DetailCard(kind: "artist", guid: a.guid, name: a.name,
                                   subtitle: "歌手", coverId: a.coverId, width: 230, cornerRadius: 115)
                    }
                }
                shelf("歌单", width: 230) {
                    ForEach(session.playlists.prefix(30)) { p in
                        DetailCard(kind: "playlist", guid: p.guid, name: p.name,
                                   subtitle: "歌单", coverId: p.coverId, width: 230, cornerRadius: 10)
                    }
                }
                shelf("全部歌曲", width: 210) {
                    ForEach(session.tracks) { t in
                        TrackCard(track: t, width: 210, showTitle: true)
                    }
                }
            }
            .padding(.horizontal, 60).padding(.vertical, 36)
        }
    }

    private func shelf<Content: View>(_ title: String, width: CGFloat,
                                      @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(title).font(.title2).fontWeight(.bold).padding(.leading, 4)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 30) { content() }
                .padding(.vertical, 8).padding(.horizontal, 4)
            }
        }
    }
}

// MARK: - 卡片（封面 + 标题 + 副标题），聚焦时放大亮边

/// tvOS 上用原生焦点引擎：Button 自带焦点，`\.isFocused` 反映是否高亮。
/// 卡片本体不带点击，靠外层 Button/NavigationLink 驱动。
struct CardBase<Content: View>: View {
    @Environment(\.isFocused) var focused
    var width: CGFloat
    @ViewBuilder var cover: Content
    var title: String
    var subtitle: String

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            cover
                .frame(width: width, height: width)
                .overlay(
                    RoundedRectangle(cornerRadius: 10)
                        .stroke(focused ? Color.white : .clear, lineWidth: 4)
                )
                .shadow(color: .black.opacity(focused ? 0.6 : 0.3), radius: focused ? 18 : 8, y: focused ? 10 : 4)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.headline).lineLimit(1).foregroundColor(.white)
                if !subtitle.isEmpty {
                    Text(subtitle).font(.subheadline).lineLimit(1).foregroundColor(.secondary)
                }
            }
            .frame(width: width, alignment: .leading)
        }
        .scaleEffect(focused ? 1.06 : 1)
        .animation(.easeOut(duration: 0.15), value: focused)
    }
}

/// 歌曲卡片：点 OK 播放（把整张当前列表塞进队列），长按可「下一首播放」
struct TrackCard: View {
    @EnvironmentObject var player: PlayerManager
    @EnvironmentObject var session: SessionStore
    let track: Track
    var width: CGFloat
    var showTitle: Bool

    var body: some View {
        Button(action: play) {
            CardBase(width: width,
                     cover: CoverImage(coverId: track.coverId, cornerRadius: 10),
                     title: showTitle ? track.title : "",
                     subtitle: showTitle ? track.artist : "") {
            }
        }
        .buttonStyle(.card)
    }
    private func play() {
        player.play(track, in: session.tracks.isEmpty ? [track] : session.tracks)
    }
}

/// 专辑/歌手/歌单卡片：点 OK 进详情列表
struct DetailCard<Header: Hashable>: View {
    @EnvironmentObject var session: SessionStore
    let kind: String          // album / artist / playlist
    let guid: String
    let name: String
    let subtitle: String
    let coverId: String
    let width: CGFloat
    let cornerRadius: CGFloat

    @State private var detail: [Track] = []
    @State private var pushed = false

    var body: some View {
        Button {
            pushed = true
        } label: {
            CardBase(width: width,
                     cover: CoverImage(coverId: coverId, cornerRadius: cornerRadius),
                     title: name, subtitle: subtitle) {
            }
        }
        .buttonStyle(.card)
        .background(
            NavigationLink(isActive: $pushed) {
                TrackListView(title: name, subtitle: subtitle, tracks: detail, loadingKind: kind, guid: guid)
                    .environmentObject(session)
                    .environmentObject(PlayerManager.shared)
            } label: { EmptyView() }
            .opacity(0)
        )
        .task {
            if detail.isEmpty { detail = await session.detail(kind: kind, guid: guid) }
        }
    }
}

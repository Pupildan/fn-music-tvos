import SwiftUI

/// 搜索页：tvOS 上方一个可聚焦的搜索框，聚焦后唤起系统键盘；
/// 结果复用 Apple Music 的瀑布流风格。
struct SearchView: View {
    @EnvironmentObject var session: SessionStore
    @EnvironmentObject var player: PlayerManager
    @State private var keyword = ""
    @FocusState private var fieldFocused: Bool

    private var kw: String { keyword.trimmingCharacters(in: .whitespaces) }
    private var filteredTracks: [Track] {
        guard !kw.isEmpty else { return [] }
        return session.tracks.filter {
            $0.title.localizedCaseInsensitiveContains(kw) ||
            $0.artist.localizedCaseInsensitiveContains(kw) ||
            $0.album.localizedCaseInsensitiveContains(kw)
        }
    }
    private var filteredAlbums: [Album] {
        guard !kw.isEmpty else { return [] }
        return session.albums.filter { $0.name.localizedCaseInsensitiveContains(kw) || $0.artist.localizedCaseInsensitiveContains(kw) }
    }
    private var filteredArtists: [Artist] {
        guard !kw.isEmpty else { return [] }
        return session.artists.filter { $0.name.localizedCaseInsensitiveContains(kw) }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 34) {
                HStack {
                    Image(systemName: "magnifyingglass").font(.title2).foregroundColor(.secondary)
                    TextField("搜索歌曲、专辑、歌手", text: $keyword)
                        .textFieldStyle(.plain)
                        .font(.title3)
                        .focused($fieldFocused)
                        .onSubmit { fieldFocused = false }
                    if !keyword.isEmpty {
                        Button { keyword = "" } label: {
                            Image(systemName: "xmark.circle.fill").foregroundColor(.secondary)
                        }.buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 24).padding(.vertical, 16)
                .background(RoundedRectangle(cornerRadius: 12).fill(Color.white.opacity(0.08)))
                .padding(.horizontal, 60).padding(.top, 30)

                if kw.isEmpty {
                    VStack(alignment: .leading, spacing: 14) {
                        Text("热门搜索").font(.title2).fontWeight(.bold)
                        // 没有后端热搜，用前 12 首歌的歌手去重当快捷词
                        let hot = Array(Set(session.tracks.prefix(60).map(\.artist))).prefix(12)
                        WrappingHStack(items: Array(hot)) { name in
                            Button { keyword = name } label: {
                                Text(name).font(.headline)
                            }
                            .buttonStyle(.bordered)
                        }
                    }
                    .padding(.horizontal, 60)
                } else {
                    if !filteredArtists.isEmpty {
                        resultShelf("歌手") {
                            ForEach(filteredArtists) { a in
                                DetailCard(kind: "artist", guid: a.guid, name: a.name,
                                           subtitle: "歌手", coverId: a.coverId, width: 190, cornerRadius: 95)
                            }
                        }
                    }
                    if !filteredAlbums.isEmpty {
                        resultShelf("专辑") {
                            ForEach(filteredAlbums) { a in
                                DetailCard(kind: "album", guid: a.guid, name: a.name,
                                           subtitle: a.artist, coverId: a.coverId, width: 190, cornerRadius: 10)
                            }
                        }
                    }
                    VStack(alignment: .leading, spacing: 14) {
                        Text("歌曲 · \(filteredTracks.count)").font(.title2).fontWeight(.bold)
                            .padding(.horizontal, 60)
                        ForEach(Array(filteredTracks.enumerated()), id: \.element.id) { i, t in
                            TrackRow(index: i, track: t, list: filteredTracks).padding(.horizontal, 60)
                        }
                        if filteredTracks.isEmpty {
                            Text("没有匹配的歌曲").foregroundColor(.secondary).padding(.horizontal, 60)
                        }
                    }
                }
            }
            .padding(.bottom, 60)
        }
        .background(Color.black)
    }

    private func resultShelf<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(title).font(.title2).fontWeight(.bold)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 28) { content() }
            }
        }
        .padding(.horizontal, 60)
    }
}

/// 简单的换行标签流（tvOS 没有 Flow 布局，用 FlexBox 近似）
struct WrappingHStack<Item: Hashable, Content: View>: View {
    let items: [Item]
    @ViewBuilder let content: (Item) -> Content
    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 180), alignment: .leading)], alignment: .leading, spacing: 14) {
            ForEach(items, id: \.self) { content($0) }
        }
    }
}

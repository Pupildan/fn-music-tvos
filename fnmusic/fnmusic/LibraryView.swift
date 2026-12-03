import SwiftUI

/// 资料库：Apple Music tvOS 风格 —— 左侧一列分类（歌曲/专辑/歌手/歌单），右侧内容。
/// 没用 NavigationSplitView（tvOS 焦点不好控），改成一屏内的左右布局。
struct LibraryView: View {
    @EnvironmentObject var session: SessionStore
    @EnvironmentObject var player: PlayerManager
    @State private var section: Section = .songs
    @FocusState private var sectionFocus: Section?

    enum Section: String, Hashable, CaseIterable {
        case songs = "歌曲", albums = "专辑", artists = "歌手", playlists = "歌单"
    }

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            // 左侧分类
            VStack(alignment: .leading, spacing: 6) {
                ForEach(Section.allCases, id: \.self) { s in
                    Button {
                        section = s
                        sectionFocus = s
                    } label: {
                        HStack(spacing: 14) {
                            Image(systemName: icon(s))
                                .font(.title3).frame(width: 30)
                            Text(s.rawValue).font(.title3).fontWeight(.medium)
                            Spacer()
                        }
                        .padding(.horizontal, 20).padding(.vertical, 14)
                        .background(
                            RoundedRectangle(cornerRadius: 10)
                                .fill(sectionFocus == s ? Color.white.opacity(0.14) : Color.clear)
                        )
                        .foregroundColor(section == s ? .white : .secondary)
                    }
                    .buttonStyle(.plain)
                    .focused($sectionFocus, equals: s)
                    .onAppear { if sectionFocus == nil && section == s { sectionFocus = s } }
                }
                Spacer()
            }
            .frame(width: 320)
            .padding(.leading, 40).padding(.top, 30)

            Divider().overlay(Color.white.opacity(0.08)).frame(height: 900)

            // 右侧内容
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    switch section {
                    case .songs:
                        ForEach(Array(session.tracks.enumerated()), id: \.element.id) { i, t in
                            TrackRow(index: i, track: t, list: session.tracks)
                        }
                    case .albums:
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 200), spacing: 28)], spacing: 30) {
                            ForEach(session.albums) { a in
                                DetailCard(kind: "album", guid: a.guid, name: a.name,
                                           subtitle: a.artist, coverId: a.coverId, width: 200, cornerRadius: 10)
                            }
                        }
                    case .artists:
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 200), spacing: 28)], spacing: 30) {
                            ForEach(session.artists) { a in
                                DetailCard(kind: "artist", guid: a.guid, name: a.name,
                                           subtitle: "歌手", coverId: a.coverId, width: 200, cornerRadius: 100)
                            }
                        }
                    case .playlists:
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 200), spacing: 28)], spacing: 30) {
                            ForEach(session.playlists) { p in
                                DetailCard(kind: "playlist", guid: p.guid, name: p.name,
                                           subtitle: "歌单", coverId: p.coverId, width: 200, cornerRadius: 10)
                            }
                        }
                    }
                }
                .padding(.horizontal, 44).padding(.vertical, 30)
            }
        }
        .background(Color.black)
    }

    private func icon(_ s: Section) -> String {
        switch s {
        case .songs: return "music.note.list"
        case .albums: return "square.stack"
        case .artists: return "mic.fill"
        case .playlists: return "list.bullet.rectangle"
        }
    }
}

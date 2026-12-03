import SwiftUI

/// 自定义 tvOS 卡片按钮样式：聚焦时提亮（Apple Music 的手感）
struct CardButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1.0)
            .brightness(configuration.isFocused ? 0.12 : 0)
    }
}

extension ButtonStyle where Self == CardButtonStyle {
    /// `.buttonStyle(.card)` —— 封面卡片统一手感
    static var card: CardButtonStyle { CardButtonStyle() }
}

/// 专辑/歌手/歌单详情：一列歌曲，点 OK 播放整张
struct TrackListView: View {
    @EnvironmentObject var session: SessionStore
    @EnvironmentObject var player: PlayerManager
    let title: String
    let subtitle: String
    let tracks: [Track]
    var loadingKind: String? = nil
    var guid: String = ""

    @State private var loaded: [Track] = []
    private var list: [Track] { tracks.isEmpty ? loaded : tracks }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                HStack(alignment: .top, spacing: 28) {
                    // 头部大封面（取第一首的封面）
                    CoverImage(coverId: list.first?.coverId ?? "", cornerRadius: 12)
                        .frame(width: 260, height: 260)
                    VStack(alignment: .leading, spacing: 12) {
                        Text(subtitle).font(.subheadline).foregroundColor(.secondary)
                        Text(title).font(.largeTitle).fontWeight(.bold)
                        Text("\(list.count) 首").font(.subheadline).foregroundColor(.secondary)
                        if !list.isEmpty {
                            Button {
                                player.playAll(list)
                            } label: {
                                Label("播放全部", systemImage: "play.fill")
                                    .font(.headline)
                            }
                            .buttonStyle(.borderedProminent)
                        }
                    }
                    .padding(.top, 20)
                }
                .padding(.horizontal, 60).padding(.top, 40)

                if list.isEmpty {
                    HStack { Spacer(); ProgressView().progressViewStyle(.circular); Spacer() }
                        .padding(.top, 60)
                } else {
                    ForEach(Array(list.enumerated()), id: \.element.id) { i, t in
                        TrackRow(index: i, track: t, list: list)
                            .padding(.horizontal, 60)
                    }
                }
            }
            .padding(.bottom, 60)
        }
        .background(Color.black)
        .navigationTitle("")
        .task {
            if tracks.isEmpty, let kind = loadingKind, !guid.isEmpty, loaded.isEmpty {
                loaded = await session.detail(kind: kind, guid: guid)
            }
        }
    }
}

/// 单行歌曲（Apple Music 资料库列表风格）
struct TrackRow: View {
    @EnvironmentObject var player: PlayerManager
    let index: Int
    let track: Track
    let list: [Track]

    var body: some View {
        Button {
            player.play(track, in: list)
        } label: {
            HStack(spacing: 18) {
                Text("\(index + 1)")
                    .font(.headline).foregroundColor(.secondary)
                    .frame(width: 30, alignment: .trailing)
                CoverImage(coverId: track.coverId, cornerRadius: 6)
                    .frame(width: 56, height: 56)
                VStack(alignment: .leading, spacing: 4) {
                    Text(track.title).font(.headline).lineLimit(1)
                        .foregroundColor(player.current?.guid == track.guid ? Color.red : .white)
                    Text(track.artist + (track.album.isEmpty ? "" : " · \(track.album)"))
                        .font(.subheadline).lineLimit(1).foregroundColor(.secondary)
                }
                Spacer()
                if !track.techText.isEmpty {
                    Text(track.techText).font(.caption).foregroundColor(.secondary)
                }
                Text(track.timeText).font(.subheadline).foregroundColor(.secondary)
                    .frame(width: 56, alignment: .trailing)
            }
            .padding(.vertical, 8).padding(.horizontal, 12)
            .background(RoundedRectangle(cornerRadius: 8).fill(Color.white.opacity(0.04)))
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button("下一首播放") {
                var q = player.queue
                if let cur = player.current, let idx = q.firstIndex(where: { $0.guid == cur.guid }) {
                    q.insert(track, at: idx + 1)
                } else { q.append(track) }
                player.queue = q
            }
        }
    }
}

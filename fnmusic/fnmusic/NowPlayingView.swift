import SwiftUI

/// 全屏播放页：复刻 tvOS Apple Music 正在播放界面 ——
/// 背景是封面放大高斯模糊，中央大封面，底部进度条 + 传输控件，右侧滚动歌词。
struct NowPlayingView: View {
    @EnvironmentObject var player: PlayerManager
    @Environment(\.dismiss) var dismiss
    @FocusState private var transportFocus: Transport?

    enum Transport: Hashable { case prev, play, next }

    var body: some View {
        ZStack {
            backdrop
            HStack(alignment: .center, spacing: 60) {
                // 左：大封面 + 曲目信息 + 控件
                VStack(alignment: .leading, spacing: 26) {
                    CoverImage(coverId: player.current?.coverId ?? "", cornerRadius: 14)
                        .frame(width: 460, height: 460)
                        .shadow(color: .black.opacity(0.5), radius: 30, y: 16)

                    VStack(alignment: .leading, spacing: 8) {
                        Text(player.current?.title ?? "未在播放")
                            .font(.title).fontWeight(.bold).lineLimit(1)
                        Text(player.current?.artist ?? "")
                            .font(.title3).foregroundColor(.white.opacity(0.7)).lineLimit(1)
                        if let tech = player.current?.techText, !tech.isEmpty {
                            Text(tech).font(.subheadline).foregroundColor(.white.opacity(0.5))
                        }
                    }

                    progressBar

                    transport
                }
                .frame(width: 520)

                // 右：滚动歌词
                LyricsPane(lyrics: player.lyrics, currentIndex: player.currentLyricIndex)
                    .frame(maxWidth: .infinity, maxHeight: 620)
            }
            .padding(.horizontal, 90)

            // 关闭按钮
            VStack {
                HStack {
                    Spacer()
                    Button { dismiss() } label: {
                        Image(systemName: "chevron.down")
                            .font(.title2).foregroundColor(.white.opacity(0.8))
                            .padding(12)
                            .background(Circle().fill(Color.white.opacity(0.12)))
                    }
                    .buttonStyle(.plain)
                }
                .padding(40)
                Spacer()
            }
        }
        .background(Color.black)
        .onAppear { transportFocus = .play }
    }

    // 封面模糊背景
    private var backdrop: some View {
        CoverImage(coverId: player.current?.coverId ?? "", cornerRadius: 0)
            .frame(width: 900, height: 900)
            .blur(radius: 60)
            .opacity(0.35)
            .scaleEffect(1.3)
            .ignoresSafeArea()
            .background(Color.black)
    }

    // tvOS 上 Slider / DragGesture 都不可用；进度条用「可聚焦的 ±10 秒快进快退 + 只读进度条」，
    // 这也是 Apple Music TV 端的实际交互方式（遥控器左右键步进）。
    @FocusState private var progressFocus: ProgressCtl?

    enum ProgressCtl: Hashable { case back, forward }

    private var progressBar: some View {
        VStack(spacing: 8) {
            GeometryReader { geo in
                let total = player.totalTime > 0 ? player.totalTime : 1
                let frac = min(1, max(0, player.currentTime / total))
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.25)).frame(height: 6)
                    Capsule().fill(Color.white).frame(width: geo.size.width * frac, height: 6)
                }
            }
            .frame(height: 6)
            HStack(spacing: 30) {
                Text(timeText(player.currentTime))
                seekButton(.back, "gobackward.10", 10)
                seekButton(.forward, "goforward.10", 10)
                Spacer()
                Text(timeText(player.totalTime))
            }
            .font(.caption).foregroundColor(.white.opacity(0.75))
        }
    }

    private func seekButton(_ ctl: ProgressCtl, _ icon: String, _ secs: Double) -> some View {
        Button {
            player.seekBy(ctl == .back ? -secs : secs)
        } label: {
            Image(systemName: icon)
                .font(.system(size: 26))
                .foregroundColor(progressFocus == ctl ? .white : .white.opacity(0.8))
                .padding(12)
                .background(Circle().fill(progressFocus == ctl ? Color.white.opacity(0.22) : Color.white.opacity(0.08)))
                .scaleEffect(progressFocus == ctl ? 1.1 : 1)
        }
        .buttonStyle(.plain)
        .focused($progressFocus, equals: ctl)
    }

    private var transport: some View {
        HStack(spacing: 46) {
            transportButton(.prev, "backward.fill", size: 40) { player.prev() }
            transportButton(.play, player.isPlaying ? "pause.fill" : "play.fill", size: 50) {
                player.togglePlay()
            }
            transportButton(.next, "forward.fill", size: 40) { player.next() }
        }
    }

    private func transportButton(_ t: Transport, _ icon: String, size: CGFloat,
                                 action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: size))
                .foregroundColor(transportFocus == t ? .white : .white.opacity(0.85))
                .padding(t == .play ? 24 : 16)
                .background(
                    Circle().fill(transportFocus == t ? Color.white.opacity(0.22) : Color.white.opacity(0.08))
                )
                .scaleEffect(transportFocus == t ? 1.1 : 1)
        }
        .buttonStyle(.plain)
        .focused($transportFocus, equals: t)
    }

    private func timeText(_ s: Double) -> String {
        let t = Int(s.rounded())
        return String(format: "%d:%02d", t / 60, t % 60)
    }
}

/// 歌词面板：当前句高亮放大，整块按当前句居中滚动
struct LyricsPane: View {
    let lyrics: [LyricLine]
    let currentIndex: Int

    var body: some View {
        if lyrics.isEmpty {
            VStack {
                Spacer()
                Text("暂无歌词").font(.title3).foregroundColor(.white.opacity(0.4))
                Spacer()
            }
        } else {
            ScrollViewReader { proxy in
                ScrollView(showsIndicators: false) {
                    LazyVStack(spacing: 20) {
                        ForEach(Array(lyrics.enumerated()), id: \.offset) { i, line in
                            Text(line.text.isEmpty ? "♪" : line.text)
                                .font(currentIndex == i ? .title2 : .title3)
                                .fontWeight(currentIndex == i ? .bold : .regular)
                                .foregroundColor(currentIndex == i ? .white : .white.opacity(0.45))
                                .multilineTextAlignment(.center)
                                .frame(maxWidth: .infinity)
                                .id(i)
                        }
                    }
                    .padding(.vertical, 260)
                }
                .onChange(of: currentIndex) { _, idx in
                    guard idx >= 0 else { return }
                    withAnimation(.easeInOut(duration: 0.3)) { proxy.scrollTo(idx, anchor: .center) }
                }
            }
        }
    }
}

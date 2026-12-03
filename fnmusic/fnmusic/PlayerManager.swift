import Foundation
import AVFoundation
import Combine

/// 播放队列 + AVPlayer 封装。
/// 音频地址是 NAS 上的 track/stream，需要带 music-token Cookie —— 登录时已把它写进
/// HTTPCookieStorage，AVURLAsset 默认会带，所以能边下边播、能拖进度。
final class PlayerManager: NSObject, ObservableObject {

    static let shared = PlayerManager()

    @Published var queue: [Track] = []
    @Published var current: Track?
    @Published var isPlaying = false
    @Published var currentTime: Double = 0        // 秒
    @Published var totalTime: Double = 0          // 秒
    @Published var lyrics: [LyricLine] = []
    @Published var currentLyricIndex: Int = -1

    enum Mode: String, CaseIterable {
        case sequence = "顺序播放"
        case loop = "单曲循环"
        case shuffle = "随机播放"
    }
    @Published var mode: Mode = .sequence

    private let player = AVPlayer()
    private var timeObserver: Any?
    private var endObserver: NSObjectProtocol?
    private var lyricTask: Task<Void, Never>?
    private var seeking = false

    override init() {
        super.init()
        player.automaticallyWaitsToMinimizeStalling = true
        let interval = CMTime(seconds: 0.25, preferredTimescale: 10)
        timeObserver = player.addPeriodicTimeObserver(forInterval: interval, queue: .main) { [weak self] t in
            guard let self = self, !self.seeking else { return }
            self.currentTime = t.seconds
            self.updateLyricIndex()
        }
        endObserver = NotificationCenter.default.addObserver(forName: .AVPlayerItemDidPlayToEndTime,
                                                            object: nil, queue: .main) { [weak self] _ in
            self?.onTrackEnded()
        }
    }

    // MARK: - 队列控制

    func play(_ track: Track, in list: [Track]) {
        queue = list
        guard let idx = list.firstIndex(where: { $0.guid == track.guid }) else {
            loadAndPlay(track); return
        }
        loadAndPlay(list[idx])
    }

    func playAll(_ list: [Track], start: Int = 0) {
        guard !list.isEmpty else { return }
        queue = list
        loadAndPlay(list[min(start, list.count - 1)])
    }

    private func loadAndPlay(_ track: Track) {
        current = track
        currentTime = 0
        totalTime = track.durationSeconds
        loadLyrics(for: track)
        guard let url = FnApi.streamURL(guid: track.guid) else { return }
        let asset = AVURLAsset(url: url)
        let item = AVPlayerItem(asset: asset)
        player.replaceCurrentItem(with: item)
        player.play()
        isPlaying = true
    }

    func togglePlay() {
        if isPlaying { player.pause(); isPlaying = false }
        else { player.play(); isPlaying = true }
    }

    func next() {
        guard !queue.isEmpty, let cur = current,
              let idx = queue.firstIndex(where: { $0.guid == cur.guid }) else { return }
        let nxt = idx + 1
        if nxt < queue.count { loadAndPlay(queue[nxt]) }
        else if mode == .loop { loadAndPlay(queue[idx]) }
        else if mode == .sequence { /* 末尾停住 */ player.pause(); isPlaying = false }
        else { loadAndPlay(queue.randomElement()!) }
    }

    func prev() {
        guard !queue.isEmpty, let cur = current,
              let idx = queue.firstIndex(where: { $0.guid == cur.guid }) else { return }
        // 已播超过 3 秒回到本曲开头，否则上一曲（和主流播放器一致）
        if currentTime > 3 { seek(to: 0); return }
        let prv = idx - 1
        if prv >= 0 { loadAndPlay(queue[prv]) }
        else { loadAndPlay(queue[0]) }
    }

    private func onTrackEnded() {
        switch mode {
        case .loop:
            if let c = current { loadAndPlay(c) }
        default:
            next()
        }
    }

    // MARK: - 进度

    func seek(to seconds: Double) {
        seeking = true
        currentTime = seconds
        let t = CMTime(seconds: seconds, preferredTimescale: 1000)
        player.seek(to: t, toleranceBefore: .zero, toleranceAfter: .zero) { [weak self] _ in
            self?.seeking = false
        }
    }

    func seekBy(_ delta: Double) {
        let d = max(0, min(totalTime, currentTime + delta))
        seek(to: d)
    }

    // MARK: - 歌词

    private func loadLyrics(for track: Track) {
        lyricTask?.cancel()
        lyrics = []
        currentLyricIndex = -1
        let guid = track.guid
        lyricTask = Task { [weak self] in
            let lines = await FnApi.shared.lyrics(guid: guid)
            guard !Task.isCancelled else { return }
            await MainActor.run {
                guard self?.current?.guid == guid else { return }
                self?.lyrics = lines
                self?.updateLyricIndex()
            }
        }
    }

    private func updateLyricIndex() {
        guard !lyrics.isEmpty else { return }
        let ms = currentTime * 1000
        var idx = -1
        for (i, l) in lyrics.enumerated() where l.time <= ms { idx = i }
        if idx != currentLyricIndex { currentLyricIndex = idx }
    }
}

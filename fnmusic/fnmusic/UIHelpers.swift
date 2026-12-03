import SwiftUI
import UIKit

/// 封面图加载器。
/// NAS 的封面接口需要 music-token Cookie，这里手动带上 Cookie 头请求，并做内存缓存 + 去重。
@MainActor
final class CoverCache: ObservableObject {
    static let shared = CoverCache()
    private let cache = NSCache<NSURL, UIImage>()
    private var tasks = [NSURL: Task<UIImage?, Never>]()

    private init() { cache.countLimit = 400 }

    func image(for url: URL) async -> UIImage? {
        let key = url as NSURL
        if let hit = cache.object(forKey: key) { return hit }
        if let running = tasks[key] { return await running.value }
        let task = Task<UIImage?, Never> {
            var req = URLRequest(url: url)
            req.setValue("fnmusic-tvos/1.0", forHTTPHeaderField: "User-Agent")
            let token = FnApi.shared.token
            if !token.isEmpty {
                req.setValue("music-token=\(FnApi.enc(token))", forHTTPHeaderField: "Cookie")
            }
            guard let (data, resp) = try? await URLSession.shared.data(for: req),
                  (resp as? HTTPURLResponse)?.statusCode == 200,
                  let img = UIImage(data: data) else { return nil }
            return img
        }
        tasks[key] = task
        let img = await task.value
        tasks.removeValue(forKey: key)
        if let img = img { cache.setObject(img, forKey: key) }
        return img
    }
}

/// 带缓存 + Cookie 的封面视图
struct CoverImage: View {
    let coverId: String
    var cornerRadius: CGFloat = 8
    @State private var image: UIImage?
    var body: some View {
        Group {
            if let url = FnApi.coverURL(coverId: coverId) {
                ZStack {
                    Rectangle().fill(Color(white: 0.16))
                    if let img = image {
                        Image(uiImage: img).resizable().aspectRatio(1, contentMode: .fill)
                    } else {
                        ProgressView().progressViewStyle(.circular)
                    }
                }
                .task(id: url) { image = await CoverCache.shared.image(for: url) }
            } else {
                placeholder
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .cornerRadius(cornerRadius)
        .clipped()
    }
    private var placeholder: some View {
        ZStack {
            RoundedRectangle(cornerRadius: cornerRadius).fill(Color(white: 0.16))
            Image(systemName: "music.note").font(.system(size: 40)).foregroundColor(.white.opacity(0.35))
        }
    }
}

// MARK: - 遥控器播放键（Siri Remote 的播放/暂停/上一首/下一首）

import MediaPlayer
import UIKit

extension AppDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        let center = MPRemoteCommandCenter.shared()
        center.playCommand.addTarget { _ in PlayerManager.shared.togglePlay(); return .success }
        center.pauseCommand.addTarget { _ in PlayerManager.shared.togglePlay(); return .success }
        center.togglePlayPauseCommand.addTarget { _ in PlayerManager.shared.togglePlay(); return .success }
        center.nextTrackCommand.addTarget { _ in PlayerManager.shared.next(); return .success }
        center.previousTrackCommand.addTarget { _ in PlayerManager.shared.prev(); return .success }
        center.changePlaybackPositionCommand.addTarget { [weak center] event in
            if let e = event as? MPChangePlaybackPositionCommandEvent {
                PlayerManager.shared.seek(to: e.positionTime)
            }
            _ = center
            return .success
        }
        return true
    }
}

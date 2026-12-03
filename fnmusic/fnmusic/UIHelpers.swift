import SwiftUI
import Combine

/// 封面图加载器。
/// NAS 的封面接口需要 music-token Cookie，系统 ImageLoading 默认带 HTTPCookieStorage，
/// 登录后 Cookie 已就位，所以直接用 AsyncImage 的 url 即可；这里额外做内存缓存。
final class CoverCache: NSObject, ObservableObject {
    static let shared = CoverCache()
    private let cache = NSCache<NSURL, UIImage>()
    private var inflight = [NSURL: PassthroughSubject<UIImage, Never>()]()

    func image(for url: URL) -> AnyPublisher<UIImage, Never> {
        if let hit = cache.object(forKey: url as NSURL) {
            return Just(hit).eraseToAnyPublisher()
        }
        if let sub = inflight[url as NSURL] {
            return sub.eraseToAnyPublisher()
        }
        let sub = PassthroughSubject<UIImage, Never>()
        inflight[url as NSURL] = sub
        var req = URLRequest(url: url)
        req.setValue("fnmusic-tvos/1.0", forHTTPHeaderField: "User-Agent")
        if let token = FnApi.shared.token, !token.isEmpty {
            req.setValue("music-token=\(FnApi.enc(token))", forHTTPHeaderField: "Cookie")
        }
        let task = URLSession.shared.dataTask(with: req) { [weak self] data, resp, _ in
            defer { self?.inflight.removeValue(forKey: url as NSURL) }
            guard let http = resp as? HTTPURLResponse, http.statusCode == 200,
                  let data = data, let img = UIImage(data: data) else { return }
            self?.cache.setObject(img, forKey: url as NSURL)
            sub.send(img)
            sub.send(completion: .finished)
        }
        task.resume()
        return sub.eraseToAnyPublisher()
    }
}

/// 带缓存 + Cookie 的封面视图
struct CoverImage: View {
    let coverId: String
    var cornerRadius: CGFloat = 8
    var body: some View {
        Group {
            if let url = FnApi.coverURL(coverId: coverId) {
                RemoteCover(url: url)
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

struct RemoteCover: View {
    let url: URL
    @StateObject private var loader = CoverLoader()
    var body: some View {
        Group {
            if let img = loader.image {
                Image(uiImage: img).resizable().aspectRatio(1, contentMode: .fit)
            } else {
                ZStack {
                    Rectangle().fill(Color(white: 0.16))
                    ProgressView().progressViewStyle(.circular)
                }
            }
        }
        .onAppear { loader.load(url) }
    }
}

@MainActor
final class CoverLoader: ObservableObject {
    @Published var image: UIImage?
    private var cancellable: AnyCancellable?
    func load(_ url: URL) {
        cancellable = CoverCache.shared.image(for: url)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] img in self?.image = img }
    }
}

/// 封面 URL 直接给 AsyncImage 用（Cookie 走共享 HTTPCookieStorage）
extension URL {
    static func cover(_ coverId: String) -> URL? { FnApi.coverURL(coverId: coverId) }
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

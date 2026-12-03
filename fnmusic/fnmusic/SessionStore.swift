import Foundation
import Combine

/// 登录会话 + 曲库缓存。曲库一次拉 500 首（track/list?size=500），与参考项目一致。
final class SessionStore: ObservableObject {

    static let shared = SessionStore()

    let api = FnApi.shared

    @Published var connected = FnApi.shared.connected
    @Published var connecting = false
    @Published var loginError: String?
    @Published var username = FnApi.shared.user

    // 曲库
    @Published var tracks: [Track] = []
    @Published var albums: [Album] = []
    @Published var artists: [Artist] = []
    @Published var playlists: [Playlist] = []
    @Published var loadingLibrary = false

    func savedBase() -> String { api.base }
    func savedUser() -> String { api.user }
    func hasSaved() -> Bool { api.hasSaved }

    /// 连接并登录。返回 nil=成功。
    @discardableResult
    func connect(base: String, user: String, pass: String, remember: Bool) async -> String? {
        await MainActor.run { connecting = true; loginError = nil }
        api.saveCred(b: base, u: user, p: pass, remember: remember)
        let err = await api.login(b: base, u: user, p: pass)
        await MainActor.run {
            connecting = false
            if let err = err {
                loginError = err
            } else {
                connected = true
                username = user
            }
        }
        if err == nil { await loadLibrary() }
        return err
    }

    /// 已记住密码时开机自动登录
    func autoLogin() async {
        guard !connected, api.hasSaved else { return }
        let base = api.base, user = api.user
        // 密码只存在本机，这里读回来（仅内存用）
        let pass = UserDefaults.standard.string(forKey: "fn.pass") ?? ""
        guard !pass.isEmpty else { return }
        _ = await connect(base: base, user: user, pass: pass, remember: true)
    }

    func logout() {
        api.forget()
        connected = false
        username = ""
        tracks = []; albums = []; artists = []; playlists = []
    }

    func loadLibrary() async {
        await MainActor.run { loadingLibrary = true }
        async let t = api.trackList(page: 1, size: 500)
        async let a = api.albumList()
        async let ar = api.artistList()
        async let pl = api.playlistList()
        let (tt, aa, arr, pll) = await (t, a, ar, pl)
        await MainActor.run {
            self.tracks = tt; self.albums = aa; self.artists = arr; self.playlists = pll
            self.loadingLibrary = false
        }
    }

    /// 专辑/歌手/歌单详情
    func detail(kind: String, guid: String) async -> [Track] {
        switch kind {
        case "album": return await api.albumDetail(guid: guid)
        case "artist": return await api.artistDetail(guid: guid)
        case "playlist": return await api.playlistDetail(guid: guid)
        default: return []
        }
    }
}

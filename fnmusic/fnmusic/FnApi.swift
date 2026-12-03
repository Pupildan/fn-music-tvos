import Foundation
import CryptoKit

/// 飞牛音乐私有 API 客户端（tvOS 版）。
///
/// 与参考项目 fn-music-tv 的 `FnApi.java` 一一对应：
/// - authx 签名：`AUTHX_PREFIX + "_" + path + "_" + nonce + "_" + ts + "_" + payloadHash + "_" + CLIENT_KEY` 的 md5
/// - 登录：`password-login`，密码先 sha256 再提交，换取 `music-token` 会话
/// - 全部请求走局域网里的自家 NAS，不访问任何外部域名
final class FnApi: NSObject, ObservableObject {

    static let shared = FnApi()
    static let apiBase = "/music/api/v1"

    // 签名常量：公开版不内置，改为运行时从 NAS 的 /music/ 前端 JS 里自动提取
    private(set) var authxPrefix = ""
    private(set) var clientKey = ""

    @Published private(set) var base = ""
    @Published private(set) var token = ""
    var user = ""
    private var pass = ""            // 仅内存，用于 token 过期自动重登
    private var rememberPass = false

    private let rnd = SystemRandomNumberGenerator()
    private let session: URLSession
    private let decoder = JSONDecoder()

    private override init() {
        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 20
        cfg.timeoutIntervalForResource = 120
        cfg.httpShouldSetCookies = true
        cfg.requestCachePolicy = .reloadIgnoringLocalCacheData
        let del = TrustAllDelegate()
        session = URLSession(configuration: cfg, delegate: del, delegateQueue: nil)
        super.init()
        decoder.keyDecodingStrategy = .useDefaultKeys
        restore()
    }

    // MARK: - 凭据持久化（Keychain 太重，tvOS 上用 UserDefaults 存 base/user，密码可选存）

    private var store: UserDefaults { .standard }
    private let kBase = "fn.base", kUser = "fn.user", kPass = "fn.pass",
                kPrefix = "fn.authxPrefix", kKey = "fn.clientKey",
                kRemember = "fn.remember", kDevice = "fn.deviceId"

    private func restore() {
        base = store.string(forKey: kBase) ?? ""
        user = store.string(forKey: kUser) ?? ""
        rememberPass = store.bool(forKey: kRemember)
        if rememberPass { pass = store.string(forKey: kPass) ?? "" }
        authxPrefix = store.string(forKey: kPrefix) ?? ""
        clientKey = store.string(forKey: kKey) ?? ""
    }

    func saveCred(b: String, u: String, p: String, remember: Bool) {
        base = FnApi.normalizeBase(b)
        user = u
        rememberPass = remember
        store.set(base, forKey: kBase)
        store.set(user, forKey: kUser)
        store.set(remember, forKey: kRemember)
        if remember { pass = p; store.set(p, forKey: kPass) }
        else { pass = p; store.removeObject(forKey: kPass) }   // 内存留着用于自动重登
    }

    func forget() {
        token = ""
        pass = ""
        store.removeObject(forKey: kPass)
    }

    var connected: Bool { !token.isEmpty }
    var hasSaved: Bool { !base.isEmpty && !user.isEmpty && (store.string(forKey: kPass)?.isEmpty == false) }

    // MARK: - 加解密 / 编码小工具

    static func md5(_ s: String) -> String {
        let d = Insecure.MD5.hash(data: Data(s.utf8))
        return d.map { String(format: "%02x", $0) }.joined()
    }
    static func sha256hex(_ s: String) -> String {
        let d = SHA256.hash(data: Data(s.utf8))
        return d.map { String(format: "%02x", $0) }.joined()
    }
    static func enc(_ s: String) -> String {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        return s.addingPercentEncoding(withAllowedCharacters: allowed) ?? s
    }
    /// key 排序 + URLSearchParams 风格编码
    static func canonicalQuery(_ q: [String: String]) -> String {
        guard !q.isEmpty else { return "" }
        return q.keys.sorted().compactMap { k -> String? in
            guard let v = q[k] else { return nil }
            return "\(enc(k))=\(enc(v))"
        }.joined(separator: "&")
    }
    /// 与桌面版 hashPayload 一致：处理孤立 % 后 decode 再 md5
    static func hashPayload(_ str: String) -> String {
        let t = str.replacingOccurrences(of: "%(?![0-9A-Fa-f]{2})", with: "%25", options: .regularExpression)
        if let dec = t.removingPercentEncoding { return md5(dec) }
        return md5(str)
    }
    static func normalizeBase(_ raw: String) -> String {
        var b = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        while b.hasSuffix("/") { b.removeLast() }
        if !b.isEmpty && b.range(of: "^https?://", options: [.regularExpression, .caseInsensitive]) == nil {
            b = "http://" + b
        }
        return b
    }

    /// 供重定向时重算 authx（TrustAllDelegate 用）
    func currentAuthx(for request: URLRequest) -> String {
        let path = request.url?.path ?? "/"
        let query = request.url?.query.map { q in
            Dictionary(uniqueKeysWithValues: q.split(separator: "&").map {
                let kv = $0.split(separator: "=", maxSplits: 1)
                return (String(kv[0]), kv.count > 1 ? String(kv[1]) : "")
            })
        }
        let body = request.httpBody.flatMap { String(data: $0, encoding: .utf8) }
        return makeAuthx(method: request.httpMethod ?? "GET", pathname: path, query: query, body: body)
    }

    private func makeAuthx(method: String, pathname: String, query: [String: String]?, body: String?) -> String {
        let isGet = method.uppercased() == "GET"
        let nonce = String(100000 + Int.random(in: 0..<900000, using: &rnd))
        let ts = String(Int64(Date().timeIntervalSince1970 * 1000))
        let payloadHash = isGet ? FnApi.hashPayload(FnApi.canonicalQuery(query ?? [:]))
                                : FnApi.md5(body ?? "")
        let src = [authxPrefix, pathname, nonce, ts, payloadHash, clientKey].joined(separator: "_")
        let sign = FnApi.md5(src)
        return "nonce=" + nonce + "&timestamp=" + ts + "&sign=" + sign
    }

    private func deviceId() -> String {
        if let v = store.string(forKey: kDevice), v.range(of: "^[a-f0-9]{32}$", options: .regularExpression) != nil {
            return v
        }
        let v = (0..<32).map { _ in String(format: "%x", Int.random(in: 0..<16)) }.joined()
        store.set(v, forKey: kDevice)
        return v
    }

    private func b64(_ s: String) -> String { Data(s.utf8).base64EncodedString() }

    // MARK: - 签名常量自动提取（去用户自己的 NAS 上取钥匙）

    var needSignKey: Bool { authxPrefix.isEmpty || clientKey.isEmpty }

    /// 去 base 这台 NAS 上把签名常量取回来。返回 nil=成功，否则是给人看的失败原因。
    func fetchSignKey(from raw: String) async -> String? {
        let root = FnApi.normalizeBase(raw)
        guard let url = URL(string: root + "/music/") else { return "地址无效" }
        guard let (data, resp) = try? await session.data(from: url) else {
            return "连不上这台 NAS 的音乐页面（\(root.replacingOccurrences(of: "/music/", with: ""))）"
        }
        guard (resp as? HTTPURLResponse)?.statusCode == 200, let html = String(data: data, encoding: .utf8),
              !html.isEmpty else {
            return "这台 NAS 上没有飞牛音乐（/music/ 打不开），得先在 NAS 上装好飞牛音乐"
        }
        // 首页列出二十来个 chunk，编着常量的排在中前段；挨个下、命中就停，最多 16 个
        let refs = matches(of: "(?:src|href)=\"(/[^\"]*?\\.js)\"", in: html).map { $0[1] }
        var tried = 0
        for u in refs {
            if tried >= 16 { break }
            tried += 1
            guard let ju = URL(string: root + u) else { continue }
            guard let (jd, jr) = try? await session.data(from: ju),
                  (jr as? HTTPURLResponse)?.statusCode == 200,
                  let js = String(data: jd, encoding: .utf8), js.contains("authx") else { continue }
            guard let m = firstMatch(of: "\\[`([^`]{12,80})`,[^\\[\\]]{0,80}?\\]\\.join\\(`_`\\)", in: js) else { continue }
            let prefix = m[1]
            var clientKey: String? = firstMatch(of: "[0-9A-Fa-f]{8}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{12}", in: js)
            if clientKey == nil {   // 异或混淆：new Uint8Array([...]) … ^185
                if let x = firstMatch(of: "new Uint8Array\\(\\[([0-9,\\s]+)\\]\\)([\\s\\S]{0,200}?)\\^(\\d{1,3})", in: js) {
                    let key = Int(x[3]) ?? 0
                    let bytes = x[1].replacingOccurrences(of: " ", with: "").split(separator: ",")
                    let decoded = bytes.compactMap { Int($0) }.map { String(Character(UnicodeScalar(($0 ^ key) & 0xFF)!)) }.joined()
                    if decoded.count >= 8 { clientKey = decoded }
                }
            }
            guard let ck = clientKey, ck.count >= 8 else { continue }
            await MainActor.run {
                self.authxPrefix = prefix
                self.clientKey = ck
                self.store.set(prefix, forKey: kPrefix)
                self.store.set(ck, forKey: kKey)
            }
            return nil
        }
        return "没能从这台 NAS 的音乐页面里取到签名常量（飞牛版本可能变了）"
    }

    // MARK: - 登录

    /// 返回 nil 表示成功，否则是错误文案
    @discardableResult
    func login(b: String, u: String, p: String, accessCode: String = "") async -> String? {
        var root = FnApi.normalizeBase(b)
        if needSignKey {
            if let err = await fetchSignKey(from: root) { return err }
        }
        root = FnApi.normalizeBase(b)
        let pathname = Self.apiBase + "/user/password-login"
        let body: [String: String] = ["username": u, "password": Self.sha256hex(p), "deviceId": deviceId()]
        guard let bodyData = try? JSONSerialization.data(withJSONObject: body) else { return "构造请求失败" }
        let bodyStr = String(data: bodyData, encoding: .utf8) ?? ""

        var req = request(pathname: pathname, query: nil, method: "POST", body: bodyStr)
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if !accessCode.isEmpty {
            req.setValue(b64(accessCode), forHTTPHeaderField: "x-access-code")
            req.setValue("app", forHTTPHeaderField: "x-access-source")
        }
        do {
            let (data, resp) = try await session.data(for: req)
            guard let obj = try? decoder.decode(FnEnvelope<LoginData>.self, from: data) else {
                return "登录失败（HTTP \((resp as? HTTPURLResponse)?.statusCode ?? 0)）"
            }
            if obj.code == 0, let tk = obj.data?.userToken, !tk.isEmpty {
                token = tk
                // 把 token 作为 music-token Cookie 存进共享存储，AVPlayer 播放器也能带上
                setTokenCookie(tk)
                await MainActor.run { self.objectWillChange.send() }
                return nil
            }
            return obj.msg.isEmpty ? "登录失败（HTTP \((resp as? HTTPURLResponse)?.statusCode ?? 0)）" : obj.msg
        } catch {
            return "连不上 NAS：\(error.localizedDescription)"
        }
    }

    private func setTokenCookie(_ tk: String) {
        guard let url = URL(string: base), let host = url.host else { return }
        let c = HTTPCookie(properties: [
            .domain: host, .path: "/", .name: "music-token",
            .value: tk, .secure: url.scheme == "https"
        ])!
        HTTPCookieStorage.shared.setCookie(c)
        session.configuration.httpCookieStorage?.setCookie(c)
    }

    // MARK: - 通用请求

    private func request(pathname: String, query: [String: String]?, method: String, body: String?) -> URLRequest {
        var urlStr = base + pathname
        if let q = query, !q.isEmpty { urlStr += "?" + FnApi.buildQuery(q) }
        let req = URLRequest(url: URL(string: urlStr)!)
        var r = req
        r.httpMethod = method
        r.setValue("application/json, */*", forHTTPHeaderField: "Accept")
        r.setValue("zh-CN", forHTTPHeaderField: "Accept-Language")
        r.setValue("fnmusic-tvos/1.0", forHTTPHeaderField: "User-Agent")
        r.setValue(makeAuthx(method: method, pathname: pathname, query: query, body: body), forHTTPHeaderField: "authx")
        if !token.isEmpty {
            r.setValue("music-token=\(FnApi.enc(token))", forHTTPHeaderField: "Cookie")
        }
        if let b = body { r.httpBody = Data(b.utf8) }
        return r
    }

    /// 带 401/120001/99999 自动重登重试一次的 GET
    func apiGet(_ path: String, _ query: [String: String] = [:]) async throws -> Data {
        let pathname = Self.apiBase + path
        let req = request(pathname: pathname, query: query.isEmpty ? nil : query, method: "GET", body: nil)
        let (data, resp) = try await session.data(for: req)
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        var expired = code == 401
        if !expired, let env = try? decoder.decode(FnEnvelope<Empty>.self, from: data),
           env.code == 120001 || env.code == 99999 { expired = true }
        if expired, !pass.isEmpty {
            if await login(b: base, u: user, p: pass) == nil {
                let req2 = request(pathname: pathname, query: query.isEmpty ? nil : query, method: "GET", body: nil)
                let (d2, _) = try await session.data(for: req2)
                return d2
            }
        }
        return data
    }

    static func buildQuery(_ q: [String: String]) -> String {
        q.map { "\(enc($0.key))=\(enc($0.value))" }.joined(separator: "&")
    }

    // MARK: - 业务接口

    static func coverURL(coverId: String) -> URL? {
        guard !coverId.isEmpty, !shared.base.isEmpty else { return nil }
        return URL(string: shared.base + Self.apiBase + "/static/cover?coverId=" + FnApi.enc(coverId))
    }

    static func streamURL(guid: String) -> URL? {
        guard !guid.isEmpty, !shared.base.isEmpty else { return nil }
        return URL(string: shared.base + Self.apiBase + "/track/stream?guid=" + FnApi.enc(guid))
    }

    func trackList(page: Int = 1, size: Int = 500) async -> [Track] {
        let data = try? await apiGet("/track/list", ["page": "\(page)", "size": "\(size)"])
        return decodeList(Track.self, from: data)
    }
    func albumList(size: Int = 200) async -> [Album] {
        decodeList(Album.self, from: try? await apiGet("/album/list", ["page": "1", "size": "\(size)"]))
    }
    func artistList() async -> [Artist] {
        decodeList(Artist.self, from: try? await apiGet("/artist/list-all"))
    }
    func playlistList() async -> [Playlist] {
        decodeList(Playlist.self, from: try? await apiGet("/playlist/list"))
    }
    func albumDetail(guid: String) async -> [Track] {
        decodeList(Track.self, from: try? await apiGet("/track/album-detail/list", ["albumGUID": guid, "page": "1", "size": "300"]))
    }
    func artistDetail(guid: String) async -> [Track] {
        decodeList(Track.self, from: try? await apiGet("/track/artist-detail/list", ["artistGUID": guid, "page": "1", "size": "300"]))
    }
    func playlistDetail(guid: String) async -> [Track] {
        decodeList(Track.self, from: try? await apiGet("/track/playlist-detail/list", ["playlistGUID": guid, "page": "1", "size": "300"]))
    }
    func lyrics(guid: String) async -> [LyricLine] {
        guard let data = try? await apiGet("/lyric/list", ["trackGUID": guid]) else { return [] }
        let list = FnApi.dataArray(from: data)
        for item in list {
            for key in ["content", "lyric", "lrc", "text"] {
                if let raw = item[key] as? String, !raw.isEmpty {
                    return FnApi.parseLrc(raw)
                }
            }
        }
        return []
    }

    // MARK: - 解析辅助

    private func decodeList<T: Decodable>(_ type: T.Type, from data: Data?) -> [T] {
        guard let data = data,
              let obj = try? JSONSerialization.jsonObject(with: data) else { return [] }
        let arr = FnApi.extractArray(obj)
        guard let d2 = try? JSONSerialization.data(withJSONObject: arr) else { return [] }
        return (try? decoder.decode([T].self, from: d2)) ?? []
    }

    static func dataArray(from data: Data) -> [[String: Any]] {
        guard let obj = try? JSONSerialization.jsonObject(with: data) else { return [] }
        return extractArray(obj)
    }
    static func extractArray(_ obj: Any) -> [[String: Any]] {
        if let arr = obj as? [[String: Any]] { return arr }
        if let dict = obj as? [String: Any] {
            for key in ["tracks", "list", "items", "rows", "albums", "artists", "playlists", "data"] {
                if let v = dict[key] { let r = extractArray(v); if !r.isEmpty { return r } }
            }
        }
        return []
    }

    static func parseLrc(_ raw: String) -> [LyricLine] {
        var out: [LyricLine] = []
        let re = try! NSRegularExpression(pattern: "\\[(\\d{1,2}):(\\d{1,2})(?:[.:](\\d{1,3}))?\\]")
        for line in raw.components(separatedBy: .newlines) {
            let ns = line as NSString
            let ms = re.matches(in: line, range: NSRange(location: 0, length: ns.length))
            guard !ms.isEmpty else { continue }
            var times: [Double] = []
            for m in ms {
                let min = Double(ns.substring(with: m.range(at: 1))) ?? 0
                let sec = Double(ns.substring(with: m.range(at: 2))) ?? 0
                var frac = 0.0
                if m.range(at: 3).location != NSNotFound {
                    let f = ns.substring(with: m.range(at: 3))
                    frac = (Double(f) ?? 0) / pow(10, Double(f.count))
                }
                times.append(min * 60000 + sec * 1000 + frac * 1000)
            }
            let text = re.stringByReplacingMatches(in: line, range: NSRange(location: 0, length: ns.length), withTemplate: "")
                .trimmingCharacters(in: .whitespaces)
            for t in times { out.append(LyricLine(time: t, text: text)) }
        }
        return out.sorted { $0.time < $1.time }
    }

    private func matches(of pattern: String, in text: String) -> [[String]] {
        let re = try! NSRegularExpression(pattern: pattern)
        return re.matches(in: text, range: NSRange(location: 0, length: text.count)).map { m in
            (0...m.numberOfRanges - 1).map { i in
                let r = m.range(at: i)
                return r.location == NSNotFound ? "" : (text as NSString).substring(with: r)
            }
        }
    }
    private func firstMatch(of pattern: String, in text: String) -> [String]? {
        matches(of: pattern, in: text).first
    }
}

// MARK: - 自签证书信任（局域网自家 NAS）

final class TrustAllDelegate: NSObject, URLSessionDelegate {
    func urlSession(_ session: URLSession, didReceive challenge: URLAuthenticationChallenge,
                    completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void) {
        if challenge.protectionSpace.authenticationMethod == NSURLAuthenticationMethodServerTrust,
           let trust = challenge.protectionSpace.serverTrust {
            completionHandler(.useCredential, URLCredential(trust: trust))
        } else {
            completionHandler(.performDefaultHandling, nil)
        }
    }
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        var r = request
        if let token = FnApi.shared.token, !token.isEmpty {
            r.setValue("music-token=\(FnApi.enc(token))", forHTTPHeaderField: "Cookie")
            r.setValue(FnApi.shared.currentAuthx(for: request), forHTTPHeaderField: "authx")
        }
        completionHandler(r)
    }
}

// MARK: - 响应外壳

struct FnEnvelope<T: Decodable>: Decodable {
    let code: Int
    let msg: String
    let data: T?
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: AnyKey.self)
        code = (try? c.decode(Int.self, forKey: .code)) ?? -1
        msg = (try? c.decode(String.self, forKey: .msg)) ?? ""
        data = try? c.decode(T.self, forKey: .data)
    }
}
struct Empty: Decodable {}
struct LoginData: Decodable { let userToken: String? }
struct AnyKey: CodingKey {
    var stringValue: String; var intValue: Int? = nil
    init(stringValue: String) { self.stringValue = stringValue }
    init(intValue: Int) { self.stringValue = "\(intValue)"; self.intValue = intValue }
    static let code = AnyKey(stringValue: "code")
    static let msg = AnyKey(stringValue: "msg")
    static let data = AnyKey(stringValue: "data")
}

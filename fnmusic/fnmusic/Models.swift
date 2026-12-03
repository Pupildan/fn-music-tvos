import Foundation

/// 曲目。接口字段不确定（guid/id、title/name、audioSpec.*），跟参考项目 normalizeTrack 一一对应地做兜底。
struct Track: Identifiable, Hashable, Decodable {
    var id: String { guid }
    let guid: String
    let title: String
    let artist: String
    let album: String
    let coverId: String
    let duration: Double      // 毫秒
    let format: String
    let bitrate: Int
    let sampleRate: Int
    let channels: Int
    let size: Int

    init(from d: Decoder) {
        let c = try! d.container(keyedBy: AnyKey.self)
        func s(_ keys: [AnyKey]) -> String {
            for k in keys { if let v = try? c.decode(String.self, forKey: k), !v.isEmpty { return v } }
            return ""
        }
        func i(_ keys: [AnyKey]) -> Int {
            for k in keys {
                if let v = try? c.decode(Int.self, forKey: k) { return v }
                if let v = try? c.decode(Double.self, forKey: k) { return Int(v) }
            }
            return 0
        }
        func dd(_ keys: [AnyKey]) -> Double {
            for k in keys {
                if let v = try? c.decode(Double.self, forKey: k) { return v }
                if let v = try? c.decode(Int.self, forKey: k) { return Double(v) }
            }
            return 0
        }
        guid = s([AnyKey(stringValue: "guid"), AnyKey(stringValue: "id")])
        title = { let v = s([AnyKey(stringValue: "title"), AnyKey(stringValue: "name")]); return v.isEmpty ? "未知曲目" : v }()

        // artists: [{name}] -> "a / b"；否则 album 字符串
        var artistStr = ""
        if let arr = try? c.decode([[String: String]].self, forKey: AnyKey(stringValue: "artists")) {
            artistStr = arr.compactMap { $0["name"] }.filter { !$0.isEmpty }.joined(separator: " / ")
        }
        if artistStr.isEmpty { artistStr = s([AnyKey(stringValue: "artist")]) }
        artist = artistStr.isEmpty ? "未知歌手" : artistStr

        // album: 对象 { name/title } 或字符串
        var albumStr = ""
        if let obj = try? c.decode([String: String].self, forKey: AnyKey(stringValue: "album")) {
            albumStr = obj["name"] ?? obj["title"] ?? ""
        }
        if albumStr.isEmpty { albumStr = s([AnyKey(stringValue: "album")]) }
        album = albumStr

        var cover = s([AnyKey(stringValue: "coverId")])
        if cover.isEmpty, let obj = try? c.decode([String: String].self, forKey: AnyKey(stringValue: "album")) {
            cover = obj["coverId"] ?? ""
        }
        coverId = cover

        var dur = dd([AnyKey(stringValue: "duration")])
        var fmt = s([AnyKey(stringValue: "format"), AnyKey(stringValue: "extension")])
        var br = i([AnyKey(stringValue: "bitRate"), AnyKey(stringValue: "bitrate"), AnyKey(stringValue: "bit_rate")])
        var sr = i([AnyKey(stringValue: "sampleRate"), AnyKey(stringValue: "sample_rate"), AnyKey(stringValue: "sampleRateHz")])
        var ch = i([AnyKey(stringValue: "channels"), AnyKey(stringValue: "channel")])
        var sz = i([AnyKey(stringValue: "size"), AnyKey(stringValue: "fileSize"), AnyKey(stringValue: "file_size")])
        // audioSpec 嵌套兜底
        if let sp = try? c.nestedContainer(keyedBy: AnyKey.self, forKey: AnyKey(stringValue: "audioSpec")) {
            if dur == 0 { dur = (try? sp.decode(Double.self, forKey: AnyKey(stringValue: "duration"))) ?? 0 }
            if fmt.isEmpty { fmt = (try? sp.decode(String.self, forKey: AnyKey(stringValue: "extension"))) ?? "" }
            if br == 0 { br = (try? sp.decode(Int.self, forKey: AnyKey(stringValue: "bitRate"))) ?? 0 }
            if sr == 0 { sr = (try? sp.decode(Int.self, forKey: AnyKey(stringValue: "sampleRate"))) ?? 0 }
            if ch == 0 { ch = (try? sp.decode(Int.self, forKey: AnyKey(stringValue: "channels"))) ?? 0 }
            if sz == 0 { sz = (try? sp.decode(Int.self, forKey: AnyKey(stringValue: "size"))) ?? 0 }
        }
        duration = dur; format = fmt; bitrate = br; sampleRate = sr; channels = ch; size = sz
    }
    init(guid: String, title: String, artist: String, album: String, coverId: String,
         duration: Double, format: String, bitrate: Int, sampleRate: Int, channels: Int, size: Int) {
        self.guid = guid; self.title = title; self.artist = artist; self.album = album
        self.coverId = coverId; self.duration = duration; self.format = format
        self.bitrate = bitrate; self.sampleRate = sampleRate; self.channels = channels; self.size = size
    }
    static func == (l: Track, r: Track) -> Bool { l.guid == r.guid }
    func hash(into h: inout Hasher) { h.combine(guid) }

    var durationSeconds: Double { duration / 1000.0 }
    var timeText: String {
        let t = Int(durationSeconds.rounded())
        return String(format: "%d:%02d", t / 60, t % 60)
    }
    /// 「FLAC · 850 kbps · 96 kHz」这类技术参数（参考项目 1.1.0）
    var techText: String {
        var parts: [String] = []
        if !format.isEmpty { parts.append(format.uppercased()) }
        if bitrate > 0 { parts.append("\(bitrate) kbps") }
        if sampleRate > 0 { parts.append(String(format: "%.1f kHz", Double(sampleRate) / 1000.0)) }
        return parts.joined(separator: " · ")
    }
}

// audioSpec 嵌套对象的 duration 兜底：decode 时若顶层没有，尝试 audioSpec.duration
struct Album: Identifiable, Hashable, Decodable {
    var id: String { guid }
    let guid: String
    let name: String
    let artist: String
    let coverId: String
    init(from d: Decoder) {
        let c = try! d.container(keyedBy: AnyKey.self)
        guid = (try? c.decode(String.self, forKey: AnyKey(stringValue: "guid"))) ?? (try? c.decode(String.self, forKey: AnyKey(stringValue: "albumGUID"))) ?? ""
        name = (try? c.decode(String.self, forKey: AnyKey(stringValue: "name"))) ?? (try? c.decode(String.self, forKey: AnyKey(stringValue: "title"))) ?? "未命名专辑"
        var a = ""
        if let arr = try? c.decode([[String: String]].self, forKey: AnyKey(stringValue: "artists")) {
            a = arr.compactMap { $0["name"] }.joined(separator: " / ")
        }
        if a.isEmpty { a = (try? c.decode(String.self, forKey: AnyKey(stringValue: "artist"))) ?? "" }
        artist = a
        coverId = (try? c.decode(String.self, forKey: AnyKey(stringValue: "coverId"))) ?? ""
    }
}

struct Artist: Identifiable, Hashable, Decodable {
    var id: String { guid }
    let guid: String
    let name: String
    let coverId: String
    init(from d: Decoder) {
        let c = try! d.container(keyedBy: AnyKey.self)
        guid = (try? c.decode(String.self, forKey: AnyKey(stringValue: "guid"))) ?? (try? c.decode(String.self, forKey: AnyKey(stringValue: "artistGUID"))) ?? ""
        name = (try? c.decode(String.self, forKey: AnyKey(stringValue: "name"))) ?? (try? c.decode(String.self, forKey: AnyKey(stringValue: "title"))) ?? "未知歌手"
        coverId = (try? c.decode(String.self, forKey: AnyKey(stringValue: "coverId"))) ?? ""
    }
}

struct Playlist: Identifiable, Hashable, Decodable {
    var id: String { guid }
    let guid: String
    let name: String
    let coverId: String
    init(from d: Decoder) {
        let c = try! d.container(keyedBy: AnyKey.self)
        guid = (try? c.decode(String.self, forKey: AnyKey(stringValue: "guid"))) ?? (try? c.decode(String.self, forKey: AnyKey(stringValue: "playlistGUID"))) ?? ""
        name = (try? c.decode(String.self, forKey: AnyKey(stringValue: "name"))) ?? (try? c.decode(String.self, forKey: AnyKey(stringValue: "title"))) ?? "未命名歌单"
        coverId = (try? c.decode(String.self, forKey: AnyKey(stringValue: "coverId"))) ?? ""
    }
}

struct LyricLine: Hashable {
    let time: Double   // 毫秒
    let text: String
}

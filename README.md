# 飞牛音乐 for tvOS

第三方 **飞牛（fnOS）音乐** 的 Apple TV 客户端。界面 1:1 复刻 **tvOS 版 Apple Music**，
数据接入方式参考 [kunjingdi/fn-music-tv](https://github.com/kunjingdi/fn-music-tv)（Android TV 版）。

原生 SwiftUI + AVFoundation，只用遥控器就能听歌。只连你自己的 NAS，不经过任何第三方服务器。

---

## 一、数据接入（与参考项目一一对应）

```
SwiftUI 界面（遥控器焦点）
   ↓ 直接调用
FnApi.swift（authx 签名 + music-token 会话）
   ↓ https/http
你的飞牛 NAS：http://<你的飞牛地址>:5666/music/api/v1
```

和参考项目一样，飞牛这套私有接口要 **authx 签名** 和 **music-token 会话**，
登录密码先 sha256 再提交。这些都在 App 内完成，密钥和密码不外泄。

| 能力 | 接口 |
|---|---|
| 登录 | `POST /user/password-login`（密码 sha256） |
| 歌曲 | `GET /track/list?page=1&size=500` |
| 专辑 / 歌手 / 歌单 | `/album/list`、`/artist/list-all`、`/playlist/list` |
| 详情 | `/track/album-detail/list`、`/track/artist-detail/list`、`/track/playlist-detail/list` |
| 封面 | `/static/cover?coverId=` |
| 播放 | `/track/stream?guid=`（AVPlayer，按 Range 边下边播） |
| 歌词 | `/lyric/list?trackGUID=`（LRC 解析） |

**签名常量不内置**：authxPrefix / clientKey 是飞牛前端的逆向成果，不该跟着安装包流传。
和参考项目 1.3.3 起的做法一致 —— **连哪台 NAS，就去哪台把钥匙取回来**：
登录时 App 自动去你填的 NAS 的 `/music/` 前端 JS 里把这两个常量提取出来（一个明文、一个异或混淆），
用你自己的钥匙开你自己的门。

**自签证书**：飞牛默认同时开 http(5666) 和 https(5667)，https 用自签证书。
全部请求走局域网里的自家 NAS，不访问任何外部域名，所以统一信任自签证书。

---

## 二、界面（1:1 复刻 tvOS Apple Music）

- **顶部胶囊 tab**：发现 / 搜索 / 资料库，聚焦时白底胶囊高亮放大
- **发现页**：横向瀑布流（最近添加 / 专辑 / 歌手 / 歌单 / 全部歌曲），封面卡片聚焦时放大 + 亮边 + 投影
- **资料库**：左侧分类（歌曲/专辑/歌手/歌单）+ 右侧列表/网格
- **搜索**：顶部搜索框 + 热门词 + 结果瀑布流
- **正在播放**：全屏，封面放大高斯模糊背景，中央大封面，进度条可拖，传输控件（上一首/播放/下一首），右侧滚动歌词
- **底部迷你播放条**：任意页可唤起全屏播放页
- 全程原生焦点引擎（Siri Remote 方向键 + OK），播放/暂停/上一首/下一首走 MPRemoteCommandCenter

---

## 三、构建

用 Xcode 打开 `fnmusic.xcodeproj`，选 tvOS 目标，Archive 即可。

CI：推送到 main 会触发 GitHub Actions（`.github/workflows/build-tvos.yml`），
用 `xcodebuild archive`（关闭代码签名）出 **unsigned ipa**，产物名 `fnmusic-tvos-unsigned`。
unsigned ipa 需用 AltStore / SideStore 自签安装。

### 版本号

每次交付在 `fnmusic.xcodeproj` 的 `MARKETING_VERSION` 递增（当前 v1.0）。

---

## 四、已知限制

- 曲库一次拉 500 首（`track/list?size=500`），超过 500 首靠搜索或专辑/歌手里找（与参考项目一致）
- 音频解码靠系统：MP3 / AAC / FLAC / WAV 没问题，APE / DSD 不支持
- 只测了主流程；飞牛改版可能导致签名常量提取失效，登录时会如实报错

---

## 五、目录

```
fn-music-tvos/
├── fnmusic.xcodeproj/          Xcode 工程
├── fnmusic/fnmusic/
│   ├── fnmusicApp.swift        入口 + AVAudioSession
│   ├── FnApi.swift             飞牛私有 API 客户端（签名/登录/接口）
│   ├── Models.swift            Track / Album / Artist / Playlist / Lyric
│   ├── PlayerManager.swift     队列 + AVPlayer + 歌词
│   ├── SessionStore.swift      会话 + 曲库缓存
│   ├── UIHelpers.swift         封面缓存 + 遥控器播放键
│   ├── RootView.swift          顶部 tab + 迷你条
│   ├── DiscoverView.swift      发现页瀑布流
│   ├── LibraryView.swift       资料库
│   ├── SearchView.swift        搜索
│   ├── TrackListView.swift     专辑/歌手/歌单详情
│   ├── NowPlayingView.swift    全屏播放页 + 歌词
│   └── LoginView.swift         登录页
└── .github/workflows/          CI 构建 unsigned ipa
```

---

*数据接入参考：[kunjingdi/fn-music-tv](https://github.com/kunjingdi/fn-music-tv)。仅供学习交流。*

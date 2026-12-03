import SwiftUI
import AVFoundation

@main
struct fnmusicApp: App {
    @UIApplicationDelegateAdaptor private var delegate: AppDelegate
    @StateObject private var session = SessionStore.shared
    @StateObject private var player = PlayerManager.shared

    init() {
        // tvOS 上用 AVAudioSession 声明「视频/媒体」播放类别，保证遥控器播放/暂停键可达
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
        try? AVAudioSession.sharedInstance().setActive(true)
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(session)
                .environmentObject(player)
                .background(Color.black)
        }
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate {
    // 遥控器播放键注册在 UIHelpers.swift 的扩展里
}

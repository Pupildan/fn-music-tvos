import SwiftUI

/// 登录页：填 NAS 地址 + 账号 + 密码。
/// 和参考项目一致：地址不带协议时自动补 http://，并信任自签证书；
/// 公开版不内置签名常量，连接时自动去这台 NAS 的 /music/ 前端取。
struct LoginView: View {
    @EnvironmentObject var session: SessionStore
    @State private var base = ""
    @State private var user = ""
    @State private var pass = ""
    @State private var remember = true
    @FocusState private var field: Field?

    enum Field: Hashable { case base, user, pass, submit }

    var body: some View {
        VStack(spacing: 0) {
            Spacer()
            // 顶部品牌
            VStack(spacing: 18) {
                Image(systemName: "music.note")
                    .font(.system(size: 64, weight: .bold))
                    .foregroundColor(.red)
                Text("飞牛音乐").font(.largeTitle).fontWeight(.bold)
                Text("连上你自己的飞牛 NAS，听你自己的歌")
                    .font(.subheadline).foregroundColor(.secondary)
            }
            .padding(.bottom, 50)

            VStack(spacing: 22) {
                inputRow(.base, icon: "server.rack", placeholder: "NAS 地址（如 192.168.1.100:5666）", text: $base)
                inputRow(.user, icon: "person", placeholder: "账号", text: $user)
                inputRow(.pass, icon: "lock", placeholder: "密码", text: $pass, secure: true)

                Toggle(isOn: $remember) {
                    Text("记住密码（下次开机自动登录）").font(.subheadline)
                }
                .toggleStyle(.switch)
                .padding(.horizontal, 4)

                if let err = session.loginError {
                    Text(err).font(.subheadline).foregroundColor(.red)
                        .multilineTextAlignment(.center)
                }

                Button {
                    Task { _ = await session.connect(base: base, user: user, pass: pass, remember: remember) }
                } label: {
                    HStack {
                        if session.connecting { ProgressView().progressViewStyle(.circular).tint(.white) }
                        else { Image(systemName: "arrow.right.circle.fill") }
                        Text(session.connecting ? "连接中…" : "连接并登录").font(.headline)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                }
                .buttonStyle(.borderedProminent)
                .disabled(session.connecting || base.isEmpty || user.isEmpty || pass.isEmpty)
                .focused($field, equals: .submit)
            }
            .frame(width: 620)
            .padding(40)
            .background(RoundedRectangle(cornerRadius: 20).fill(Color.white.opacity(0.05)))

            Spacer()
            Spacer()
        }
        .frame(maxWidth: .infinity)
        .background(Color.black)
        .onAppear {
            base = session.savedBase()
            user = session.savedUser()
            if session.hasSaved() { pass = UserDefaults.standard.string(forKey: "fn.pass") ?? "" }
            field = .base
        }
    }

    private func inputRow(_ f: Field, icon: String, placeholder: String,
                          text: Binding<String>, secure: Bool = false) -> some View {
        HStack(spacing: 16) {
            Image(systemName: icon).font(.title3).foregroundColor(.secondary).frame(width: 30)
            Group {
                if secure { SecureField(placeholder, text: text) }
                else { TextField(placeholder, text: text) }
            }
            .textFieldStyle(.plain).font(.title3)
            .focused($field, equals: f)
        }
        .padding(.horizontal, 20).padding(.vertical, 16)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color.white.opacity(0.08)))
    }
}

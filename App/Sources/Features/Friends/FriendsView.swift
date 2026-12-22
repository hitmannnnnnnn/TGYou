import SwiftUI

/// 好友课表：列表 + 添加。
struct FriendsView: View {
    @State private var store = FriendsStore()
    @State private var friends: [Friend] = []
    @State private var showingAdd = false
    @State private var message: String?

    var body: some View {
        List {
            if let message {
                Section {
                    Text(message)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                .listRowBackground(CampusRowBackground())
            }

            if friends.isEmpty {
                Section {
                    ContentUnavailableView(
                        "还没有好友",
                        systemImage: "person.2",
                        description: Text("轻点右上角的加号添加好友课表")
                    )
                }
                .listRowBackground(CampusRowBackground())
            } else {
                Section("好友（\(friends.count)）") {
                    ForEach(friends) { friend in
                        if friend.hasSchedule {
                            NavigationLink {
                                FriendScheduleView(friend: friend)
                            } label: {
                                friendRow(friend)
                            }
                            .swipeActions(edge: .trailing) {
                                Button(role: .destructive) {
                                    delete(friend)
                                } label: {
                                    Label("删除", systemImage: "trash")
                                }
                            }
                        } else {
                            friendRow(friend)
                                .swipeActions(edge: .trailing) {
                                    Button(role: .destructive) {
                                        delete(friend)
                                    } label: {
                                        Label("删除", systemImage: "trash")
                                    }
                                }
                        }
                    }
                }
                .listRowBackground(CampusRowBackground())
            }
        }
        .campusPage()
        .navigationTitle("好友课表")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showingAdd = true
                } label: {
                    Image(systemName: "plus")
                }
            }
        }
        .sheet(isPresented: $showingAdd) {
            AddFriendView { friend in
                store.upsert(friend)
                reload()
                message = "已添加 \(friend.nickname)"
            }
        }
        .task { reload() }
    }

    private func reload() {
        friends = store.list()
    }

    private func delete(_ friend: Friend) {
        store.remove(id: friend.id)
        reload()
    }

    private func friendRow(_ friend: Friend) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "person.fill").campusIcon(size: 40)
                .background(Color.accentColor.opacity(0.1), in: Circle())
            VStack(alignment: .leading, spacing: 4) {
                Text(friend.nickname.isEmpty ? friend.account : friend.nickname).font(.headline)
                if !friend.nickname.isEmpty { Text(friend.account).font(.caption).foregroundStyle(.secondary) }
            }
            Spacer()
            Text(friend.hasSchedule ? "\(friend.courses.count) 节" : "待同步")
                .font(.caption.weight(.medium)).foregroundStyle(Color.accentColor)
                .padding(.horizontal, 10).padding(.vertical, 5)
                .background(Color.accentColor.opacity(0.1), in: Capsule())
        }
        .padding(.vertical, 5)
    }
}

/// 添加好友：用对方的教务账号抓一次课表。
struct AddFriendView: View {
    @Environment(\.dismiss) private var dismiss

    let onSaved: (Friend) -> Void

    @State private var account = ""
    @State private var password = ""
    @State private var nickname = ""
    // 不要写死下标：学校预设从 2 个减到 1 个时，schoolPresets[1] 会越界崩溃。
    // 用 first + 兜底常量，以后加减预设都不会在初始化时炸。
    @State private var baseUrl =
        schoolPresets.first?.baseUrl ?? TGYouDefaults.defaultBaseURL
    @State private var working = false
    @State private var errorText: String?

    // 验证码：URP 登录必须输，所以「抓取」失败时会转成这一屏
    @State private var captchaImage: Data?
    @State private var captchaText = ""
    @State private var needsCaptcha = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    if schoolPresets.count > 1 {
                        Picker("学校", selection: $baseUrl) {
                            ForEach(schoolPresets) { preset in
                                Text(preset.name).tag(preset.baseUrl)
                            }
                        }
                    }
                    TextField("备注名（可留空）", text: $nickname)
                    TextField("学号", text: $account)
                        .keyboardType(.asciiCapable)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                    SecureField("密码", text: $password)
                } footer: {
                    Text("密码会加密后存在本机，仅用于以后重新抓课表。用对方账号登录会顶掉你自己的会话，下次同步自己课表要重新输验证码。")
                }
                .listRowBackground(CampusRowBackground())

                if needsCaptcha {
                    Section {
                        if let captchaImage, let uiImage = UIImage(data: captchaImage) {
                            HStack {
                                Image(uiImage: uiImage)
                                    .resizable()
                                    .scaledToFit()
                                    .frame(height: 44)
                                    .clipShape(RoundedRectangle(cornerRadius: 6))
                                Spacer()
                                Button("换一张") { loadCaptcha() }
                                    .buttonStyle(.borderless)
                                    .disabled(working)
                            }
                        } else {
                            HStack {
                                Text("验证码图片加载失败").font(.footnote).foregroundStyle(.secondary)
                                Spacer()
                                Button("重试") { loadCaptcha() }
                                    .buttonStyle(.borderless)
                            }
                        }
                        TextField("输入图中验证码", text: $captchaText)
                            .keyboardType(.asciiCapable)
                            .autocorrectionDisabled()
                            .textInputAutocapitalization(.never)
                    } header: {
                        Text("对方账号的登录验证码")
                    } footer: {
                        Text("这是登录对方教务时的图形验证码，不是你自己账号的。")
                    }
                    .listRowBackground(CampusRowBackground())
                }

                if let errorText {
                    Section {
                        Label(errorText, systemImage: "exclamationmark.triangle")
                            .font(.footnote)
                            .foregroundStyle(.red)
                    }
                    .listRowBackground(CampusRowBackground())
                }

                Section {
                    Button {
                        needsCaptcha ? retryWithCaptcha() : attempt(captcha: "")
                    } label: {
                        HStack {
                            Spacer()
                            if working { ProgressView().padding(.trailing, 6) }
                            Text(buttonTitle)
                                .fontWeight(.semibold)
                            Spacer()
                        }
                    }
                    .disabled(working || account.isEmpty || password.isEmpty
                              || (needsCaptcha && captchaText.isEmpty))
                }
                .listRowBackground(CampusRowBackground())
            }
            .campusPage()
            .navigationTitle("添加好友")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
            }
        }
    }

    private var buttonTitle: String {
        if working { return "正在抓取…" }
        return needsCaptcha ? "带验证码重试" : "抓取课表"
    }

    private func retryWithCaptcha() {
        attempt(captcha: captchaText.trimmingCharacters(in: .whitespaces))
    }

    private func attempt(captcha: String) {
        guard !working else { return }
        working = true
        errorText = nil

        let base = baseUrl
        let acc = account
        let pwd = password
        let nick = nickname

        DispatchQueue.global(qos: .userInitiated).async {
            do {
                let friend = try FriendFetcher.fetch(
                    baseUrl: base, account: acc, password: pwd,
                    nickname: nick, captcha: captcha
                )
                DispatchQueue.main.async {
                    working = false
                    onSaved(friend)
                    dismiss()
                }
            } catch {
                let fetchError = error as? FriendFetcher.FetchError
                let needsCode: Bool
                if case .needsCaptcha = fetchError { needsCode = true } else { needsCode = false }

                DispatchQueue.main.async {
                    working = false
                    errorText = (error as? LocalizedError)?.errorDescription ?? "抓取失败"
                    if needsCode {
                        needsCaptcha = true
                        captchaText = ""
                        loadCaptcha()
                    }
                }
            }
        }
    }

    private func loadCaptcha() {
        let base = baseUrl
        DispatchQueue.global(qos: .userInitiated).async {
            // 先重置会话，保证图与这次登录是同一份
            FriendFetcher.resetCaptcha(baseUrl: base)
            let image = FriendFetcher.fetchCaptcha(baseUrl: base)
            DispatchQueue.main.async {
                captchaImage = image
            }
        }
    }
}

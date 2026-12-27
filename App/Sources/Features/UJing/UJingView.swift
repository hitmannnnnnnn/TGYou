import SwiftUI

/// U净：登录、余额与洗澡/喝水/洗衣入口。
///
/// 主页只留账号和分类入口，各业务的具体内容都在自己的页面里：
/// 洗澡 → `ShowerView`，洗衣服 → `WasherOrderView`，
/// 喝水 → `WaterTakeView`。
enum UJingDestination: Hashable {
    case water, shower, washer, dryer
}

/// 首页业务入口直接显示目标页；未登录时只显示登录表单。
struct UJingServiceView: View {
    let destination: UJingDestination
    var scannedCode: String? = nil
    @State private var loggedIn = UJingStore().account().loggedIn

    var body: some View {
        Group {
            if loggedIn {
                switch destination {
                case .water: WaterTakeView(scannedCode: scannedCode)
                case .shower: ShowerView()
                case .washer: WasherOrderView(scannedCode: scannedCode)
                case .dryer: Text("功能正在完善中...")
                }
            } else {
                UJingView(loginOnly: true, onAuthenticated: { loggedIn = true })
            }
        }
        .onAppear { loggedIn = UJingStore().account().loggedIn }
    }
}

struct UJingView: View {
    @Environment(\.campusTheme) private var theme
    var loginOnly = false
    var onAuthenticated: (() -> Void)? = nil
    @State private var showDryerNotice = false
    @State private var showRecharge = false
    @State private var destination: UJingDestination? = nil
    @State private var store = UJingStore()
    @State private var account = UJingAccount()

    @State private var mobile = ""
    @State private var captcha = ""
    @State private var working = false
    @State private var message: String?
    @State private var isError = false
    @State private var countdown = 0

    @State private var balance: UJingModels.Balance?
    @State private var balanceFailure: String?
    @State private var loadingData = false

    var body: some View {
        List {
            if account.loggedIn && loginOnly && balanceFailure == nil {
                ProgressView()
            } else if account.loggedIn {
                accountSection
                categorySection
                Section {
                    Button { Task { await reloadBalance() } } label: {
                        Label("刷新余额", systemImage: "arrow.clockwise")
                    }
                    .disabled(loadingData)
                    Button(role: .destructive) {
                        store.logout()
                        account = store.account()
                        clearData()
                    } label: {
                        Label("退出登录", systemImage: "rectangle.portrait.and.arrow.right")
                    }
                }
                .listRowBackground(CampusRowBackground())
                if let balanceFailure {
                    failureSection(balanceFailure)
                }
            } else {
                loginSection
            }

            if let message {
                Section {
                    Label(
                        message,
                        systemImage: isError ? "exclamationmark.triangle" : "info.circle"
                    )
                    .font(.footnote)
                    .foregroundStyle(isError ? Color.red : Color.secondary)
                }
                .listRowBackground(CampusRowBackground())
            }
        }
        .listSectionSpacing(16)
        .campusPage()
        .navigationTitle("U净")
        .navigationBarTitleDisplayMode(.inline)
        .alert("功能正在完善中...", isPresented: $showDryerNotice) {
            Button("知道了", role: .cancel) {}
        }
        .navigationDestination(isPresented: $showRecharge) { RechargeView() }
        .navigationDestination(item: $destination) { target in
            switch target {
            case .water: WaterTakeView()
            case .shower: ShowerView()
            case .washer: WasherOrderView()
            case .dryer: Text("功能正在完善中...")
            }
        }
        .refreshable { await reloadBalance() }
        .task {
            let current = store.account()
            if current.token != account.token { clearData() }
            account = current
            if mobile.isEmpty { mobile = account.mobile }
            if account.loggedIn {
                await reloadBalance()
            }
        }
    }

    // MARK: - 登录

    /// ★ 只有 `body` 自动带 `@ViewBuilder`；这个计算属性返回两个 Section，
    ///   必须显式标注，否则报 "opaque return type ... no return statements"。
    @ViewBuilder
    private var loginSection: some View {
        Section {
            TextField("手机号", text: $mobile)
                .keyboardType(.numberPad)
                .textContentType(.telephoneNumber)
            HStack {
                TextField("短信验证码", text: $captcha)
                    .keyboardType(.numberPad)
                Button(countdown > 0 ? "\(countdown)s" : "获取验证码") {
                    sendCaptcha()
                }
                .disabled(working || countdown > 0 || mobile.count < 6)
            }
        } header: {
            Text("登录")
        }
        .listRowBackground(CampusRowBackground())

        Section {
            Button {
                login()
            } label: {
                HStack {
                    Spacer()
                    if working { ProgressView().padding(.trailing, 6) }
                    Text(working ? "登录中…" : "登录")
                        .fontWeight(.semibold)
                    Spacer()
                }
            }
            .disabled(working || mobile.count < 6 || captcha.isEmpty)
        }
        .listRowBackground(CampusRowBackground())
    }

    private func sendCaptcha() {
        guard countdown == 0 else { return }
        working = true
        message = nil
        let number = mobile.trimmingCharacters(in: .whitespaces)
        Task {
            do {
                let result = try await UJingAPI.sendCaptcha(mobile: number)
                working = false
                if result.ok {
                    isError = false
                    message = "验证码已发送"
                    startCountdown()
                } else {
                    isError = true
                    message = result.message.isEmpty ? "发送失败（code \(result.code)）" : result.message
                }
            } catch {
                working = false
                isError = true
                message = (error as? LocalizedError)?.errorDescription ?? "发送失败"
            }
        }
    }

    private func startCountdown() {
        countdown = 60
        Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { timer in
            Task { @MainActor in
                if countdown <= 1 {
                    countdown = 0
                    timer.invalidate()
                } else {
                    countdown -= 1
                }
            }
        }
    }

    private func login() {
        working = true
        message = nil
        let number = mobile.trimmingCharacters(in: .whitespaces)
        let code = captcha.trimmingCharacters(in: .whitespaces)

        Task {
            do {
                let result = try await UJingAPI.login(mobile: number, captcha: code)
                working = false
                guard result.ok, let payload = result.object else {
                    isError = true
                    message = result.message.isEmpty ? "登录失败（code \(result.code)）" : result.message
                    return
                }
                let token = (payload["token"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                guard !token.isEmpty else {
                    isError = true
                    message = "服务端没有返回 token"
                    return
                }
                store.updateAccount { account in
                    account = UJingAccount()
                    account.token = token
                    account.mobile = number
                    account.nick = (payload["nickName"] as? String) ?? ""
                    account.college = (payload["college"] as? String) ?? ""
                    account.userID = Int64(UJingAccount.positiveID(payload["userId"]) ?? 0)
                    account.serviceSubjectID =
                        UJingAccount.positiveID(payload["serviceSubjectId"])
                        ?? UJingAPI.defaultSubjectID
                    account.loginAt = Int64(Date().timeIntervalSince1970 * 1000)
                }
                clearData()
                account = store.account()

                captcha = ""
                isError = false
                message = "正在核验学校钱包…"
                await reloadBalance()
            } catch {
                working = false
                isError = true
                message = (error as? LocalizedError)?.errorDescription ?? "登录失败"
            }
        }
    }

    // MARK: - 已登录：账号

    private var accountSection: some View {
        Section {
            HStack(alignment: .center, spacing: 16) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(account.maskedMobile)
                        .font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
                        .privacySensitive()
                    HStack(spacing: 6) {
                        Text(loadingData && balance != nil ? "上次余额" : "学校小票余额")
                        if loadingData { ProgressView().controlSize(.small) }
                    }
                    .font(.caption).foregroundStyle(.secondary)
                    Text(balance?.totalText ?? "—")
                        .font(.system(size: 34, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .minimumScaleFactor(0.6)
                        .lineLimit(1)
                        .contentTransition(.numericText())
                    if let balance, balance.giftFen > 0 {
                        Text("含赠送 " + balance.giftText).font(.caption).foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 0)
                Button {
                    showRecharge = true
                } label: {
                    Text("充值")
                        .font(.headline)
                        .padding(.horizontal, 22)
                        .frame(minHeight: 44)
                        .foregroundStyle(.white)
                        .background(theme.button, in: Capsule())
                }
                .buttonStyle(.plain)
                .fixedSize()
                .disabled(loadingData || balance == nil)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 8)
        }
        .listRowBackground(CampusRowBackground())
    }

    private var categorySection: some View {
        Section {
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                categoryButton("洗澡", icon: "shower.fill", target: .shower)
                categoryButton("喝水", icon: "drop.fill", target: .water)
                categoryButton("洗衣", icon: "washer.fill", target: .washer)
                categoryButton("吹风机", icon: "wind", target: .dryer)
            }
            .listRowInsets(EdgeInsets())
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
        }
    }

    private func categoryButton(_ title: String, icon: String, target: UJingDestination) -> some View {
        Button {
            if target == .dryer { showDryerNotice = true }
            else { destination = target }
        } label: {
            Color.clear
                .frame(height: 106)
                .overlay {
                    VStack(spacing: 10) {
                        Image(systemName: icon)
                            .font(.system(size: 30))
                            .campusIcon(size: 40)
                            .opacity(target == .dryer ? 0.45 : 1)
                        Text(title)
                            .font(.headline)
                            .foregroundStyle(.primary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                }
                .campusCard(radius: 20)
                .contentShape(RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(.plain)
    }

    private func failureSection(_ line: String) -> some View {
        Section("加载失败") {
            Label(line, systemImage: "exclamationmark.triangle")
                .font(.caption2)
                .foregroundStyle(.orange)
            Button("重试") { Task { await reloadBalance() } }
                .font(.footnote)
        }
        .listRowBackground(CampusRowBackground())
    }

    // MARK: - 数据加载

    /// 主页只读余额；门店/洗浴状态由 `ShowerView` 自己读，订单在各自页面里。
    private func reloadBalance() async {
        guard !loadingData, account.loggedIn else { return }
        let token = account.token
        loadingData = true
        defer { if account.token == token { loadingData = false } }
        balanceFailure = nil
        // 余额属于学校服务主体，登录主体可能是其他业务主体。
        let subject = UJingAPI.defaultSubjectID

        let result = try? await UJingAPI.balance(token: token, subjectID: subject)
        // 丢弃退出或重新登录前发起的余额响应，不能覆盖新会话。
        guard store.account().token == token, account.token == token else { return }
        guard !Task.isCancelled else { return }
        message = nil
        let identity = UJingAccount.walletIdentity(result, mobile: account.mobile)
        let value = identity == .mismatch ? nil : result.flatMap { UJingAccount.schoolBalance($0) }
        let code = result.map { String($0.code) } ?? "网络异常"
        balance = value
        store.updateAccount { current in
            guard current.token == token else { return }
            current.balanceFen = value?.totalFen ?? -1
            current.balanceAt = value == nil ? 0 : Int64(Date().timeIntervalSince1970 * 1000)
        }
        if value != nil {
            if loginOnly { onAuthenticated?() }
        } else if identity == .mismatch {
            balanceFailure = "钱包与登录手机号不匹配，已暂停充值。请退出 U 净后重新登录。"
        } else if result?.ok == true {
            balanceFailure = "无法核实天津工业大学钱包或金额，请在 U 净官方端核对。其他服务可单独查询。"
        } else {
            balanceFailure = "学校钱包查询失败（\(code)），请刷新重试。"
        }
    }

    private func clearData() {
        loadingData = false
        balance = nil
        balanceFailure = nil
        message = nil
        isError = false
    }
}

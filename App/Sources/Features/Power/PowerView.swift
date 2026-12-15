import Charts
import SwiftUI

/// 宿舍电费：登录 → 四级选择 → 读数。
///
/// 层级 id 一律用服务端返回的 `value`，不用房间号文本 —— 上游实测，
/// 手填房间号会命中另一个 MQTT 设备，读数恒为 0。
struct PowerView: View {
    @State private var model = PowerModel()
    @State private var account: String = ""
    @State private var password: String = ""
    @State private var hourly = true
    @Environment(\.scenePhase) private var scenePhase
    @State private var paymentLaunchFailed = false

    var body: some View {
        Group {
            if model.config.ready {
                meterView
            } else if model.config.account.isEmpty {
                loginView
            } else {
                bindingView
            }
        }
        .task(id: scenePhase) { if scenePhase == .active { await model.refreshIfDue() } }
        .onReceive(Timer.publish(every: 60, on: .main, in: .common).autoconnect()) { _ in
            if scenePhase == .active { Task { await model.refreshIfDue() } }
        }
        .alert("无法打开企业微信", isPresented: $paymentLaunchFailed) {
            Button("好", role: .cancel) {}
        } message: {
            Text("请确认已安装企业微信。当前客户端可能不支持从外部打开指定网页，请通过学校官方入口缴费。")
        }
        .navigationTitle("宿舍电费")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if !model.config.account.isEmpty {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        if model.config.bound {
                            Button("重新绑定房间") { model.resetBinding() }
                        }
                        Button("退出并清除本机配置", role: .destructive) { model.signOut() }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }.disabled(model.isWorking)
                }
            }
        }
    }

    // MARK: - 登录

    private var loginView: some View {
        Form {
            Section {
                TextField("学号", text: $account)
                    .textContentType(.username)
                    .keyboardType(.asciiCapable)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                SecureField("密码", text: $password)
                    .textContentType(.password)
            } header: {
                Text("缴费平台账户")
            } footer: {
                Text("账号密码只保存在本机（Keychain 保护的密钥加密），用于换取 70 天有效的会话凭证。")
            }

            if let error = model.errorText {
                Section {
                    Label(error, systemImage: "exclamationmark.triangle")
                        .font(.footnote)
                        .foregroundStyle(.red)
                }
            }

            Section {
                Button {
                    Task { await model.login(account: account, password: password) }
                } label: {
                    HStack {
                        Spacer()
                        if model.isWorking { ProgressView().padding(.trailing, 6) }
                        Text(model.isWorking ? "登录中…" : "登录")
                            .fontWeight(.semibold)
                        Spacer()
                    }
                }
                .disabled(model.isWorking || account.isEmpty || password.isEmpty)
            }
        }
    }

    // MARK: - 四级选择

    private var bindingView: some View {
        List {
            Section("选择宿舍") {
                Text("按顺序选择校区 → 楼栋 → 楼层 → 房间，选完会自动读表。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            if let error = model.errorText {
                Section {
                    Label(error, systemImage: "exclamationmark.triangle")
                        .font(.footnote)
                        .foregroundStyle(.red)
                }
            }

            if model.isWorking {
                Section {
                    HStack {
                        ProgressView()
                        Text(workingText).font(.footnote)
                    }
                }
            }

            levelSection(
                "校区", nodes: model.campuses, selected: model.config.campusId
            ) { node in
                Task { await model.selectCampus(node) }
            }

            if !model.buildings.isEmpty {
                levelSection(
                    "楼栋", nodes: model.buildings, selected: model.config.buildingId
                ) { node in
                    Task { await model.selectBuilding(node) }
                }
            }

            if !model.floors.isEmpty {
                levelSection(
                    "楼层", nodes: model.floors, selected: model.config.floorId
                ) { node in
                    Task { await model.selectFloor(node) }
                }
            }

            if !model.rooms.isEmpty {
                levelSection(
                    "房间", nodes: model.rooms, selected: model.config.roomId
                ) { node in
                    Task { await model.selectRoom(node) }
                }
            }
        }
    }

    private var workingText: String {
        if case .working(let text) = model.phase { return text }
        return "处理中…"
    }

    private func levelSection(
        _ title: String,
        nodes: [PowerAPI.Node],
        selected: String,
        onTap: @escaping (PowerAPI.Node) -> Void
    ) -> some View {
        Section(title) {
            ForEach(nodes) { node in
                Button {
                    onTap(node)
                } label: {
                    HStack {
                        Text(node.name)
                            .foregroundStyle(.primary)
                        Spacer()
                        if node.value == selected {
                            Image(systemName: "checkmark")
                                .foregroundStyle(.tint)
                        }
                    }
                }
            }
        }
    }

    // MARK: - 读数

    private var meterView: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(model.config.battery)
                            .font(.system(size: 42, weight: .semibold, design: .rounded))
                            .monospacedDigit()
                        Text("度")
                            .font(.title3)
                            .foregroundStyle(.secondary)
                    }

                }
                .padding(.vertical, 8)
            } header: {
                Text("剩余电量")
            } footer: {
                if model.config.meterAt > 0 {
                    Text("更新于 \(formatted(model.config.meterAt))")
                }
            }

            trendSection

            Section {
                Button { launch(WeComPaymentLink.launchURL) } label: {
                    Label("电费缴纳", systemImage: "bolt.circle")
                }
                Button { launch(WeComPaymentLink.hallURL) } label: {
                    Label("打开学校缴费大厅", systemImage: "arrow.up.forward.app")
                }
            } header: {
                Text("企业微信缴费")
            } footer: {
                Text("若直达页白屏或要求登录，请先在企业微信切换到天津工业大学，再从缴费大厅选择宿舍电费。")
            }

            if let error = model.errorText {
                Section {
                    Label(error, systemImage: "exclamationmark.triangle")
                        .font(.footnote)
                        .foregroundStyle(.red)
                }
            }

            Section {
                Button {
                    Task { await model.readMeter() }
                } label: {
                    HStack {
                        if model.isWorking { ProgressView().padding(.trailing, 6) }
                        Text(model.isWorking ? "读表中…" : "刷新读数")
                    }
                }
                .disabled(model.isWorking)

            }

        }
    }

    private func launch(_ url: URL) {
        UIApplication.shared.open(url) { accepted in
            if !accepted { paymentLaunchFailed = true }
        }
    }

    @ViewBuilder
    private var trendSection: some View {
        let points = PowerTrend.hourly(model.history, deviceCode: model.config.deviceCode)
        Section {
            Picker("时间范围", selection: $hourly) {
                Text("近 24 小时").tag(true)
                Text("近 14 天").tag(false)
            }.pickerStyle(.segmented)
            if hourly {
                if points.isEmpty {
                    Text("取得两次相隔约一小时的读数后显示用电趋势。")
                        .font(.footnote).foregroundStyle(.secondary)
                } else {
                    Chart(points) { item in
                        LineMark(x: .value("时间", Date(timeIntervalSince1970: Double(item.id) / 1000)),
                                 y: .value("度/小时", item.rate),
                                 series: .value("区间", item.segment))
                            .symbol(.circle)
                    }
                    .chartXScale(domain: Date().addingTimeInterval(-86400)...Date())
                    .chartXAxis { AxisMarks(values: .automatic(desiredCount: 4)) {
                        AxisGridLine()
                        AxisValueLabel(format: .dateTime.hour().minute())
                    } }
                    .chartYScale(domain: .automatic(includesZero: true))
                    .frame(height: 170)
                    if let last = points.last {
                        LabeledContent("最近时段平均", value: "\(PowerTrend.kwhText(last.rate)) 度/小时")
                    }
                }
            } else if model.dailyUsage.isEmpty {
                Text("暂无可计算的每日用电记录。").foregroundStyle(.secondary)
            } else {
                Chart(Array(model.dailyUsage.suffix(14))) { item in
                    LineMark(x: .value("日期", Date(timeIntervalSince1970: Double(item.dayStart) / 1000)),
                             y: .value("度", item.kwh))
                        .symbol(.circle)
                }
                .chartXAxis { AxisMarks(values: .automatic(desiredCount: 4)) }
                .frame(height: 170)
            }

            if !model.dailyUsage.isEmpty {
                if let average = model.averageDaily {
                    LabeledContent("近 7 天日均", value: "\(PowerTrend.kwhText(average)) 度/天")
                }
                if let left = model.estimatedDaysLeft {
                    LabeledContent("按这个速度还能用", value: "\(PowerTrend.daysText(left)) 天")
                }
                LabeledContent(
                    "记录以来合计",
                    value: "\(PowerTrend.kwhText(PowerTrend.total(model.dailyUsage))) 度"
                )
            }
        } header: {
            Text("用电趋势")
        } footer: {
            Text("每小时尝试自动读表，后台更新由系统安排。按剩余电量变化估算，余额上涨不计入用电。")
        }
    }

    private func formatted(_ millis: Int64) -> String {
        let date = Date(timeIntervalSince1970: Double(millis) / 1000)
        let formatter = DateFormatter()
        formatter.dateFormat = "MM-dd HH:mm"
        return formatter.string(from: date)
    }
}

#Preview {
    NavigationStack { PowerView() }
}

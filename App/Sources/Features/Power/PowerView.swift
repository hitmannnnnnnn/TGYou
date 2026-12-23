import Charts
import SwiftUI

/// 宿舍电费：登录 → 四级选择 → 读数。
///
/// 层级 id 一律用服务端返回的 `value`，不用房间号文本 —— 上游实测，
/// 手填房间号会命中另一个 MQTT 设备，读数恒为 0。
struct PowerView: View {
    @Environment(\.openURL) private var openURL
    @State private var showInstructions = false
    @State private var unavailable = false
    @State private var model = PowerModel()
    @State private var account: String = ""
    @State private var password: String = ""
    @Environment(\.scenePhase) private var scenePhase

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
        .campusPage()
        .navigationTitle("宿舍电费")
        .navigationBarTitleDisplayMode(.inline)
        .alert("电费缴纳", isPresented: $showInstructions) {
            Button("取消", role: .cancel) {}
            Button("打开企业微信") {
                openURL(URL(string: "wxwork://")!) { opened in
                    if !opened { unavailable = true }
                }
            }
        } message: {
            Text("即将跳转到企业微信，请点击下方菜单“工作台”→“校园一卡通”→“电费缴纳”完成缴费。")
        }
        .alert("无法打开企业微信", isPresented: $unavailable) {
            Button("知道了", role: .cancel) {}
        } message: {
            Text("请确认已安装企业微信，再从工作台进入校园一卡通。")
        }
        .toolbar {
            if !model.config.account.isEmpty && !model.config.ready {
                ToolbarItem(placement: .topBarLeading) { paymentButton }
            }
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
                Text("电费查询账户")
            }
            .listRowBackground(CampusRowBackground())

            if let error = model.errorText {
                Section {
                    Label(error, systemImage: "exclamationmark.triangle")
                        .font(.footnote)
                        .foregroundStyle(.red)
                }
                .listRowBackground(CampusRowBackground())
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
            .listRowBackground(CampusRowBackground())
        }
    }

    // MARK: - 四级选择

    private var bindingView: some View {
        List {

            if let error = model.errorText {
                Section {
                    Label(error, systemImage: "exclamationmark.triangle")
                        .font(.footnote)
                        .foregroundStyle(.red)
                }
                .listRowBackground(CampusRowBackground())
            }

            if model.isWorking {
                Section {
                    HStack {
                        ProgressView()
                        Text(workingText).font(.footnote)
                    }
                }
                .listRowBackground(CampusRowBackground())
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
        .listRowBackground(CampusRowBackground())
    }

    // MARK: - 读数

    private var paymentButton: some View {
        Button("缴费") { showInstructions = true }
            .font(.headline)
            .buttonStyle(.bordered)
            .buttonBorderShape(.capsule)
            .accessibilityIdentifier("power.payment")
    }

    private var meterView: some View {
        List {
            Section {
                HStack(spacing: 12) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(model.config.battery)
                            .font(.system(size: 42, weight: .semibold, design: .rounded))
                            .monospacedDigit()
                        Text("度")
                            .font(.title3)
                            .foregroundStyle(.secondary)
                    }
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    Spacer(minLength: 0)
                    paymentButton.fixedSize()
                }
                .padding(.vertical, 8)
            } header: {
                Text("剩余电量")
            } footer: {
                if model.config.meterAt > 0 {
                    Text("更新于 \(formatted(model.config.meterAt))")
                }
            }
            .listRowBackground(CampusRowBackground())

            trendSection

            if let error = model.errorText {
                Section {
                    Label(error, systemImage: "exclamationmark.triangle")
                        .font(.footnote)
                        .foregroundStyle(.red)
                }
                .listRowBackground(CampusRowBackground())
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
            .listRowBackground(CampusRowBackground())

        }
    }

    @ViewBuilder
    private var trendSection: some View {
        let daily = model.dailyUsage
        let points = PowerTrend.fortnight(daily)
        let dates = points.map { Date(timeIntervalSince1970: Double($0.dayStart) / 1000) }
        let ticks = dates.count <= 4 ? dates : (0...3).map { dates[$0 * (dates.count - 1) / 3] }
        Section {
            if points.isEmpty {
                Text("近 14 天暂无用电记录").foregroundStyle(.secondary)
            } else {
                Chart(points) { item in
                    LineMark(x: .value("日期", Date(timeIntervalSince1970: Double(item.dayStart) / 1000)),
                             y: .value("度", item.kwh))
                        .symbol(.circle)
                }
                .chartXAxis {
                    AxisMarks(values: ticks) {
                        AxisGridLine()
                        AxisValueLabel(format: .dateTime.month(.defaultDigits).day())
                    }
                }
                .frame(height: 170)
            }

            LabeledContent("近 7 天日均", value: model.averageDaily.map {
                "\(PowerTrend.kwhText($0)) 度/天"
            } ?? "暂无数据")
            .monospacedDigit()
        } header: {
            Text("近 14 天用电趋势")
        }
        .listRowBackground(CampusRowBackground())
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

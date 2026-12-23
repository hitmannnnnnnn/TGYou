import SwiftUI
import VisionKit

/// 洗衣下单：扫码 → 选套餐（可加购）→ 下单 → 支付宝支付。
///
/// 洗衣机在平台上只支持支付宝支付，所以这里**没有**小票余额这条路：
/// 下单后直接取支付宝支付参数，用 alipays:// 唤起收银台，
/// 再用 lastPayStatus 轮询确认结果。
struct WasherOrderView: View {
    @Environment(DemoSession.self) private var demo: DemoSession?
    var scannedCode: String? = nil
    @State private var consumedScan = false
    @Environment(\.campusTheme) private var theme
    @Environment(AppModel.self) private var model
    @State private var cancellingID = ""
    @State private var confirmCancel = false
    @State private var expectedDeviceID: String?
    @StateObject private var state = WasherOrderState()
    @Environment(\.scenePhase) private var scenePhase
    @State private var namingID: String?
    @State private var showNaming = false
    @State private var namingText = ""

    var body: some View {
        Form {
            if !state.lastResult.isEmpty {
                Section { Label(state.lastResult, systemImage: "clock.arrow.circlepath") }
            }
            if state.orderID.isEmpty {
                Section {
                    Button { if demo != nil { state.loadSample() } else { expectedDeviceID = nil; state.showScanner = true } } label: {
                        Label(demo == nil ? "扫码洗衣服" : "模拟扫码洗衣服", systemImage: "qrcode.viewfinder").fontWeight(.semibold)
                    }.disabled(state.busy)
                    if state.busy { ProgressView(state.stepText) }
                }
                .listRowBackground(CampusRowBackground())
            }

            if state.orderID.isEmpty && !state.favorites.isEmpty {
                Section("常用洗衣机") {
                    ForEach(state.favorites) { washer in
                        Button {
                            if washer.qr.isEmpty {
                                expectedDeviceID = washer.id
                                state.showScanner = true
                            } else {
                                state.qrText = washer.qr
                                Task { await state.scan(expectedID: washer.id) }
                            }
                        } label: {
                            HStack {
                                Text(washer.displayName)
                                Spacer()
                                if washer.qr.isEmpty {
                                    Text("首次扫码").font(.footnote).foregroundStyle(.secondary)
                                }
                            }
                        }.disabled(state.busy || !state.orderID.isEmpty)
                        .swipeActions(allowsFullSwipe: false) {
                            Button("删除", role: .destructive) { state.removeFavorite(washer.id) }
                            Button("重命名") {
                                namingText = washer.displayName
                                namingID = washer.id
                                showNaming = true
                            }.tint(.green)
                        }
                    }
                }
                .listRowBackground(CampusRowBackground())
            }
            if !state.orderID.isEmpty {
                Section("当前订单") {
                    if let order = state.currentOrder {
                        Text(order.deviceText)
                        LabeledContent("状态", value: order.statusText)
                        if let end = state.endsAt {
                            LabeledContent(order.remainTime > 0 ? "剩余时间" : "预计剩余") {
                                Text(timerInterval: Date.distantPast...end, countsDown: true)
                                    .monospacedDigit().multilineTextAlignment(.trailing)
                            }
                            if !state.reminderText.isEmpty {
                                Label(state.reminderText, systemImage: "bell").font(.footnote)
                            }
                        }
                    } else {
                        Text("订单状态待刷新").foregroundStyle(.secondary)
                    }
                    if state.selected != nil {
                        Text(state.summaryText).font(.body)
                    }
                    LabeledContent("支付", value: state.paymentConfirmed ? "已确认" : "待确认")
                    Button("刷新订单状态") { Task { await state.refreshCurrentOrder() } }
                        .disabled(state.busy)
                    if state.canCancel {
                        Button("取消订单", role: .destructive) {
                            cancellingID = state.orderID
                            confirmCancel = true
                        }
                        .disabled(state.busy)
                        .alert("确定取消订单？", isPresented: $confirmCancel) {
                            Button("保留订单", role: .cancel) {}
                            Button("取消订单", role: .destructive) {
                                let id = cancellingID
                                Task { await state.cancelOrder(id) }
                            }
                        } message: { Text("如已支付，退款结果以 U净 为准。") }
                    }
                }
                .listRowBackground(CampusRowBackground())
            }

            if let device = state.device, state.orderID.isEmpty {
                Section {
                    LabeledContent("状态", value: device.availability)
                    if !device.orderEnabled {
                        Button("刷新洗衣机状态") { Task { await state.scan() } }.disabled(state.busy)
                    }
                } header: {
                    Text("识别结果")
                }
                .listRowBackground(CampusRowBackground())
            }

            if !state.programs.isEmpty && state.orderID.isEmpty {
                Section("洗衣模式") {
                    ForEach(state.programs) { program in
                        WasherModeCard(state: state, program: program)
                            .disabled(state.busy)
                            .listRowInsets(EdgeInsets(top: 5, leading: 0, bottom: 5, trailing: 0))
                            .listRowSeparator(.hidden)
                            .listRowBackground(Color.clear)
                    }
                }
            }
            if state.canPay && !state.orderID.isEmpty {
                Section {
                    Button {
                        Task { await state.openAlipay() }
                    } label: {
                        Label("支付宝支付", systemImage: "creditcard")
                            .frame(maxWidth: .infinity)
                    }
                    .disabled(state.busy)
                }
                .listRowBackground(CampusRowBackground())

            }

            Section {
                NavigationLink("最近的洗衣订单") {
                    WasherHistoryView(state: state)
                }
            }
            .listRowBackground(CampusRowBackground())

            if !state.message.isEmpty {
                Section {
                    Text(state.message)
                        .font(.footnote)
                        .foregroundStyle(state.failed ? .red : .secondary)
                }
                .listRowBackground(CampusRowBackground())
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if state.orderID.isEmpty, state.selected != nil, state.canPay {
                HStack(spacing: 16) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("合计").font(.caption).foregroundStyle(.secondary)
                        Text(state.totalText).font(.title3.bold()).monospacedDigit()
                    }
                    .layoutPriority(1)
                    Spacer(minLength: 0)
                    Button {
                        Task { await state.createOrder() }
                    } label: {
                        HStack(spacing: 6) {
                            if state.busy { ProgressView().tint(.white) }
                            Text(state.busy ? state.stepText : (demo == nil ? "立即下单" : "模拟下单"))
                                .font(.headline)
                        }
                        .padding(.horizontal, 20)
                        .frame(minWidth: 132, minHeight: 46)
                        .foregroundStyle(.white)
                        .background(theme.button, in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .disabled(state.busy || state.device?.orderEnabled != true)
                    .opacity(state.device?.orderEnabled == true ? 1 : 0.55)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(theme.surface, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                .shadow(color: .black.opacity(0.10), radius: 10, y: 3)
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
            }
        }
        .campusPage()
        .navigationTitle("洗衣下单")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            if let demo {
                state.demo = demo
                state.history = demo.washerOrders
                if state.programs.isEmpty { state.loadSample() }
                return
            }
            if !state.busy { state.bind() }
            await state.refreshCurrentOrder()
            if let scannedCode, !consumedScan, !Task.isCancelled {
                consumedScan = true
                if state.orderID.isEmpty && !state.busy {
                    state.qrText = scannedCode
                    await state.scan()
                } else {
                    state.message = "请先处理当前洗衣订单"
                }
            }
        }
        .onReceive(Timer.publish(every: 30, on: .main, in: .common).autoconnect()) { _ in
            if scenePhase == .active && !state.orderID.isEmpty {
                Task { await state.refreshCurrentOrder(invalidatePaymentLinks: false) }
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active && !state.orderID.isEmpty {
                state.waitingForPaymentReturn = false
                Task { await state.refreshCurrentOrder() }
            }
        }
        .alert("洗衣机名称", isPresented: $showNaming) {
            TextField("名称", text: $namingText)
            Button("保存") {
                if let id = namingID { state.renameFavorite(id, name: namingText) }
                namingID = nil
            }
            Button("取消", role: .cancel) { namingID = nil }
        }
        .sheet(isPresented: $state.showScanner) {
            ScannerView { code in
                state.showScanner = false
                let expected = expectedDeviceID
                state.qrText = code
                Task { await state.scan(expectedID: expected) }
            }

        }
    }
}

private struct WasherModeCard: View {
    @Environment(\.campusTheme) private var theme
    @ObservedObject var state: WasherOrderState
    let program: WasherOrder.Program
    private var selected: Bool { state.selected?.id == program.id }

    var body: some View {
        VStack(spacing: 0) {
            Button {
                guard !selected else { return }
                state.addonSelection.removeAll()
                state.selected = program
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                        .font(.title3)
                        .foregroundStyle(selected ? theme.accent : Color.secondary.opacity(0.55))
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(program.name).font(.headline)
                        if program.minutes > 0 {
                            Text("\(program.minutes) 分钟").font(.subheadline).foregroundStyle(.secondary)
                        }
                    }
                    Spacer(minLength: 0)
                    Text(program.priceText).font(.headline).monospacedDigit()
                        .foregroundStyle(selected ? theme.accent : Color.primary)
                        .layoutPriority(1)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .frame(minHeight: 60)
                .background(selected ? theme.accent.opacity(0.10) : Color.clear)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(selected ? .isSelected : [])
            if selected {
                ForEach(program.availableAddons) { feature in
                    addonRow(feature)
                }
            }
        }
        .background(theme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private func addonRow(_ feature: WasherAddons.Feature) -> some View {
        let choice = state.addonSelection[feature.key]
        let option = feature.paidOptions.first { $0.id == choice } ?? feature.paidOptions.first
        return VStack(spacing: 0) {
            Divider()
            Toggle(isOn: Binding(
                get: { state.addonSelection[feature.key] != nil },
                set: { state.addonSelection[feature.key] = $0 ? feature.paidOptions.first?.id : nil }
            )) {
                HStack {
                    Text(feature.name)
                    Spacer()
                    if let option { Text(option.priceText).monospacedDigit().foregroundStyle(.secondary) }
                }
            }
            .font(.subheadline.weight(.medium))
            .tint(theme.accent)
            .frame(minHeight: 52)
            if choice != nil, feature.paidOptions.count > 1 {
                Picker("用量", selection: Binding(
                    get: { state.addonSelection[feature.key] ?? choice ?? 0 },
                    set: { state.addonSelection[feature.key] = $0 }
                )) {
                    ForEach(feature.paidOptions) { item in
                        Text("\(item.name) · \(item.priceText)").tag(item.id)
                    }
                }.pickerStyle(.menu)
            }
        }.padding(.horizontal, 16)
    }
}

/// 洗衣下单页的状态与动作。
@MainActor
final class WasherOrderState: ObservableObject {
    var demo: DemoSession?
    func loadSample() {
        device = WasherOrder.Device(deviceID: "demo", orderEnabled: true)
        programs = [.init(id: 1, name: "快速洗", priceFen: 200, minutes: 20),
                    .init(id: 2, name: "标准洗", priceFen: 300, minutes: 35)]
        selected = programs.first
        addonSelection = [:]
    }
    @Published var qrText = ""
    @Published var device: WasherOrder.Device?
    @Published var programs: [WasherOrder.Program] = []
    @Published var selected: WasherOrder.Program?
    /// feature.key → 选中的 optionId
    @Published var addonSelection: [String: Int] = [:]

    /// 加购合计（分）
    var addonFen: Int {
        guard let program = selected else { return 0 }
        return WasherAddons.totalFen(program.availableAddons, selections: program.validSelections(addonSelection))
    }

    /// 本次预计支付（分）：套餐 + 加购
    var totalFen: Int {
        (selected?.priceFen ?? 0) + addonFen
    }

    /// 「5.00 元」
    var totalText: String {
        String(format: "%.2f 元", Double(totalFen) / 100)
    }

    /// 「超强洗 + 洗衣液 + 除菌液 · 合计 5.00 元」
    var summaryText: String {
        guard let program = selected else { return "未选择套餐" }
        let names = [program.name] + program.availableAddons.compactMap { feature -> String? in
            guard let id = addonSelection[feature.key],
                  let option = feature.options.first(where: { $0.id == id }) else { return nil }
            return feature.name
        }
        let total = String(format: "%.2f 元", Double(totalFen) / 100)
        return names.joined(separator: " + ") + " · 合计 " + total
    }
    @Published var favorites: [SavedWasher] = []
    @Published var currentOrder: UJingModels.WasherOrder?
    @Published var paymentConfirmed = false
    @Published var endsAt: Date?
    @Published var reminderText = ""
    @Published var lastResult = ""
    @Published var verifying = false
    var canPay: Bool {
        !paymentConfirmed && !verifying && endsAt == nil && currentOrder?.closed != true
            && currentOrder?.inProgress != true && currentOrder?.status != "29" && currentOrder?.status != "20"
    }
    var waitingForPaymentReturn = false
    private let savedStore = WasherSavedStore()
    private var saved = WasherSavedState()
    @Published var orderID = ""
    /// 可拉起支付宝的地址（拿到 orderInfo 时生成）
    @Published var alipayURL: URL?
    /// 支付宝候选地址（不同版本收银台接受的编码形态不同，逐个试）
    @Published var alipayTargets: [URL] = []
    /// 支付参数原文（仅用于支付失败时反馈，不主动显示）
    @Published var payRaw = ""
    /// 轮换尝试的下一个候选下标
    @Published var attempt = 0
    /// 最近的洗衣订单（从 U净 主页搬过来）
    @Published var history: [UJingModels.WasherOrder] = []
    /// 这一单可用的支付渠道（服务端给不出就退回已知候选）
    @Published var channels: [WasherOrder.PayChannel] = []
    @Published var copiedPay = false
    @Published var busy = false
    @Published var stepText = ""
    @Published var message = ""
    @Published var failed = false
    @Published var showScanner = false
    @Published var account: UJingAccount?

    private let store = UJingStore()

    /// 拉最近洗衣订单
    func loadHistory() async {
        if let demo { history = demo.washerOrders; return }
        guard let account, account.loggedIn else { return }
        if let result = try? await UJingAPI.washerHistory(token: account.token) {
            history = UJingModels.washerOrders(result)
        }
    }

    func bind() {
        account = store.account()
        guard let account else { return }
        saved = savedStore.load(account: account)
        favorites = saved.favorites
        if let draft = saved.draft {
            orderID = draft.orderID
            qrText = draft.qr
            device = draft.device
            selected = draft.program
            addonSelection = draft.addons
        }
    }

    private func save() {
        guard demo == nil else { return }
        guard let account else { return }
        saved.favorites = favorites
        if !savedStore.save(saved, account: account) {
            message = "本机洗衣记录保存失败，请勿重复下单。"
            failed = true
        }
    }
    func syncFavorite(_ order: UJingModels.WasherOrder) -> String {
        guard demo == nil else { return "演示订单不保存到真实设备列表" }
        guard let account, account.loggedIn else { return "请先登录 U净" }
        var updated = saved
        updated.favorites = favorites
        guard let washer = updated.syncFavorite(from: order) else { return "订单缺少设备信息，请扫码添加。" }
        guard savedStore.save(updated, account: account) else { return "未能保存常用洗衣机，请重试。" }
        saved = updated
        favorites = updated.favorites
        return "已同步到常用洗衣机：\(washer.displayName)"
    }

    func renameFavorite(_ id: String, name: String) {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, let index = favorites.firstIndex(where: { $0.id == id }) else { return }
        favorites[index].customName = name
        save()
    }
    func removeFavorite(_ id: String) {
        favorites.removeAll { $0.id == id }
        save()
    }
    func openHistoryOrder(_ order: UJingModels.WasherOrder) -> Bool {
        guard !busy, orderID.isEmpty || orderID == String(order.id) else {
            message = "请先查看或完成当前订单。"
            return false
        }
        guard !order.closed else { return false }
        if orderID == String(order.id) { return true }
        lastResult = ""
        orderID = String(order.id)
        currentOrder = order
        device = nil
        selected = nil
        programs = []
        addonSelection = [:]
        channels = []
        alipayURL = nil
        alipayTargets = []
        paymentConfirmed = false
        saved.draft = WasherDraft(orderID: orderID, qr: "", device: nil, program: nil, addons: [:])
        save()
        return true
    }
    func finishOrder() {
        WasherReminder.cancel()
        endsAt = nil
        reminderText = ""
        verifying = false
        waitingForPaymentReturn = false
        device = nil
        qrText = ""
        addonSelection = [:]
        message = ""
        payRaw = ""
        orderID = ""
        currentOrder = nil
        paymentConfirmed = false
        saved.draft = nil
        selected = nil
        programs = []
        channels = []
        alipayURL = nil
        alipayTargets = []
        save()
    }
    func refreshCurrentOrder(invalidatePaymentLinks: Bool = true) async {
        guard demo == nil else { return }
        guard let account, account.loggedIn, !busy else { return }
        busy = true
        failed = false
        stepText = "刷新订单…"
        defer { busy = false; stepText = "" }
        do {
            let result = try? await UJingAPI.washerHistory(token: account.token)
            let records = result.flatMap { WasherProgress.list($0) }
            if let records { history = records }
            var live: [UJingModels.WasherOrder]?
            if !orderID.isEmpty, let response = try? await UJingAPI.washerDetail(token: account.token, orderID: orderID),
               let detail = WasherProgress.list(response, single: true)?.first,
               String(detail.id) == orderID, !detail.status.isEmpty {
                live = [detail]
            } else {
                let response = try? await UJingAPI.washerRunning(token: account.token)
                live = response.flatMap { WasherProgress.list($0, single: true) }
            }
            if orderID.isEmpty {
                if records == nil {
                    failed = true
                    message = result.map { "历史订单查询失败（code \($0.code)）：\($0.message)" } ?? "历史订单请求失败"
                }
                let candidates = (live ?? records ?? []).filter { !$0.closed && ($0.inProgress || $0.remainTime > 0) }
                guard candidates.count == 1, let first = candidates.first else { return }
                orderID = String(first.id)
                saved.draft = WasherDraft(orderID: orderID, qr: "", device: nil, program: nil, addons: [:])
                save()
            }
            switch WasherProgress.resolve(id: orderID, history: records, running: live) {
            case .closed(let order):
                updateName(order)
                await releaseMachine(order.finished && !order.cancelled ? "已完成" : order.statusText)
                return
            case .missing:
                await releaseMachine("暂无进行中的订单")
                return
            case .uncertain:
                verifying = true
                throw UJingAPIErrorForWasher.message("暂时无法核实当前订单，请刷新重试")
            case .active(let order):
                verifying = false
                currentOrder = order
                updateName(order)
                let end = WasherProgress.deadline(order, now: Date(), previous: saved.draft?.deadline,
                                                  lastSeconds: saved.draft?.lastSeconds)
                if saved.draft?.deadline != end || saved.draft?.lastSeconds != order.remainTime {
                    saved.draft?.deadline = end
                    saved.draft?.lastSeconds = order.remainTime
                    save()
                }
                if let end {
                    if endsAt != end || reminderText.isEmpty {
                        endsAt = end
                        reminderText = await WasherReminder.schedule(end: end, token: account.token)
                    }
                } else {
                    endsAt = nil
                    reminderText = ""
                    WasherReminder.cancel()
                }
            }
            if invalidatePaymentLinks || endsAt != nil { alipayURL = nil; alipayTargets = [] }
            if paymentConfirmed && !invalidatePaymentLinks { message = ""; return }
            let status = try await UJingAPI.lastPayStatus(token: account.token, orderID: orderID)
            guard status.ok, status.object?["status"] != nil else {
                throw UJingAPIErrorForWasher.message("支付状态查询失败（code \(status.code)）：\(status.message)")
            }
            paymentConfirmed = WasherOrder.paidFromStatus(status)
            if paymentConfirmed { alipayURL = nil; alipayTargets = []; message = "" }
            else if invalidatePaymentLinks { message = "尚未确认支付" }
        } catch {
            if !orderID.isEmpty { verifying = true }
            message = error.localizedDescription
            failed = true
        }
    }

    private func updateName(_ order: UJingModels.WasherOrder) {
        guard let device = saved.draft?.device, !order.deviceText.isEmpty,
              let index = favorites.firstIndex(where: { $0.id == device.deviceID }),
              favorites[index].name != order.deviceText else { return }
        favorites[index].name = order.deviceText
        save()
    }

    private func releaseMachine(_ result: String) async {
        let qr = saved.draft?.qr ?? ""
        finishOrder()
        if !qr.isEmpty {
            qrText = qr
            busy = false
            await scan()
        }
        lastResult = result
    }

    var canCancel: Bool {
        !orderID.isEmpty && !verifying && endsAt == nil && currentOrder?.closed != true
            && currentOrder?.inProgress != true && (currentOrder?.remainTime ?? 0) <= 0
    }

    func cancelOrder(_ id: String) async {
        guard !busy, canCancel, id == orderID, let account, account.loggedIn else { return }
        busy = true
        stepText = "取消订单…"
        failed = false
        waitingForPaymentReturn = false
        alipayURL = nil
        alipayTargets = []
        defer { busy = false; stepText = "" }
        do {
            let result = try await UJingAPI.washerCancel(token: account.token, orderID: id)
            guard orderID == id else { return }
            guard result.ok else {
                failed = true
                message = "取消失败（code \(result.code)）\(result.message)"
                return
            }
            await releaseMachine("已取消")
            await loadHistory()
        } catch {
            verifying = true
            failed = true
            message = "取消结果未确认，请刷新订单状态"
        }
    }

    func openAlipay() async {
        guard demo == nil else { return }
        guard !busy, canPay, !orderID.isEmpty else { return }
        let id = orderID
        if alipayTargets.isEmpty {
            await refreshCurrentOrder()
            guard orderID == id, canPay, !failed else { return }
            await loadChannels()
            guard let channel = channels.first else { return }
            await prepareAlipay(channel: channel)
        }
        guard id == orderID, canPay, !alipayTargets.isEmpty else { return }
        waitingForPaymentReturn = true
        AlipayLauncher.openRotating(alipayTargets, attempt: &attempt) { [weak self] _, _, ok in
            guard let self, self.orderID == id else { return }
            self.waitingForPaymentReturn = ok
            self.failed = !ok
            self.message = ok ? "" : "无法打开支付宝，请检查是否已安装"
        }
    }

    func scan(expectedID: String? = nil) async {
        if demo != nil { loadSample(); return }
        guard !busy, orderID.isEmpty else { return }
        guard let account, account.loggedIn else {
            message = "请先登录 U净"
            failed = true
            return
        }
        let qr = qrText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !qr.isEmpty else { return }

        busy = true
        failed = false
        orderID = ""
        currentOrder = nil
        paymentConfirmed = false
        channels = []
        alipayURL = nil
        alipayTargets = []
        attempt = 0
        payRaw = ""
        programs = []
        selected = nil
        device = nil
        lastResult = ""
        stepText = "识别设备…"
        defer { busy = false; stepText = "" }

        do {
            let result = try await UJingAPI.washerScan(token: account.token, qrCode: qr)
            guard let parsed = WasherOrder.device(result) else {
                message = "设备识别失败（code \(result.code)）：\(result.message.isEmpty ? "未返回可用设备" : result.message)"
                failed = true
                return
            }
            if let expectedID, parsed.deviceID != expectedID {
                message = "扫码设备与常用洗衣机不符，请核对机号后重试。"
                failed = true
                qrText = ""
                return
            }
            device = parsed
            // 与历史订单字段兼容；扫码未返回名称时使用本机别名，不把设备标识展示为名称。
            let payload = result.object?["result"] as? [String: Any] ?? [:]
            let parts = [payload["storeName"] as? String ?? "", payload["deviceNo"] as? String ?? ""].filter { !$0.isEmpty }
            let name = parts.isEmpty ? SavedWasher.nextLocalName(in: favorites) : parts.joined(separator: " · ")
            if !parsed.deviceID.isEmpty {
                let favorite = SavedWasher(id: parsed.deviceID, qr: qr, name: name)
                if let index = favorites.firstIndex(where: { $0.id == favorite.id }) {
                    favorites[index].qr = qr
                    if parts.count == 2 { favorites[index].name = name }
                } else { favorites.append(favorite) }
                save()
            }
            guard parsed.orderEnabled else {
                message = ""
                failed = true
                return
            }
            stepText = "读取套餐…"
            let programResult = try await UJingAPI.washerPrograms(
                token: account.token, deviceID: parsed.deviceID
            )
            programs = WasherOrder.programs(programResult)
            selected = programs.first
            addonSelection = [:]
            // 扫码响应可能没给门店，套餐响应里可能有
            if device?.storeID.isEmpty == true {
                let fromPrograms = WasherOrder.storeID(programResult)
                if !fromPrograms.isEmpty {
                    device = WasherOrder.Device(
                        deviceID: parsed.deviceID,
                        deviceTypeID: parsed.deviceTypeID,
                        storeID: fromPrograms,
                        orderEnabled: parsed.orderEnabled,
                        reason: parsed.reason
                    )
                }
            }
            message = programs.isEmpty ? "这台设备没有可用套餐" : ""
            failed = programs.isEmpty
        } catch {
            message = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            failed = true
        }
    }

    func createOrder() async {
        if let demo {
            guard let selected, demo.balance * 100 >= totalFen else { message = "模拟余额不足"; return }
            demo.balance -= totalFen / 100
            let item = UJingModels.WasherOrder(id: Int64(demo.washerOrders.count + 1), deviceTypeName: "示例洗衣机",
                deviceNo: "01", storeName: "模拟洗衣房", createAt: Date().ISO8601Format(), status: "50",
                statusRemark: "模拟完成", payFlag: 1, remainTime: 0, workMinutes: selected.minutes)
            demo.washerOrders.insert(item, at: 0)
            history = demo.washerOrders
            lastResult = selected.name + " · 模拟完成，未启动设备"
            programs = []
            self.selected = nil
            device = nil
            return
        }
        guard !busy, canPay, orderID.isEmpty, let account, let device, device.orderEnabled, let selected, programs.contains(selected) else { return }
        busy = true
        failed = false
        lastResult = ""
        stepText = "下单…"
        defer { busy = false; stepText = "" }

        guard !device.storeID.isEmpty else {
            message = """
            这台机器没有返回门店信息，平台不会接受下单。
            请从洗衣房列表进入（而不是扫码）后重试，或稍后再扫一次。
            """
            failed = true
            return
        }

        do {
            let choices = selected.validSelections(addonSelection)
            let payload = WasherOrder.createPayload(device: device, program: selected, selections: choices)
            let result = try await UJingAPI.washerCreateOrder(
                token: account.token, body: payload
            )
            guard result.ok || result.code == 1703 else {
                message = "下单失败（code \(result.code)）：\(result.message)"
                if result.code == 1729, await UJingAPI.refreshWasherVersion() {
                    message = "下单失败（1729），已更新 U净 版本参数，请核对订单后重新下单"
                }
                failed = true
                return
            }
            let id = WasherOrder.orderID(result)
            guard !id.isEmpty else {
                message = "服务端未返回可用订单号（code \(result.code)）：\(result.message)"
                failed = true
                return
            }
            orderID = id
            // 已存在订单不能冒用本次所选机器和套餐，按订单号恢复服务端信息。
            saved.draft = WasherDraft(orderID: id, qr: result.ok ? qrText : "",
                                     device: result.ok ? device : nil,
                                     program: result.ok ? selected : nil,
                                     addons: result.ok ? choices : [:])
            if !result.ok {
                self.device = nil
                self.selected = nil
                addonSelection = [:]
                programs = []
            }
            save()
            if !result.ok {
                busy = false
                await refreshCurrentOrder()
                return
            }
            await loadHistory()
            currentOrder = history.first { String($0.id) == id }
            if let order = currentOrder, order.closed || order.remainTime > 0 || order.inProgress || order.status == "20" || order.status == "29" {
                busy = false
                await refreshCurrentOrder()
                return
            }
            message = "已下单（\(id)），正在获取支付信息…"
        } catch {
            message = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            failed = true
            return
        }
        // 洗衣机只走支付宝：下单成功后先问可用渠道，再按第一个渠道取参数
        await loadChannels()
        if let first = channels.first {
            await prepareAlipay(channel: first)
        }
    }

    /// 下拉：这一单可用哪些支付渠道
    func loadChannels() async {
        guard let account, !orderID.isEmpty else { return }
        busy = true
        stepText = "读取支付渠道…"
        defer { busy = false; stepText = "" }
        do {
            let result = try await UJingAPI.payMethods(
                token: account.token, orderID: orderID,
                subjectID: account.serviceSubjectID, deviceID: device?.deviceID ?? ""
            )
            channels = result.ok ? WasherOrder.alipayChannels(WasherOrder.payChannels(result)) : []
            if channels.isEmpty {
                message = "支付渠道不可用（code \(result.code)）：\(result.message.isEmpty ? "未返回可用支付宝渠道" : result.message)"
                failed = true
            }
        } catch {
            channels = []
            message = "支付渠道查询失败：\(error.localizedDescription)"
            failed = true
        }
    }

    /// 下单后直接取支付宝支付参数（洗衣机只走支付宝，没有小票余额这条路）
    func prepareAlipay(channel: WasherOrder.PayChannel) async {
        guard let account, !orderID.isEmpty, WasherOrder.alipayChannels([channel]).count == 1 else { return }
        busy = true
        failed = false
        stepText = "获取支付信息…"
        alipayURL = nil
        alipayTargets = []
        attempt = 0
        defer { busy = false; stepText = "" }

        do {
            let result = try await UJingAPI.washerPayArguments(
                token: account.token, orderID: orderID, channel: channel.channel, branchType: channel.branchType
            )
            payRaw = WasherOrder.describe(result)
            switch WasherOrder.payOutcome(result) {
            case .paid:
                // skipPay/jumpToQuery 只是查询提示，不能据此宣称支付成功。
                let status = try await UJingAPI.lastPayStatus(token: account.token, orderID: orderID)
                if WasherOrder.paidFromStatus(status) {
                    message = ""
                    paymentConfirmed = true
                    busy = false
                    await refreshCurrentOrder()
                    failed = false
                } else {
                    message = "尚未确认支付（code \(status.code)）：\(status.message)"
                    failed = true
                }
                alipayURL = nil
            case .needsAlipay(let orderInfo, let url):
                let candidates = AlipayLauncher.targets(orderInfo: orderInfo, url: url)
                if let target = candidates.first {
                    alipayTargets = candidates
                    alipayURL = target
                    message = "订单已创建，点「支付宝支付」完成付款。"
                    failed = false
                } else {
                    message = "订单已创建，但支付参数里没有可用的唤起信息。"
                    failed = true
                }
            case .failed(let code, let text):
                message = text.isEmpty ? "取支付参数失败（\(code)）" : "取支付参数失败（\(code)）：\(text)"
                failed = true
            }
        } catch {
            message = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            failed = true
        }
    }


}

private enum UJingAPIErrorForWasher: LocalizedError {
    case message(String)
    var errorDescription: String? { if case .message(let text) = self { return text }; return nil }
}

private struct WasherHistoryView: View {
    @ObservedObject var state: WasherOrderState
    @Environment(\.dismiss) private var dismiss
    @State private var feedback: String?

    var body: some View {
        List(state.history) { order in
            let canOpen = !order.closed && (state.orderID.isEmpty || state.orderID == String(order.id))
            let canSync = order.canSyncFavorite
            VStack(alignment: .leading, spacing: 6) {
                if canOpen {
                    Button {
                        if state.openHistoryOrder(order) {
                            dismiss()
                            Task { await state.refreshCurrentOrder() }
                        }
                    } label: {
                        HStack {
                            summary(order)
                            Image(systemName: "chevron.right").font(.footnote).foregroundStyle(.tertiary)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                if canSync {
                    Button {
                        feedback = state.syncFavorite(order)
                    } label: {
                        VStack(alignment: .leading, spacing: 6) {
                            if !canOpen { summary(order) }
                            Label("同步到常用洗衣机", systemImage: "star")
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(.tint)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                } else if !canOpen {
                    summary(order)
                }
            }
            .disabled(state.busy)
            .listRowBackground(CampusRowBackground())
        }
        .campusPage()
        .navigationTitle("洗衣订单")
        .alert("常用洗衣机", isPresented: Binding(
            get: { feedback != nil }, set: { if !$0 { feedback = nil } }
        )) {
            Button("好", role: .cancel) {}
        } message: {
            Text(feedback ?? "")
        }
    }

    private func summary(_ order: UJingModels.WasherOrder) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(order.deviceText).font(.headline).foregroundStyle(.primary)
            HStack {
                Text(order.statusText)
                Spacer()
                Text(order.createAtText).monospacedDigit()
            }
            .font(.subheadline)
            .foregroundStyle(.secondary)
        }
        .padding(.vertical, 3)
    }
}

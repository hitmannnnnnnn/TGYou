import SwiftUI

struct WaterTakeView: View {
    var scannedCode: String? = nil
    @State private var consumedScan = false
    @Environment(AppModel.self) private var model

    @StateObject private var state = WaterTakeState()

    var body: some View {
        Form {
            Section {
                LabeledContent("余额") {
                    Text(state.account?.balanceText ?? "—")
                        .font(.title.bold().monospacedDigit()).foregroundStyle(.primary)
                }
                Button { state.showScanner = true } label: {
                    Label("扫码取水", systemImage: "qrcode.viewfinder").fontWeight(.semibold)
                }.disabled(state.busy)
                if state.busy { ProgressView(state.stepText) }
                if !state.statusText.isEmpty {
                    Text(state.statusText).font(.footnote)
                        .foregroundStyle(state.failed ? Color.red : Color.secondary)
                }
                if !state.orderID.isEmpty {
                    LabeledContent("订单号", value: state.orderID).font(.caption)
                }
            }
            .listRowBackground(CampusRowBackground())
            if !state.devices.isEmpty {
                Section("常用饮水机") {
                    ForEach(state.devices) { item in
                        Button { state.select(item) } label: {
                            HStack {
                                Label(item.name, systemImage: "drop.fill")
                                Spacer()
                                if item.id == state.deviceCode { Image(systemName: "checkmark") }
                            }
                        }
                        .swipeActions { Button("删除", role: .destructive) { state.remove(item) } }
                    }
                }.disabled(state.busy)
            }
            if !state.deviceCode.isEmpty {
                Section {
                    Button("取水") { state.confirmTake = true }
                        .frame(maxWidth: .infinity).fontWeight(.semibold).disabled(state.busy)
                        .confirmationDialog(
                            "确定下单取水？",
                            isPresented: $state.confirmTake,
                            titleVisibility: .visible
                        ) {
                            Button("下单取水（按机器计费）") {
                                Task { await state.takeWater(model: model) }
                            }
                            Button("取消", role: .cancel) {}
                        } message: {
                            Text("\(state.deviceLabel) · 将从 U净 余额扣费，请确认已放好水杯。")
                        }
                }
                .listRowBackground(CampusRowBackground())
            }
            Section {
                NavigationLink("最近的饮水订单") {
                    WaterHistoryView(state: state)
                }
            }
            .listRowBackground(CampusRowBackground())
        }
        .refreshable { await state.reload() }
        .campusPage()
        .navigationTitle("取水")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $state.showScanner) {
            ScannerView { code in
                state.showScanner = false
                Task { await state.handleScan(code) }
            }
        }
        .task {
            state.bind(model: model)
            if let scannedCode, !consumedScan {
                consumedScan = true
                await state.handleScan(scannedCode)
            }
            await state.reload()
        }

    }
}

private struct WaterHistoryView: View {
    @ObservedObject var state: WaterTakeState
    @State private var adding: Int64?
    @State private var feedback: String?
    var body: some View {
        List {
            if !state.historyError.isEmpty { Text(state.historyError).foregroundStyle(.red) }
            else if state.orders.isEmpty { Text("暂无饮水订单").foregroundStyle(.secondary) }
            ForEach(state.orders) { order in
                let saved = state.devices.contains { $0.id == order.deviceCode }
                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(order.storeName.isEmpty ? "饮水机" : order.storeName).font(.headline)
                        Spacer()
                        Text(order.priceText).monospacedDigit().fixedSize()
                    }
                    Text("\(order.createAtText) · \(order.payModeName)")
                        .font(.subheadline).foregroundStyle(.secondary)
                    Button {
                        adding = order.id
                        Task {
                            defer { adding = nil }
                            feedback = await state.saveFromOrder(order)
                        }
                    } label: {
                        if adding == order.id {
                            ProgressView("正在查询设备…")
                        } else {
                            Label(saved ? "已添加常用" : "添加常用饮水机",
                                  systemImage: saved ? "checkmark.circle.fill" : "plus.circle")
                        }
                    }
                    .font(.subheadline.weight(.medium))
                    .buttonStyle(.borderless)
                    .disabled(saved || adding != nil || state.busy)
                }
                .padding(.vertical, 4)
            }
        }.campusPage().navigationTitle("饮水订单").refreshable { await state.refreshOrders() }
        .alert("常用饮水机", isPresented: Binding(
            get: { feedback != nil }, set: { if !$0 { feedback = nil } }
        )) {
            Button("好", role: .cancel) {}
        } message: { Text(feedback ?? "") }
    }
}

struct SavedDispenser: Codable, Identifiable {
    var id: String
    var name: String
    var pendingOrder: String?

    mutating func resolve(_ orders: [UJingModels.WaterOrder]) {
        guard let order = orders.first(where: { String($0.id) == pendingOrder || $0.deviceCode == id }),
              !order.storeName.isEmpty else { return }
        name = order.storeName
        pendingOrder = nil
    }
}

@MainActor
final class WaterTakeState: ObservableObject {
    @Published var deviceCode: String = ""
    @Published var deviceLabel: String = ""
    @Published var showScanner = false
    /// 最近的饮水订单（从 U净 主页搬过来）
    @Published var orders: [UJingModels.WaterOrder] = []
    @Published var busy = false
    @Published var stepText = ""
    @Published var statusText = ""
    @Published var failed = false
    @Published var orderID = ""
    @Published var confirmTake = false
    @Published var account: UJingAccount?

    private var store = UJingStore()
    private var model: AppModel?
    /// 上次切主体成功的会话（同设备 5 分钟内可复用，省一次校验）
    private var cachedSession: UJingModels.WaterSession?
    private var cachedAt = Date.distantPast
    private let runner = WaterOrderRunner()

    @Published var devices: [SavedDispenser] = []
    @Published var historyError = ""
    private var deviceFile: URL? {
        guard let account, account.loggedIn else { return nil }
        let file = WasherSavedStore().file(account: account)
        return file.deletingLastPathComponent().appendingPathComponent("water-" + file.lastPathComponent)
    }
    private func persist() {
        if let file = deviceFile, !JsonFileStore.write(devices, to: file) {
            failed = true
            statusText = "常用饮水机保存失败"
        }
    }
    func saveFromOrder(_ order: UJingModels.WaterOrder) async -> String {
        guard !busy, let account, account.loggedIn, let file = deviceFile,
              store.account().token == account.token else { return "请确认当前登录账号后重试。" }
        var code = order.deviceCode
        var name = order.storeName.trimmingCharacters(in: .whitespacesAndNewlines)
        if code.isEmpty {
            guard let result = try? await UJingAPI.waterOrderDetail(token: account.token, orderID: String(order.id)),
                  result.ok, let data = result.object else { return "订单详情读取失败，请稍后重试。" }
            guard let found = UJingModels.dispenserCode(data) else {
                return "该订单未提供设备码，请到饮水机旁扫码添加。"
            }
            code = found
            if name.isEmpty { name = (data["storeName"] as? String) ?? "" }
        }
        guard !Task.isCancelled, !busy, self.account?.token == account.token,
              store.account().token == account.token, deviceFile == file,
              let index = orders.firstIndex(where: { $0.id == order.id }) else {
            return "账号或订单已变更，请刷新后重试。"
        }
        if devices.contains(where: { $0.id == code }) {
            orders[index].deviceCode = code
            return "这台饮水机已在常用列表中。"
        }
        if name.isEmpty { name = "饮水机（尾号 " + String(code.suffix(4)) + "）" }
        let updated = [SavedDispenser(id: code, name: name)] + devices
        guard JsonFileStore.write(updated, to: file) else { return "保存失败，请稍后重试。" }
        devices = updated
        orders[index].deviceCode = code
        return "已添加「" + name + "」，可在取水页的常用饮水机中选择。"
    }

    func select(_ item: SavedDispenser) {
        guard !busy else { return }
        cachedSession = nil
        deviceCode = item.id
        deviceLabel = item.name
        orderID = ""
        statusText = ""
        failed = false
    }
    func remove(_ item: SavedDispenser) {
        devices.removeAll { $0.id == item.id }
        if deviceCode == item.id { deviceCode = ""; cachedSession = nil }
        persist()
    }

    func handleScan(_ raw: String) async {
        guard !busy, let account, account.loggedIn else { return }
        deviceCode = ""
        orderID = ""
        cachedSession = nil
        statusText = ""
        busy = true
        stepText = "识别饮水机…"
        defer { busy = false; stepText = "" }
        do {
            let code = try WaterQRCode.parse(raw).get().deviceCode
            let result = try await UJingAPI.waterChangeSubject(token: account.token, deviceCode: code)
            guard var session = UJingModels.waterSession(result),
                  session.deviceCode.isEmpty || session.deviceCode == code else {
                failed = true
                statusText = "识别失败（\(result.code)）\(result.message)"
                return
            }
            session.deviceCode = code
            if session.subjectID == "0" { session.subjectID = String(account.serviceSubjectID) }
            cachedSession = session
            cachedAt = Date()
            var number = 1
            while devices.contains(where: { $0.name == "饮水机 \(number)" }) { number += 1 }
            var item = devices.first { $0.id == code } ?? SavedDispenser(id: code, name: "饮水机 \(number)")
            if let name = result.object?["storeName"] as? String, !name.isEmpty { item.name = name }
            item.resolve(orders)
            // 历史列表只给门店名时，通过订单详情反查设备，绝不按列表位置猜名称。
            if item.name == "饮水机 \(number)" {
                if orders.isEmpty { await refreshOrders() }
                for order in orders.prefix(5) where !order.storeName.isEmpty {
                    guard let detail = try? await UJingAPI.waterOrderDetail(
                        token: account.token, orderID: String(order.id)
                    ), detail.ok, let data = detail.object else { break }
                    guard let identifier = data["deviceId"] ?? data["cd"] else { break }
                    if String(describing: identifier) == code {
                        item.name = order.storeName
                        break
                    }
                }
            }
            devices.removeAll { $0.id == code }
            devices.insert(item, at: 0)
            deviceCode = code
            deviceLabel = item.name
            failed = false
            persist()
        } catch {
            failed = true
            statusText = error.localizedDescription
        }
    }

    func bind(model: AppModel) {
        self.model = model
        account = store.account()
        if let file = deviceFile {
            devices = JsonFileStore.read([SavedDispenser].self, from: file) ?? []
        }
    }

    func refreshOrders() async {
        guard let account, account.loggedIn else { return }
        do {
            let result = try await UJingAPI.waterOrderList(token: account.token)
            guard self.account?.token == account.token, store.account().token == account.token else { return }
            let parsed = UJingModels.waterOrders(result)
            guard result.ok, parsed.count == result.array?.count else {
                historyError = "饮水订单读取失败（\(result.code)）\(result.message)"
                return
            }
            historyError = ""
            orders = parsed
            for i in devices.indices { devices[i].resolve(parsed) }
            if let item = devices.first(where: { $0.id == deviceCode }) { deviceLabel = item.name }
            persist()
        } catch { historyError = error.localizedDescription }
    }

    private func refreshBalance() async {
        guard let account, account.loggedIn else { return }
        self.account?.balanceFen = -1
        guard let response = try? await UJingAPI.balance(token: account.token),
              UJingAccount.walletIdentity(response, mobile: account.mobile) != .mismatch,
              let balance = UJingAccount.schoolBalance(response), store.account().token == account.token else { return }
        self.account?.balanceFen = balance.totalFen
        store.updateAccount { value in
            guard value.token == account.token else { return }
            value.balanceFen = balance.totalFen
            value.balanceAt = Int64(Date().timeIntervalSince1970 * 1000)
        }
    }

    func reload() async {
        guard !busy, let account, account.loggedIn else { return }
        await refreshOrders()
        await refreshBalance()
    }

    func takeWater(model: AppModel) async {
        guard let account, account.loggedIn else {
            statusText = "请先登录 U净"
            failed = true
            return
        }
        let code = deviceCode.trimmingCharacters(in: .whitespaces)
        guard !busy, !code.isEmpty else { return }

        busy = true
        failed = false
        orderID = ""
        statusText = ""

        // 同设备 5 分钟内复用会话，省一次切主体（上游同款优化）
        let reuse = cachedSession.flatMap {
            WaterOrderRunner.reusable($0, deviceCode: code, at: cachedAt)
        }

        do {
            stepText = reuse == nil ? "正在校验设备…" : "正在下单…"
            let start = try await runner.start(
                token: account.token, deviceCode: code,
                subjectID: account.serviceSubjectID, cached: reuse
            )
            cachedSession = start.session
            if !start.reused { cachedAt = Date() }
            orderID = start.orderID
            if let index = devices.firstIndex(where: { $0.id == code }) {
                devices[index].pendingOrder = start.orderID
                persist()
            }
            stepText = ""
            statusText = start.session.forceSmartCard
                ? "已受理 · 这台是一卡通模式，请在机器上刷卡出水"
                : "已受理 · 取水已启动，请直接接水"

            // 轮询确认（失败不影响「已下单」这个事实，只影响提示）
            stepText = "正在确认状态…"
            let final = try await runner.poll(
                token: account.token, orderID: start.orderID,
                onUpdate: { [weak self] state in
                    self?.statusText = Self.describe(state)
                }
            )
            statusText = Self.describe(final)
            failed = (final.phase == .timeout || final.phase == .cancelled)
            stepText = ""
        } catch {
            failed = true
            stepText = ""
            statusText = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            // 下单失败就丢掉会话缓存，下次老老实实重新校验
            cachedSession = nil
        }
        if !orderID.isEmpty {
            stepText = "更新余额…"
            await refreshOrders()
            await refreshBalance()
        }
        busy = false
    }

    static func describe(_ state: UJingModels.WaterOrderState) -> String {
        switch state.phase {
        case .finished: return "取水完成"
        case .timeout: return "取水超时（可能没出水，余额会按平台规则处理）"
        case .cancelled: return "订单已取消"
        case .running: return "取水中…"
        case .unknown: return state.message.isEmpty ? "已受理，等待状态" : state.message
        }
    }
}

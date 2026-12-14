import SwiftUI

struct WaterTakeView: View {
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
                }
            }
            Section {
                DisclosureGroup("取水码") {
                    LabeledContent("当前取水码", value: state.fixCode.displayCode)
                    TextField("新的取水码", text: $state.newCode).autocorrectionDisabled()
                    Button("保存取水码") {
                        Task { await state.saveFixCode(subjectID: state.account?.serviceSubjectID ?? 0) }
                    }.disabled(state.busy || state.newCode.trimmingCharacters(in: .whitespaces).isEmpty)
                }
                NavigationLink("最近的饮水订单") {
                    WaterHistoryView(state: state)
                }
            }
        }
        .refreshable { await state.reload() }
        .navigationTitle("取水")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $state.showScanner) {
            ScannerView { code in
                state.showScanner = false
                Task { await state.handleScan(code) }
            }
        }
        .task { state.bind(model: model); await state.reload() }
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
}

private struct WaterHistoryView: View {
    @ObservedObject var state: WaterTakeState
    var body: some View {
        List {
            if !state.historyError.isEmpty { Text(state.historyError).foregroundStyle(.red) }
            else if state.orders.isEmpty { Text("暂无饮水订单").foregroundStyle(.secondary) }
            ForEach(state.orders) { order in
                LabeledContent {
                    Text(order.priceText).monospacedDigit()
                } label: {
                    Text(order.storeName)
                    Text("\(order.createAtText) · \(order.payModeName)")
                }
            }
        }.navigationTitle("饮水订单").refreshable { await state.refreshOrders() }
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
    @Published var newCode: String = ""
    @Published var busy = false
    @Published var stepText = ""
    @Published var statusText = ""
    @Published var failed = false
    @Published var orderID = ""
    @Published var confirmTake = false
    @Published var account: UJingAccount?
    @Published var fixCode = UJingModels.WaterFixCode()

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
        guard let account, account.loggedIn,
              let response = try? await UJingAPI.balance(token: account.token),
              let balance = UJingModels.balance(response), store.account().token == account.token else { return }
        self.account?.balanceFen = balance.totalFen
        store.updateAccount { value in
            guard value.token == account.token else { return }
            value.balanceFen = balance.totalFen
            value.balanceAt = Int64(Date().timeIntervalSince1970 * 1000)
        }
    }

    func reload() async {
        guard !busy, let account, account.loggedIn else { return }
        do {
            let result = try await UJingAPI.waterFixCode(
                token: account.token, subjectID: account.serviceSubjectID
            )
            fixCode = UJingModels.waterFixCode(result)
        } catch {
            // 404 通常表示「还没设置过」，不该渲染成刺眼的失败
            let text = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            if text.contains("404") {
                fixCode = UJingModels.WaterFixCode()
                statusText = ""
                failed = false
            } else {
                statusText = text
                failed = true
            }
        }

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

    func saveFixCode(subjectID: Int) async {
        guard let account, account.loggedIn else { return }
        let keyword = newCode.trimmingCharacters(in: .whitespaces)
        guard !keyword.isEmpty else { return }
        busy = true
        defer { busy = false }
        do {
            let result = try await UJingAPI.waterFixCodeSet(
                token: account.token, subjectID: subjectID, keyword: keyword
            )
            if result.ok {
                newCode = ""
                statusText = "取水码已保存"
                failed = false
                busy = false
                await reload()
            } else {
                statusText = result.message.isEmpty ? "保存失败（\(result.code)）" : result.message
                failed = true
            }
        } catch {
            statusText = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            failed = true
        }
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

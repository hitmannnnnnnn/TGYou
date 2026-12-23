import SwiftUI

/// 充值档位、支付宝支付和最近一笔订单状态。
struct RechargeView: View {
    @Environment(DemoSession.self) private var demo: DemoSession?
    @Environment(\.scenePhase) private var phase
    @State private var items: [UJingRecharge.Item] = []
    @State private var ticket: UJingRecharge.Ticket?
    @State private var verifiedToken = ""
    private let unverified = "未能核实天津工业大学店铺，请到 U 净查看店铺小票。"
    @State private var loading = false
    @State private var busy = false
    @State private var message = ""
    @State private var pendingItem: UJingRecharge.Item?
    @State private var awaitingReturn = false
    @State private var sdkOrder: String?
    @State private var cashier: URL?
    private var hasPayment: Bool { sdkOrder != nil || cashier != nil }
    @State private var useOfficialApp = false
    @State private var paymentAmount = ""

    private let store = UJingStore()

    private var account: UJingAccount { store.account() }

    var body: some View {
        Form {
            Section {
                LabeledContent("适用店铺", value: demo == nil ? (ticket?.name ?? "待核实") : "模拟店铺")
                LabeledContent("当前余额", value: demo?.demoBalance.totalText ?? ticket?.balanceText ?? "—")
            } header: {
                Text("店铺小票")
            }
            .listRowBackground(CampusRowBackground())

            if !message.isEmpty {
                Section { Text(message).font(.subheadline) }
                    .listRowBackground(CampusRowBackground())
            }
            if useOfficialApp {
                Section {
                    Text("请在 U 净的购票记录中核对店铺。")
                    Button("刷新余额") { Task { await refreshBalance() } }
                }
                .listRowBackground(CampusRowBackground())
            } else if hasPayment {
                Section {
                    Button("打开支付宝支付 \(paymentAmount)") {
                        guard account.loggedIn, account.token == verifiedToken, ticket != nil else {
                            invalidate()
                            return
                        }
                        awaitingReturn = true
                        if let sdkOrder {
                            TGRechargePay(sdkOrder)
                        } else if let cashier {
                            UIApplication.shared.open(cashier) { opened in
                                if !opened {
                                    awaitingReturn = false
                                    message = "无法打开收银台，请前往 U 净查看订单。"
                                }
                            }
                        }
                    }
                    .disabled(awaitingReturn || loading)
                    Button("查询充值结果") { Task { await checkPayment() } }
                    Button("返回金额选择") {
                        sdkOrder = nil; cashier = nil
                        awaitingReturn = false
                        message = "已付款请先核对余额，避免重复充值。"
                    }
                }
                .disabled(busy)
                .listRowBackground(CampusRowBackground())
            } else if busy {
                ProgressView("正在创建充值单…")
            } else if loading && items.isEmpty {
                ProgressView("读取档位…")
            } else if items.isEmpty {
                Button("重新获取充值金额") { Task { await load() } }
            } else {
                Section("选择充值金额") {
                    ForEach(items) { item in
                        Button(item.titleText) { pendingItem = item }
                    }
                }
                .disabled(loading)
                .listRowBackground(CampusRowBackground())
            }
        }
        .confirmationDialog(demo == nil ? "确认购买天津工业大学店铺小票" : "模拟充值，不会扣费", isPresented: Binding(
            get: { pendingItem != nil }, set: { if !$0 { pendingItem = nil } }
        ), titleVisibility: .visible, presenting: pendingItem) { item in
            Button(demo == nil ? "支付宝充值 \(item.priceText)" : "模拟充值 \(item.priceText)") { Task { await create(item) } }
            Button("取消", role: .cancel) {}
        }
        .onReceive(NotificationCenter.default.publisher(for: Notification.Name("TGRechargeEnded"))) { _ in
            guard awaitingReturn else { return }
            awaitingReturn = false
            Task { await checkPayment() }
        }
        .onChange(of: phase) { _, newPhase in
            if newPhase == .active && useOfficialApp {
                Task { await refreshBalance() }
            } else if newPhase == .active && awaitingReturn {
                awaitingReturn = false
                Task { await checkPayment() }
            }
        }
        .campusPage()
        .navigationTitle("充值")
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
        .refreshable { await load() }
    }

    private func invalidate() {
        items = []
        ticket = nil
        verifiedToken = ""
        pendingItem = nil
        sdkOrder = nil
        cashier = nil
        awaitingReturn = false
        message = unverified
    }

    private func readTicket(_ token: String) async -> UJingRecharge.Ticket? {
        guard !token.isEmpty, let result = try? await UJingAPI.balance(
            token: token, subjectID: UJingAPI.defaultSubjectID
        ), account.loggedIn, account.token == token, !Task.isCancelled else { return nil }
        return UJingRecharge.Ticket(result)
    }

    private func load() async {
        if demo != nil {
            items = [2, 10, 20, 50].map { UJingRecharge.Item(id: $0, priceFen: $0 * 100, giftFen: 0) }
            message = "模拟充值，不会打开支付宝或扣费"
            return
        }
        guard !loading, !busy, !hasPayment else { return }
        invalidate()
        loading = true
        defer { loading = false }
        let token = account.token
        guard let current = await readTicket(token) else { return }
        ticket = current
        do {
            let result = try await UJingAPI.rechargeItems(token: token, ticket: current)
            guard token == account.token, !Task.isCancelled else { invalidate(); return }
            items = UJingRecharge.items(result, ticket: current)
            guard !items.isEmpty else { message = "未获取到本店可用的充值金额"; return }
            verifiedToken = token
            message = ""
        } catch {
            message = "暂时无法读取充值金额"
        }
    }

    private func refreshBalance() async {
        guard demo == nil else { return }
        guard let current = await readTicket(verifiedToken) else { invalidate(); return }
        ticket = current
    }

    private func create(_ item: UJingRecharge.Item) async {
        if let demo { demo.balance += item.totalFen / 100; message = "已更新模拟余额"; return }
        guard !loading, !busy, !hasPayment, !useOfficialApp, items.contains(item) else { return }
        busy = true
        message = ""
        defer { busy = false }
        let token = verifiedToken
        guard account.token == token, let current = await readTicket(token),
              current.id == ticket?.id else { invalidate(); return }
        ticket = current
        do {
            let result = try await UJingAPI.rechargeCreate(token: token, ticket: current, item: item)
            guard account.token == token, !Task.isCancelled else { invalidate(); return }
            guard result.ok else {
                message = result.message.isEmpty ? "创建充值单失败" : result.message
                return
            }
            guard current.acceptsOrder(result) else { invalidate(); return }
            sdkOrder = UJingRecharge.sdkOrder(result)
            cashier = UJingRecharge.checkoutURL(result)
            guard hasPayment else {
                useOfficialApp = true
                message = "这笔充值没有可用的收银台链接"
                return
            }
            paymentAmount = item.priceText
        } catch {
            message = "未确认建单结果，请先核对订单。"
        }
    }

    private func checkPayment() async {
        guard demo == nil else { return }
        guard account.loggedIn, !busy, hasPayment else { return }
        busy = true
        defer { busy = false }
        // 最近一单可能属于其他店铺，只展示重新核实的目标小票余额。
        await refreshBalance()
        guard ticket != nil else { return }
        sdkOrder = nil
        cashier = nil
        message = "已刷新天津工业大学小票余额，付款结果请核对 U 净购票记录。"
    }
}

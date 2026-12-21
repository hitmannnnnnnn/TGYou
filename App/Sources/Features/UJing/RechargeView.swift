import SwiftUI

/// 充值档位、支付宝支付和最近一笔订单状态。
struct RechargeView: View {
    @Environment(\.scenePhase) private var phase
    @State private var items: [UJingRecharge.Item] = []
    @State private var balanceText = "—"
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
                LabeledContent("当前余额", value: balanceText)
            } header: {
                Text("U 净余额")
            }
            .listRowBackground(CampusRowBackground())

            if !message.isEmpty {
                Section { Text(message).font(.subheadline) }
                    .listRowBackground(CampusRowBackground())
            }
            if useOfficialApp {
                Section {
                    Text("请打开 U 净 App，在余额页面充值。")
                    Button("刷新余额") { Task { await refreshBalance() } }
                }
                .listRowBackground(CampusRowBackground())
            } else if hasPayment {
                Section {
                    Button("打开支付宝支付 \(paymentAmount)") {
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
                    .disabled(awaitingReturn)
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
        .confirmationDialog("确认充值", isPresented: Binding(
            get: { pendingItem != nil }, set: { if !$0 { pendingItem = nil } }
        ), titleVisibility: .visible, presenting: pendingItem) { item in
            Button("支付宝充值 \(item.priceText)") { Task { await create(item) } }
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

    private func load() async {
        guard account.loggedIn else {
            message = "请先登录 U净"
            return
        }
        guard !loading, !busy else { return }
        message = ""
        loading = true
        defer { loading = false }
        do {
            let result = try await UJingAPI.rechargeItems(token: account.token)
            items = UJingRecharge.items(result)
            if items.isEmpty {
                message = result.message.isEmpty ? "读取档位失败" : result.message
            }
            await refreshBalance()
        } catch {
            message = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        }
    }

    private func refreshBalance() async {
        guard account.loggedIn else { return }
        if let result = try? await UJingAPI.balance(
            token: account.token, subjectID: account.serviceSubjectID
        ), let parsed = UJingModels.balance(result) {
            balanceText = parsed.totalText
        }
    }

    private func create(_ item: UJingRecharge.Item) async {
        guard account.loggedIn, !busy, !hasPayment, !useOfficialApp, items.contains(item) else { return }
        busy = true
        message = ""
        defer { busy = false }
        do {
            let result = try await UJingAPI.rechargeCreate(
                token: account.token, totalFeeFen: item.priceFen,
                channel: "alipay", subjectID: account.serviceSubjectID
            )
            guard result.ok else {
                message = result.message.isEmpty ? "创建充值单失败" : result.message
                return
            }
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
        guard account.loggedIn, !busy, hasPayment else { return }
        busy = true
        defer { busy = false }
        // 接口只返回最近一单，不把其他订单的成功状态当成本单凭证。
        let status = try? await UJingAPI.rechargeLastStatus(token: account.token)
        await refreshBalance()
        if let status, UJingRecharge.paid(status) {
            sdkOrder = nil; cashier = nil
            message = "最近一笔充值已支付，请核对余额。"
        } else {
            message = "暂未确认到账，请核对余额。若收银台未显示，请前往 U 净查看订单。"
        }
    }
}

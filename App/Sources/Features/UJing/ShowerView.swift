import SwiftUI

/// 洗澡：澡堂选择、用水码、激活/取消，收成一个独立分类页。
///
/// 这些内容原来散在 U净 主页的「澡堂」区块和「用水码与激活」区块里，
/// 主页因此很长；现在主页只留四个分类入口，具体动作都在各自页面里。
struct ShowerView: View {
    @State private var store = UJingStore()
    @State private var account = UJingAccount()

    @State private var stores: UJingModels.ShowerStoresPage = .empty
    @State private var status = UJingModels.ShowerStatus()
    @State private var selected: UJingModels.ShowerStore?

    @State private var codeVerified = false
    @State private var code8 = ""
    @State private var codeInput = ""
    @State private var hours = 2
    @State private var busy = false
    @State private var message = ""
    @State private var messageIsError = false
    @State private var confirmActivate = false

    @State private var showerSubjectID = UJingAPI.defaultSubjectID
    @State private var statusLoaded = false
    @State private var loading = false
    @State private var failures: [String] = []

    var body: some View {
        List {
            if !account.loggedIn {
                Section {
                    Text("需要先登录 U净。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                .listRowBackground(CampusRowBackground())
            } else {
                Section {
                    LabeledContent("余额") {
                        Text(account.balanceText)
                            .font(.title.bold().monospacedDigit()).foregroundStyle(.primary)
                    }
                }
                .listRowBackground(CampusRowBackground())
                storeSection
                codeSection.disabled(loading || !statusLoaded)
                failureSection
            }
        }
        .campusPage()
        .navigationTitle("洗澡")
        .navigationBarTitleDisplayMode(.inline)
        .refreshable { await reload() }
        .confirmationDialog(
            "确定激活洗浴？",
            isPresented: $confirmActivate,
            titleVisibility: .visible
        ) {
            Button("激活 \(hours) 小时（扣余额）") {
                Task { await activate() }
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("澡堂：\(selected?.name ?? "未选择")，时长 \(hours) 小时，费用按平台规则从 U净 余额扣除。")
        }
        .task {
            account = store.account()
            if account.loggedIn { await reload() }
        }
    }

    // MARK: - 澡堂

    private var storeSection: some View {
        Section {
            LabeledContent(
                "当前状态",
                value: loading ? "查询中" : !statusLoaded ? "未获取" : status.active ? "使用中 · 剩余 \(status.ttlText)" : "未激活"
            )
            if !status.storeName.isEmpty {
                LabeledContent("正在使用", value: status.storeName)
            }
            LabeledContent("已选澡堂", value: selected?.name ?? "未选择")
            if let selected {
                LabeledContent("空闲", value: ShowerStoreGrouping.freeText(selected))
            }
            NavigationLink {
                ShowerStorePickerView(
                    stores: stores.stores,
                    selectedID: selected?.id ?? stores.latestStoreID
                ) { picked in
                    selected = picked
                }
            } label: {
                Label("选择澡堂（\(stores.stores.count)）", systemImage: "building.2")
            }
            if loading {
                HStack {
                    ProgressView().controlSize(.small)
                    Text("读取中…").font(.footnote)
                }
            }
        } header: {
            Text("澡堂")
        }
        .listRowBackground(CampusRowBackground())
    }

    // MARK: - 用水码与激活

    private var codeSection: some View {
        Section {
            if !code8.isEmpty {
                LabeledContent("用水码", value: code8)
            } else {
                LabeledContent("用水码", value: loading ? "查询中" : "未读取到")
            }
            HStack {
                TextField("6 位用水码", text: $codeInput)
                    .keyboardType(.numberPad)
                    .textContentType(.oneTimeCode)
                Button(code8.isEmpty ? "设置" : "更新") {
                    Task { await setCode() }
                }
                .buttonStyle(.borderless)
                .disabled(!codeVerified || busy || ShowerAction.validateCode(codeInput) == nil)
            }
            Stepper(
                "时长：\(hours) 小时",
                value: $hours,
                in: status.codeMinHours...max(status.codeMaxHours, status.codeMinHours)
            )

            Button {
                confirmActivate = true
            } label: {
                HStack {
                    if busy { ProgressView().controlSize(.small) }
                    Text(busy ? "处理中…" : "激活洗浴").fontWeight(.semibold)
                }
            }
            .disabled(busy || !failures.isEmpty || !ShowerAction.canActivate(code8: code8, storeID: selected?.id ?? ""))

            if status.active {
                Button("取消激活", role: .destructive) {
                    Task { await cancel() }
                }
                .disabled(busy)
            }

            if !message.isEmpty {
                Text(message)
                    .font(.caption)
                    .foregroundStyle(messageIsError ? Color.red : Color.secondary)
            }
        } header: {
            Text("用水码")
        }
        .listRowBackground(CampusRowBackground())
    }

    private var failureSection: some View {
        Group {
            if !failures.isEmpty {
                Section("加载失败") {
                    ForEach(failures, id: \.self) { line in
                        Label(line, systemImage: "exclamationmark.triangle")
                            .font(.caption2)
                            .foregroundStyle(.orange)
                    }
                    Button("重试") { Task { await reload() } }
                        .font(.footnote)
                }
                .listRowBackground(CampusRowBackground())
            }
        }
    }

    // MARK: - 动作

    private func setCode() async {
        guard codeVerified, !loading, !busy, store.account().token == account.token else { return }
        guard let code6 = ShowerAction.validateCode(codeInput) else {
            message = "用水码必须是 6 位数字"
            messageIsError = true
            return
        }
        guard account.loggedIn else { return }
        busy = true
        messageIsError = false
        defer { busy = false }

        let api = LiveShowerAPI()
        do {
            let hasExisting = !code8.isEmpty
            let result = try await api.setCode(
                account.token, showerSubjectID, code6, update: hasExisting
            )
            if result.ok {
                codeInput = ""
                message = "用水码已保存，请核对查询结果"
            } else {
                message = result.message.isEmpty ? "设置失败（\(result.code)）" : result.message
                messageIsError = true
            }
        } catch {
            message = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            messageIsError = true
        }
        if !messageIsError { await reload() }
    }

    private func activate() async {
        guard let selected, !code8.isEmpty, account.loggedIn else { return }
        busy = true
        messageIsError = false
        defer { busy = false }

        do {
            let result = try await LiveShowerAPI().activate(
                account.token, showerSubjectID, selected.id, code8, hours
            )
            let outcome = ShowerAction.describeActivate(result, hours: hours)
            message = outcome.text
            messageIsError = !outcome.ok
        } catch {
            message = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            messageIsError = true
        }
        await reload()
    }

    private func cancel() async {
        guard let target = selected ?? stores.stores.first(where: { $0.name == status.storeName }),
              !code8.isEmpty, account.loggedIn else {
            message = "取消失败：缺少澡堂或用水码信息"
            messageIsError = true
            return
        }
        busy = true
        messageIsError = false
        defer { busy = false }

        do {
            let result = try await LiveShowerAPI().cancel(
                account.token, showerSubjectID, target.id, code8
            )
            message = result.ok
                ? "已取消激活"
                : (result.message.isEmpty ? "取消失败（\(result.code)）" : result.message)
            messageIsError = !result.ok
        } catch {
            message = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            messageIsError = true
        }
        await reload()
    }

    // MARK: - 加载

    private func reload() async {
        guard account.loggedIn, !loading else { return }
        loading = true
        code8 = ""
        codeVerified = false
        failures = []
        let token = account.token
        async let balanceResponse = try? UJingAPI.balance(token: token)
        var subject = account.serviceSubjectID > 0 ? account.serviceSubjectID : UJingAPI.defaultSubjectID

        var storesResult = try? await UJingAPI.showerStores(token: token, subjectID: subject)
        // 只重试只读门店查询，不对激活、取消等操作重放。
        if let result = storesResult, UJingAccount.retrySchool(result, subject: subject) {
            subject = UJingAPI.defaultSubjectID
            storesResult = try? await UJingAPI.showerStores(token: token, subjectID: subject)
        }
        let statusResult = try? await UJingAPI.showerUserStatus(token: token, subjectID: subject)
        let codeResult = try? await UJingAPI.showerCodeGet(token: token, subjectID: subject)

        guard store.account().token == token, account.token == token else { loading = false; return }
        if showerSubjectID != subject {
            selected = nil
            code8 = ""
            codeInput = ""
        }
        showerSubjectID = subject
        stores = .empty
        status = .init()
        if let result = storesResult {
            if result.ok {
                if UJingModels.showerRows(result) != nil {
                    stores = UJingModels.showerStores(result)
                    if stores.stores.isEmpty { failures.append("澡堂：服务端未返回可用澡堂") }
                } else {
                    failures.append("澡堂：返回内容解析失败")
                }
            } else {
                failures.append("洗浴门店：\(result.message.isEmpty ? "code \(result.code)" : result.message)")
            }
        } else {
            failures.append("洗浴门店：请求失败")
        }

        statusLoaded = statusResult?.ok == true && statusResult?.object?["status"] != nil
        if let result = statusResult {
            if statusLoaded {
                status = UJingModels.showerStatus(result)
                hours = min(max(hours, status.codeMinHours), max(status.codeMaxHours, status.codeMinHours))
            } else {
                failures.append("洗浴状态：\(result.message.isEmpty ? "code \(result.code)" : result.message)")
            }
        } else {
            failures.append("洗浴状态：请求失败")
        }

        code8 = ""
        codeVerified = false
        switch ShowerAction.readCode(codeResult) {
        case .available(let value):
            code8 = value
            codeVerified = true
        case .empty:
            failures.append("平台未返回用水码，请先在 U 净官方端核对。")
            codeVerified = true
        case .failed(let reason):
            failures.append("用水码：\(reason)，请重试，无需重设。")
        }

        if let prior = selected { selected = stores.stores.first { $0.id == prior.id } }
        if selected == nil, !stores.latestStoreID.isEmpty {
            selected = stores.stores.first { $0.id == stores.latestStoreID }
        }
        account.balanceFen = -1
        if let response = await balanceResponse, UJingAccount.walletIdentity(response, mobile: account.mobile) != .mismatch,
              let balance = UJingAccount.schoolBalance(response),
           store.account().token == token, account.token == token {
            account.balanceFen = balance.totalFen
            store.updateAccount { value in
                guard value.token == token else { return }
                value.balanceFen = balance.totalFen
                value.balanceAt = Int64(Date().timeIntervalSince1970 * 1000)
            }
        }
        loading = false
    }
}

import SwiftUI

/// 空闲教室查询：选日期 + 选教学楼 → 立刻查，结果两种看法（按教室 / 按节次）。
///
/// 数据本身来自教务「自习查询 → 空闲教室查询」页，服务端给的就是空闲教室，
/// 所以这里不画「占用」状态，也不做「只看有空位」这种没有意义的开关。
struct FreeClassroomView: View {

    private enum DayChoice: Int, CaseIterable, Identifiable {
        case today, tomorrow, after, custom

        var id: Int { rawValue }

        var title: String {
            switch self {
            case .today: return "今天"
            case .tomorrow: return "明天"
            case .after: return "后天"
            case .custom: return "自选"
            }
        }
    }

    private enum Mode: Int, CaseIterable, Identifiable {
        case byRoom, bySection

        var id: Int { rawValue }

        var title: String {
            switch self {
            case .byRoom: return "按教室"
            case .bySection: return "按节次"
            }
        }
    }

    private struct RoomGroup: Identifiable {
        let id: String
        let name: String
        let rows: [FreeClassroom.RoomRow]
    }

    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase
    @State private var clock = Date()
    @State private var fetchedAt: Date?
    @State private var cacheRefreshRevision = 0
    @State private var displayedKey = ""
    @State private var retryID: UUID?
    @State private var retryNextQuery = false
    @State private var failedRefreshAt: Date?
    @State private var forceNextQuery = false

    @State private var day: DayChoice = .today
    @State private var customDate = Date()
    @State private var buildingValue = ""
    @State private var campusValue = "02"
    @State private var mode: Mode = .byRoom
    @State private var query = ""
    @State private var page = FreeClassroom.Page()
    @State private var loading = false
    @State private var requestID = UUID()
    @State private var slow = false
    @State private var message = ""
    @State private var awaitingRelogin = false
    @State private var selectedPeriods: Set<Int> = []
    @State private var draftPeriods: Set<Int> = []
    @State private var showingPeriods = false
    @State private var rowsByBuilding: [String: [FreeClassroom.RoomRow]] = [:]
    @State private var availablePeriods: Set<Int> = []
    private static let catalog: [FreeClassroom.Building] = {
        struct Catalog: Decodable { let buildings: [FreeClassroom.Building] }
        guard let url = Bundle.main.url(forResource: "classroom_catalog", withExtension: "json", subdirectory: "python"),
              let data = try? Data(contentsOf: url),
              let catalog = try? JSONDecoder().decode(Catalog.self, from: data) else { return [] }
        return catalog.buildings.filter { !["01|100", "02|200"].contains($0.value) }
    }()
    @State private var savedBuildings: [FreeClassroom.Building] = []

    var body: some View {
        Group {
            if page.needsLogin { loginGate } else { queryContent }
        }
        .campusPage()
        .navigationTitle(page.needsLogin ? "重新登录" : "空闲教室")
        .navigationBarTitleDisplayMode(.inline)
        // 近三天复用校区快照，其他日期按楼栋查询。
        .task(id: reloadKey) { await load() }
        .task(id: retryID) {
            guard let pending = retryID else { return }
            let identity = reloadKey
            do { try await Task.sleep(for: .seconds(2)) } catch { return }
            guard pending == requestID, identity == reloadKey, scenePhase == .active else { return }
            retryID = nil
            retryNextQuery = true
            cacheRefreshRevision += 1
        }
        .onReceive(Timer.publish(every: 30, on: .main, in: .common).autoconnect()) {
            if scenePhase == .active { refreshIfNeeded(at: $0) }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                refreshIfNeeded(at: Date())
                if retryID == requestID && !loading {
                    retryID = nil
                    retryNextQuery = true
                    cacheRefreshRevision += 1
                }
            }
        }
        .onChange(of: campusValue) { _, _ in
            buildingValue = FreeClassroom.selectedBuilding(in: savedBuildings, campus: campusValue, current: "")
        }
        .onChange(of: mode) { _, choice in
            if choice == .bySection && selectedPeriods.isEmpty { selectedPeriods = [1] }
        }
        .sheet(isPresented: $showingPeriods) { periodPicker }
        .onChange(of: model.phase) { _, newValue in
            if case .failed = newValue {
                awaitingRelogin = false
                if page.needsLogin { message = newValue.message }
            }
        }
        .onChange(of: model.isCaptchaPresented) { _, presented in
            if !presented && !model.phase.isSyncing { awaitingRelogin = false }
        }
        .onChange(of: model.sessionRevision) { _, _ in
            awaitingRelogin = false
            page.needsLogin = false
            forceNextQuery = true
        }
    }

    private var queryContent: some View {
        List {
            conditionSection
            statusSection
            resultSection

        }
        .searchable(text: $query, prompt: "教室号")
        .refreshable {
            // 已在联网时不再追加一次同条件强刷。
            guard !loading else { return }
            await load(forceRefresh: true)
        }
    }

    private var loginGate: some View {
        ContentUnavailableView {
            Label("需要重新登录教务系统", systemImage: "person.badge.key")
        } description: {
            Text("请输入验证码完成重新登录，登录成功后自动进入空闲教室查询。")
            if !message.isEmpty { Text(message) }
        } actions: {
            Button(awaitingRelogin ? "正在登录…" : "确认重新登录") {
                awaitingRelogin = model.reloginWithSavedCredentials(requireCaptcha: true)
                if !awaitingRelogin { message = model.phase.message }
            }
            .buttonStyle(.borderedProminent)
            .disabled(awaitingRelogin || model.phase.isSyncing)
        }
    }

    // MARK: - 条件

    private var conditionSection: some View {
        Section {
            Picker("日期", selection: $day) {
                ForEach(DayChoice.allCases) { choice in
                    Text(label(for: choice)).tag(choice)
                }
            }
            .pickerStyle(.segmented)
            .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))

            Picker("校区", selection: $campusValue) {
                Text("东区").tag("02")
                Text("西区").tag("01")
            }

            if day == .custom {
                DatePicker("选择日期", selection: $customDate, displayedComponents: .date)
                LabeledContent("教学周", value: customWeek > 0
                    ? "第\(customWeek)周\(!model.settings.hasTermStart(for: queryTerm) ? "（按课表起始日推算）" : "")"
                    : "所选日期早于学期起始日")

            }

            if buildingOptions.isEmpty {
                LabeledContent("教学楼", value: "加载中…")
            } else {
                Picker("教学楼", selection: $buildingValue) {
                    ForEach(["02", "01"].filter { campus in
                        buildingOptions.contains { $0.campus == campus }
                    }, id: \.self) { campus in
                        Section(campus == "02" ? "东区" : "西区") {
                            ForEach(buildingOptions.filter { $0.campus == campus }) { item in
                                Text(item.name).tag(item.value)
                            }
                        }
                    }
                    ForEach(buildingOptions.filter { $0.campus.isEmpty }) { item in
                        Text(item.name).tag(item.value)
                    }
                }
            }

            Picker("显示", selection: $mode) {
                ForEach(Mode.allCases) { item in
                    Text(item.title).tag(item)
                }
            }
            .pickerStyle(.segmented)

            if mode == .bySection {
                Button {
                    draftPeriods = selectedPeriods
                    showingPeriods = true
                } label: {
                    LabeledContent("节次", value: periodSelectionText)
                }
                .foregroundStyle(.primary)
            }
        } header: {
            Text("条件")
        } footer: {
            if let fetchedAt, !dayEnded {
                Text("更新于 \(fetchedAt.formatted(date: .omitted, time: .shortened))，缓存 1 小时")
            }
            if isSportsCategory {
                Text("\(dateText) \(buildingName)")
                Text("按原始节次列出记录。")
            } else {
                Text("\(dateText) \(buildingName)\(loading || page.sections.isEmpty || !missingPeriods.isEmpty ? "" : "，\(mode == .bySection ? "同时空闲" : "空闲") \(rows.count) 间")")
            }
            if !isSportsCategory && mode == .bySection && !selectedPeriods.isEmpty {
                Text("显示在所选节次均空闲的教室，蓝格为该教室全天已查询的空闲节次。")
            }
            if !loading && !page.currentBuilding.isEmpty && page.currentBuilding != buildingName {
                Text("教务实际返回的是「\(page.currentBuilding)」——它忽略了教学楼参数，不是你以为的那栋。")
                    .foregroundStyle(.orange)
            }
        }
        .listRowBackground(CampusRowBackground())
    }

    private var periodSelectionText: String {
        selectedPeriods.isEmpty ? "全部节次" : selectedPeriods.sorted().map { FreeClassroom.periodLabels[$0 - 1] }.joined(separator: "、")
    }

    private var periodPicker: some View {
        NavigationStack {
            List {
                ForEach(1...10, id: \.self) { period in
                    Button {
                        if draftPeriods.contains(period) { draftPeriods.remove(period) }
                        else { draftPeriods.insert(period) }
                    } label: {
                        HStack {
                            Text(FreeClassroom.periodLabels[period - 1])
                            Spacer()
                            Image(systemName: draftPeriods.contains(period) ? "checkmark.square.fill" : "square")
                        }
                    }
                    .accessibilityLabel(FreeClassroom.periodLabels[period - 1])
                    .accessibilityValue(draftPeriods.contains(period) ? "已勾选" : "未勾选")
                }
            }
            .campusPage()
            .navigationTitle("选择节次")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { showingPeriods = false }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") {
                        selectedPeriods = draftPeriods
                        showingPeriods = false
                    }
                    .disabled(draftPeriods.isEmpty)
                }
            }
        }
        .presentationDetents([.large])
    }

    // MARK: - 状态

    @ViewBuilder
    private var statusSection: some View {
        if loading {
            Section {
                HStack(spacing: 8) {
                    ProgressView()
                    Text(slow ? "教务系统响应较慢，请稍候" : (fetchedAt == nil ? "正在查询…" : "正在刷新，以下为上次结果"))
                        .foregroundStyle(.secondary)
                }
                .task(id: requestID) {
                    try? await Task.sleep(for: .seconds(3))
                    if !Task.isCancelled { slow = true }
                }
            }
            .listRowBackground(CampusRowBackground())
        } else if page.needsLogin {
            Section {
                Button {
                    awaitingRelogin = model.reloginWithSavedCredentials(requireCaptcha: true)
                    if !awaitingRelogin { message = model.phase.message }
                } label: {
                    Label("重新登录教务系统", systemImage: "person.badge.key")
                }
            } footer: {
                Text(awaitingRelogin
                     ? "正在用保存的账号密码登录，成功后本页会自动重新查询。"
                     : "登录成功后本页会自动重新查询，不用再点一次。")
            }
            .listRowBackground(CampusRowBackground())
        } else if !message.isEmpty {
            Section {
                Text(message)
                    .font(.callout)
                    .foregroundStyle(.orange)
                Button(retryID == nil ? "重新查询" : "立即重试") {
                    retryID = nil
                    forceNextQuery = true
                    cacheRefreshRevision += 1
                }
            }
            .listRowBackground(CampusRowBackground())
        } else if page.querySucceeded && !missingPeriods.isEmpty {
            Section {
                Text("教务页面未返回\(missingPeriods.sorted().map { FreeClassroom.periodLabels[$0 - 1] }.joined(separator: "、"))，该时段暂不可查询。")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            .listRowBackground(CampusRowBackground())
        } else if !page.note.isEmpty {
            Section {
                Text(page.note)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                if !page.metrics.isEmpty {
                    Text(page.metrics)
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }
                if !dayEnded && !page.querySucceeded {
                    Button("重新查询") { forceNextQuery = true; cacheRefreshRevision += 1 }
                }
            }
            .listRowBackground(CampusRowBackground())
        } else if page.querySucceeded && !page.sections.isEmpty && (isSportsCategory ? sportsSections.isEmpty : rows.isEmpty) {
            Section {
                Text(query.isEmpty ? "所选条件下暂无空闲教室" : "未找到匹配的教室")
                    .foregroundStyle(.secondary)
            }
            .listRowBackground(CampusRowBackground())
        }
    }

    // MARK: - 结果

    @ViewBuilder
    private var resultSection: some View {
        if displayedKey == selectionKey && !page.sections.isEmpty {
            if isSportsCategory {
                ForEach(sportsSections) { section in
                    Section(section.title) {
                        ForEach(Array(section.rooms.enumerated()), id: \.offset) { _, entry in
                            HStack {
                                Text(entry.room)
                                Spacer()
                                if entry.capacity > 0 {
                                    Text(entry.capacityText).foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                    .listRowBackground(CampusRowBackground())
                }
            } else {
            ForEach(roomGroups) { group in
                Section {
                    ForEach(group.rows) { row in roomRow(row) }
                } header: {
                    Text("\(group.name)（\(group.rows.count)）")
                }
                .listRowBackground(CampusRowBackground())
            }
            }
        }
    }

    private func roomRow(_ row: FreeClassroom.RoomRow) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(row.number.isEmpty || row.number == row.room ? row.room : "\(row.number) \(row.room)")
                    .font(.headline.monospacedDigit())
                if row.capacity > 0 {
                    Text("\(row.capacity) 座")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }
            HStack(spacing: 4) {
                ForEach(1...10, id: \.self) { period in
                    let free = row.isFree(period)
                    Text("\(period)")
                        .font(.system(size: 11, weight: free ? .semibold : .regular))
                        .frame(maxWidth: .infinity, minHeight: 29)
                        .background(
                            RoundedRectangle(cornerRadius: 6)
                                .fill(free ? Color.accentColor.opacity(0.22) : Color.clear)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 6)
                                .strokeBorder(free ? Color.accentColor : Color.secondary.opacity(0.25),
                                              lineWidth: free ? 0 : 0.8)
                        )
                        .foregroundStyle(free ? Color.accentColor : Color.secondary.opacity(0.7))
                        .accessibilityLabel("第\(period)节，\(free ? "空闲" : (day == .custom && !availablePeriods.contains(period) ? "未查询" : "未列为空闲"))")
                }
            }
        }
        .padding(.vertical, 6)
    }

    // MARK: - 数据

    private var isSportsCategory: Bool { buildingValue.contains("|~") }

    // 未确认记录没有物理教室身份，按原始节次展示，不跨节次拼接成一间教室。
    private var sportsSections: [FreeClassroom.Section] {
        page.sections.compactMap { section in
            guard mode == .byRoom || selectedPeriods.contains(section.period) else { return nil }
            let rooms = section.rooms.filter {
                $0.building == buildingValue && (matches($0.room) || matches($0.number))
            }
            guard !rooms.isEmpty else { return nil }
            return FreeClassroom.Section(period: section.period, label: section.label, time: section.time, rooms: rooms)
        }
    }

    private var missingPeriods: Set<Int> {
        mode == .bySection ? selectedPeriods.subtracting(availablePeriods) : []
    }

    private var rows: [FreeClassroom.RoomRow] {
        FreeClassroom.matchingRows(rowsByBuilding[buildingValue] ?? [], periods: mode == .bySection ? selectedPeriods : []).filter { (matches($0.room) || matches($0.number))
            && (!buildingValue.isEmpty && $0.building == buildingValue) }
    }

    private var buildingOptions: [FreeClassroom.Building] {
        let scoped = savedBuildings.filter { $0.campus == campusValue }
        return scoped.isEmpty ? Self.catalog.filter { $0.campus == campusValue } : scoped
    }

    private var roomGroups: [RoomGroup] {
        let visible = rows
        guard let first = visible.first else { return [] }
        return [RoomGroup(id: buildingValue, name: first.buildingName, rows: visible)]
    }

    private var queryTerm: TermSpec {
        day == .custom ? TermCalculator.autoTerm(for: effectiveDate) : model.termSpec
    }

    private var customWeek: Int {
        let start = model.settings.termStart(for: queryTerm)
        guard Calendar.current.startOfDay(for: effectiveDate) >= Calendar.current.startOfDay(for: start) else { return 0 }
        return TermCalculator.weekOf(termStart: start, today: effectiveDate)
    }

    private func matches(_ room: String) -> Bool {
        let key = query.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard !key.isEmpty else { return true }
        return room.uppercased().contains(key)
    }

    private var dayEnded: Bool { FreeClassroom.dayEnded(effectiveDate, now: clock) }

    private var usesCustomSearch: Bool {
        day == .custom && !(0...2).contains(FreeClassroom.dayOffset(effectiveDate, from: clock))
    }

    private var queryBuilding: String {
        if usesCustomSearch {
            let selected = FreeClassroom.selectedBuilding(in: buildingOptions.filter { !$0.value.contains("~") },
                                                          campus: campusValue, current: buildingValue)
            if !selected.isEmpty { return selected }
        }
        return campusValue + "|"
    }

    private func refreshIfNeeded(at now: Date) {
        clock = now
        guard !loading, !dayEnded, !page.needsLogin, retryID == nil, let fetchedAt,
              ClassroomQueryCache.refreshDue(since: failedRefreshAt ?? fetchedAt, now: now) else { return }
        cacheRefreshRevision += 1
    }

    private var reloadKey: String { "\(selectionKey)|\(cacheRefreshRevision)" }

    private var selectionKey: String {
        "\(day.rawValue)|\(effectiveDateText)|\(queryBuilding)|\(dayEnded)|\(customWeek)|\(queryTerm.xnm)|\(queryTerm.term)|\(model.sessionRevision)|\(page.needsLogin)|\(model.settings.account)|\(model.settings.baseUrl)"
    }

    private var effectiveDate: Date {
        let calendar = Calendar(identifier: .gregorian)
        switch day {
        case .today: return clock
        case .tomorrow: return calendar.date(byAdding: .day, value: 1, to: clock) ?? clock
        case .after: return calendar.date(byAdding: .day, value: 2, to: clock) ?? clock
        case .custom: return customDate
        }
    }

    private var effectiveDateText: String {
        Self.dayFormatter.string(from: effectiveDate)
    }

    private var dateText: String {
        let text = effectiveDateText
        let weekday = Self.weekdayFormatter.string(from: effectiveDate)
        return "\(text) \(weekday)"
    }

    private var buildingName: String {
        guard !buildingValue.isEmpty else { return "加载中…" }
        return buildingOptions.first { $0.value == buildingValue }?.name ?? buildingValue
    }

    private func label(for choice: DayChoice) -> String {
        if choice == .custom { return choice.title }
        let calendar = Calendar(identifier: .gregorian)
        let offset = choice == .today ? 0 : (choice == .tomorrow ? 1 : 2)
        let date = calendar.date(byAdding: .day, value: offset, to: clock) ?? clock
        let weekday = Self.weekdayFormatter.string(from: date)
        return "\(choice.title) \(weekday)"
    }

    private static let dayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()

    private static let weekdayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.dateFormat = "EEE"
        return formatter
    }()

    private func showFailure(_ detail: String, alreadyRetried: Bool) {
        if ClassroomQueryCache.shouldRetry(.init(note: detail), alreadyRetried: alreadyRetried) {
            retryID = requestID
            message = "连接暂时中断，2 秒后自动重试"
        } else {
            message = detail.isEmpty ? "查询失败，请重试" : detail
        }
        if fetchedAt != nil {
            failedRefreshAt = Date()
            message += "。下方为上次查询结果"
        }
    }

    private func load(forceRefresh: Bool = false) async {
        guard !Task.isCancelled else { return }
        let isRetry = retryNextQuery && !forceRefresh && displayedKey == selectionKey
        retryNextQuery = false
        retryID = nil
        let id = UUID()
        requestID = id
        slow = false
        defer { if requestID == id { loading = false } }
        guard !page.needsLogin else { return }
        message = ""
        let target = effectiveDateText
        if !buildingOptions.contains(where: { $0.value == buildingValue }) || (usesCustomSearch && isSportsCategory) {
            buildingValue = FreeClassroom.selectedBuilding(in: buildingOptions.filter { !$0.value.contains("~") },
                                                           campus: campusValue, current: "")
        }
        if displayedKey != selectionKey {
            failedRefreshAt = nil
            displayedKey = selectionKey
            page = FreeClassroom.Page()
            fetchedAt = nil
            rowsByBuilding = [:]
            availablePeriods = []
        }
        if dayEnded {
            fetchedAt = nil
            rowsByBuilding = [:]
            availablePeriods = []
            page = FreeClassroom.Page(note: "今天已经结束啦，暂时无法查询")
            return
        }
        let building = queryBuilding
        let custom = usesCustomSearch
        let term = custom ? "\(queryTerm.xnm)-\(queryTerm.xnm + 1)-\(queryTerm.term)-1" : ""
        // -1隔离旧版仅查询组合节次的快照，避免把不完整状态用于全天格子。
        let period = custom ? -1 : 0
        let week = day == .today ? 0 : customWeek
        let requestedPage = 1
        let requestIdentity = reloadKey
        let cacheKey = ClassroomQueryCache.Key(school: model.settings.baseUrl,
            account: model.settings.account, campus: building, date: target,
            period: period, week: custom ? week : 0, page: requestedPage, term: term)
        let force = forceRefresh || forceNextQuery || isRetry
        forceNextQuery = false
        do {
            let prepared: ClassroomQueryCache.PreparedSnapshot
            if !force, let hit = await ClassroomQueryCache.shared.cachedPrepared(key: cacheKey) {
                // 已查日期直接复用展示索引，不显示加载态、不等待尚未结束的其他日期请求。
                prepared = hit
            } else {
                guard requestID == id, !Task.isCancelled else { return }
                loading = true
                // 只对真正需要联网的连续变更消抖。
                if !force { try await Task.sleep(for: .milliseconds(180)) }
                guard requestID == id else { return }
                prepared = try await ClassroomQueryCache.shared.fetchPrepared(key: cacheKey, force: force) {
                    try Task.checkCancellation()
                    return try await Task.detached(priority: .userInitiated) {
                        try FreeClassroomRepository().fetch(building: building, date: target,
                            period: 0, week: week, page: requestedPage, localFilter: !custom, term: term, fullDay: custom)
                    }.value
                }
            }
            guard requestID == id, !Task.isCancelled, requestIdentity == reloadKey else { return }
            if !prepared.page.querySucceeded && !prepared.page.needsLogin {
                showFailure(prepared.page.note, alreadyRetried: isRetry)
                return
            }
            failedRefreshAt = nil
            fetchedAt = prepared.page.querySucceeded && !prepared.page.sections.isEmpty ? prepared.fetchedAt : nil
            let options = prepared.buildings.filter { !custom || !$0.value.contains("|~") }
            if !options.isEmpty { savedBuildings = options }
            rowsByBuilding = prepared.rowsByBuilding
            availablePeriods = Set(prepared.page.periods)
            page = prepared.page
            buildingValue = FreeClassroom.selectedBuilding(in: savedBuildings,
                campus: campusValue, current: buildingValue)
        } catch is CancellationError {
            return
        } catch let error as FreeClassroomError {
            guard requestID == id, !Task.isCancelled, requestIdentity == reloadKey else { return }
            guard case .needsLogin = error else {
                showFailure(error.localizedDescription, alreadyRetried: isRetry)
                return
            }
            fetchedAt = nil
            page = FreeClassroom.Page(note: error.errorDescription ?? "查询失败", needsLogin: true)
        } catch {
            guard requestID == id, !Task.isCancelled, requestIdentity == reloadKey else { return }
            showFailure(error.localizedDescription, alreadyRetried: isRetry)
        }
    }
}

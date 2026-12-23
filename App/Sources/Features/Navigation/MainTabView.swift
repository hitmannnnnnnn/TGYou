import SwiftUI

/// 主Tab：校园信息 / 日程表 / 发现 / 我的。
///
/// 首页是用户要求的「开屏主菜单」：今日还剩哪些课、宿舍电费、常用功能入口，
/// 一屏看完，细节再点进去。它与「发现」不重复 —— 「发现」是完整功能清单。
struct MainTabView: View {
    let launchComplete: Bool
    @Environment(AppModel.self) private var model

    /// 保持其他页面的既有Tab标识。
    @State private var selection = 0
    var previewSession: DemoSession? = nil
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        TabView(selection: $selection) {
            HomeView(previewSession: previewSession)
                .tabItem { Label("校园信息", systemImage: "house") }
                .tag(0)

            // 日程表 = 整周网格（用户要求的叫法，和页面大标题一致）
            ScheduleView()
                .tabItem { Label("日程表", systemImage: "calendar") }
                .tag(2)

            DiscoverView(simulated: previewSession != nil)
                .tabItem { Label("发现", systemImage: "sparkles") }
                .tag(3)

            ProfileView(previewSession: previewSession)
                .tabItem { Label("我的", systemImage: "person.crop.circle") }
                .tag(4)
        }
        .task(id: launchComplete && scenePhase == .active && model.isLoggedIn) {
            guard launchComplete, scenePhase == .active, model.isLoggedIn else { return }
            // 让首次渲染和用户主动查询优先。进入后台时 SwiftUI 取消此任务。
            do { try await Task.sleep(for: .seconds(5)) } catch { return }
            while !Task.isCancelled {
                await model.refreshSessionIfDue()
                do { try await Task.sleep(for: .seconds(60)) } catch { return }
            }
        }
        .task(id: launchComplete && scenePhase == .active) {
            guard previewSession == nil, launchComplete, scenePhase == .active else { return }
            let power = PowerModel()
            while !Task.isCancelled {
                await power.refreshIfDue()
                do { try await Task.sleep(for: .seconds(60)) } catch { break }
            }
        }
    }
}

struct DiscoverView: View {
    var simulated = false
    @Environment(\.campusTheme) private var theme

    @Environment(AppModel.self) private var model

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    NavigationLink { StatsView() } label: { weekCard }
                        .buttonStyle(.plain)
                    FocusClock()
                    MealDraw()
                    group("学习工具") {
                        row("学习通", "课程与通知", "graduationcap") {
                            if simulated { DemoAssignments().navigationTitle("学习通作业 · 模拟").campusPage() }
                            else { XuexitongView() }
                        }
                        divider
                        row("考研院校库", "院校与专业", "books.vertical") {
                            if simulated { DemoCatalog().navigationTitle("考研院校库 · 模拟").campusPage() }
                            else { KaoyanView() }
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .padding(.bottom, 24)
            }
            .background { CampusBackdrop() }
            .navigationTitle("发现")
        }
    }

    private var divider: some View { Divider().padding(.leading, 48) }

    private func group<Content: View>(_ title: String, @ViewBuilder rows: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.headline).foregroundStyle(.secondary).padding(.leading, 6)
                .accessibilityAddTraits(.isHeader)
            VStack(spacing: 0) { rows() }.padding(.horizontal, 16).campusCard()
        }
    }

    private var weekCard: some View {
        let week = EffectiveCourses.currentWeek(model.settings)
        let courses = model.courses(forWeek: week)
        let counts = (1...7).map { day in
            courses.filter { $0.dayOfWeek == day }.reduce(0) { $0 + max(0, $1.endPeriod - $1.startPeriod + 1) }
        }
        let peak = max(counts.max() ?? 0, 1)
        return VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("第 \(week) 周").font(.headline)
                Spacer()
                Text("学业统计").font(.subheadline)
                Image(systemName: "chevron.right").font(.caption.bold())
            }
            Text(courses.isEmpty ? "本周暂无课程" : "本周共 \(counts.reduce(0, +)) 节课")
                .font(.title2.bold())
            HStack(alignment: .bottom) {
                ForEach(0..<7, id: \.self) { i in
                    VStack(spacing: 6) {
                        Text(String(counts[i])).font(.caption.bold())
                        Capsule().fill(theme.accent)
                            .frame(width: 16, height: max(3, 54 * CGFloat(counts[i]) / CGFloat(peak)))
                            .opacity(counts[i] == 0 ? 0.2 : 1)
                        Text(["一","二","三","四","五","六","日"][i]).font(.caption).foregroundStyle(.secondary)
                    }.frame(maxWidth: .infinity)
                }
            }
        }.padding(20).campusCard(featured: true)
    }

    private func row<Destination: View>(_ title: String, _ note: String, _ icon: String,
                                       @ViewBuilder destination: () -> Destination) -> some View {
        NavigationLink(destination: destination()) {
            HStack(spacing: 12) {
                Image(systemName: icon).font(.body.weight(.medium)).foregroundStyle(theme.accent)
                    .frame(width: 36, height: 36)
                    .background(theme.accent.opacity(0.11), in: RoundedRectangle(cornerRadius: 11))
                ViewThatFits(in: .horizontal) {
                    HStack {
                        Text(title).font(.body.weight(.medium)).fixedSize()
                        Spacer(minLength: 8)
                        Text(note).font(.footnote).foregroundStyle(.secondary).fixedSize()
                    }
                    VStack(alignment: .leading, spacing: 3) {
                        Text(title).font(.body.weight(.medium))
                        Text(note).font(.footnote).foregroundStyle(.secondary)
                    }.frame(maxWidth: .infinity, alignment: .leading)
                }
                Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(.tertiary)
            }
            .padding(.vertical, 12).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
}

/// 我的：账户信息、同步、提醒、退出。
struct ProfileView: View {
    var previewSession: DemoSession? = nil
    @Environment(AppModel.self) private var model


    private var presetName: String {
        schoolPresets.first { $0.baseUrl == model.settings.baseUrl }?.name
            ?? model.settings.baseUrl
    }

    var body: some View {
        NavigationStack {
            List {
                Section("账户") {
                    LabeledContent("学号", value: model.settings.account)
                    LabeledContent("学校", value: presetName)
                    if let student = model.schedule?.student, !student.name.isEmpty {
                        LabeledContent("姓名", value: student.name)
                    }
                    if let schedule = model.schedule {
                        LabeledContent(
                            "当前课表",
                            value: "\(schedule.xnm)-\(schedule.xnm + 1) 学年第 \(schedule.term) 学期"
                        )
                    }
                }
                .listRowBackground(CampusRowBackground())

                Section("同步") {
                    NavigationLink {
                        SelfCheckView()
                    } label: {
                        Label("启动自检", systemImage: "stethoscope")
                    }
                }
                .listRowBackground(CampusRowBackground())

                Section(previewSession == nil ? "上课提醒" : "上课提醒 · 模拟") {
                    NavigationLink {
                        if let previewSession {
                            List {
                                if previewSession.reminder {
                                    ForEach(model.currentCourses.indices, id: \.self) { index in
                                        Text(model.currentCourses[index].name + " · 提前" + String(previewSession.minutes) + "分钟")
                                    }
                                } else { Text("未开启上课提醒") }
                            }.campusPage().navigationTitle("提醒预览 · 模拟")
                        } else { UpcomingRemindersView() }
                    } label: {
                        Label("即将提醒", systemImage: "bell.badge")
                    }
                    Toggle(
                        "开启上课提醒",
                        isOn: Binding(
                            get: { previewSession?.reminder ?? model.settings.classReminderEnabled },
                            set: { newValue in
                                if let previewSession { previewSession.reminder = newValue; return }
                                model.updateSettings { $0.classReminderEnabled = newValue }
                                if newValue {
                                    Task {
                                        _ = await ClassReminderScheduler.requestAuthorization()
                                        await model.rescheduleReminders()
                                    }
                                } else {
                                    Task { await ClassReminderScheduler.cancelAll() }
                                }
                            }
                        )
                    )
                    Stepper(
                        "课前提前：\(previewSession?.minutes ?? model.settings.classReminderAdvanceMinutes) 分钟",
                        value: Binding(
                            get: { previewSession?.minutes ?? model.settings.classReminderAdvanceMinutes },
                            set: { newValue in
                                if let previewSession { previewSession.minutes = newValue; return }
                                model.updateSettings { $0.classReminderAdvanceMinutes = newValue }
                                Task { await model.rescheduleReminders() }
                            }
                        ),
                        in: 0...60,
                        step: 5
                    )
                    .disabled(!(previewSession?.reminder ?? model.settings.classReminderEnabled))
                }
                .listRowBackground(CampusRowBackground())

                Section("外观") {
                    let selected = AppTheme.resolve(model.settings.themeMode)
                    Menu {
                        Picker("主题", selection: Binding(
                            get: { AppTheme.resolve(model.settings.themeMode) },
                            set: { theme in model.updateSettings { $0.themeMode = theme.rawValue } }
                        )) {
                            ForEach(AppTheme.allCases) { theme in
                                Text(theme.label).tag(theme)
                            }
                        }
                        .pickerStyle(.inline)
                    } label: {
                        HStack {
                            Text("主题").foregroundStyle(.primary)
                            Spacer()
                            Text(selected.label).foregroundStyle(selected.accent)
                            Image(systemName: "chevron.up.chevron.down")
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(selected.accent)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .tint(selected.accent)
                    .accessibilityLabel("主题")
                    .accessibilityValue(Text(selected.label))
                }
                .listRowBackground(CampusRowBackground())

                Section {
                    NavigationLink {
                        AboutAppView(simulated: previewSession != nil)
                    } label: {
                        Label("关于此应用", systemImage: "info.circle")
                    }
                }
                .listRowBackground(CampusRowBackground())

            }
            .campusPage()
            .navigationTitle("我的")

        }
    }
}

private struct FocusClock: View {
    @AppStorage("discover.focus.end") private var end = 0.0
    @AppStorage("discover.focus.minutes") private var minutes = 25

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { tick in
            let seconds = end == 0 ? minutes * 60 : max(0, Int(ceil(end - tick.date.timeIntervalSince1970)))
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Label("专注计时", systemImage: "timer").font(.headline)
                    Spacer()
                    if end == 0 {
                        Picker("时长", selection: $minutes) {
                            ForEach([15, 25, 45], id: \.self) { Text("\($0) 分钟").tag($0) }
                        }
                    }
                }
                HStack {
                    Text(seconds == 0 ? "休息一下" : String(format: "%02d:%02d", seconds / 60, seconds % 60))
                        .font(.largeTitle.bold().monospacedDigit())
                    Spacer()
                    Button(end == 0 ? "开始" : "重置") {
                        end = end == 0 ? Date.now.timeIntervalSince1970 + Double(minutes * 60) : 0
                    }.buttonStyle(.borderedProminent).buttonBorderShape(.capsule)
                }
            }.padding(20).campusCard()
        }
    }
}

struct MealDraw: View {
    private let ideas = ["番茄鸡蛋面", "牛肉盖饭", "鲜虾馄饨", "蔬菜拌面", "香菇鸡肉饭", "麻辣烫", "素三鲜水饺"]
    @State private var meal = ""
    @State private var draws = 0

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 8) {
                Label("今天吃什么", systemImage: "fork.knife").font(.headline)
                Text(draws == 5 ? "隐藏签 · 约个饭搭子吧" : meal.isEmpty ? "随机抽一道菜" : meal)
                    .foregroundStyle(.secondary).contentTransition(.opacity)
            }
            Spacer()
            Button(draws == 0 ? "抽签" : "换一道") {
                withAnimation(.easeOut(duration: 0.2)) {
                    meal = ideas.filter { $0 != meal }.randomElement() ?? ideas[0]
                    draws += 1
                }
            }.buttonStyle(.bordered).buttonBorderShape(.capsule)
        }.padding(20).campusCard()
        .sensoryFeedback(.success, trigger: draws) { _, count in count == 5 }
    }
}

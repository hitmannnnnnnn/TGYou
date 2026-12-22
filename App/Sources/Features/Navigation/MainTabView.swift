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
    @State private var power = PowerModel()
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        TabView(selection: $selection) {
            HomeView()
                .tabItem { Label("校园信息", systemImage: "house") }
                .tag(0)

            // 日程表 = 整周网格（用户要求的叫法，和页面大标题一致）
            ScheduleView()
                .tabItem { Label("日程表", systemImage: "calendar") }
                .tag(2)

            DiscoverView()
                .tabItem { Label("发现", systemImage: "sparkles") }
                .tag(3)

            ProfileView()
                .tabItem { Label("我的", systemImage: "person.crop.circle") }
                .tag(4)
        }
        .task(id: launchComplete && scenePhase == .active) {
            guard launchComplete, scenePhase == .active else { return }
            while !Task.isCancelled {
                await power.refreshIfDue()
                do { try await Task.sleep(for: .seconds(60)) } catch { break }
            }
        }
    }
}

struct DiscoverView: View {
    @Environment(\.campusTheme) private var theme

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                        shortcut("我的待办", "checklist") { StudyTodoView() }
                        shortcut("扫一扫", "qrcode.viewfinder") { ScannerView() }
                    }
                    group("学业") {
                        row("考试安排", "考场与倒计时", "calendar.badge.clock") { ExamView() }
                        divider
                        row("成绩查询", "均分与绩点", "chart.bar.doc.horizontal") { ScoreView() }
                        divider
                        row("学业统计", "课时与学分", "chart.pie") { StatsView() }
                    }
                    group("学习工具") {
                        row("学习通", "课程与通知", "graduationcap") { XuexitongView() }
                        divider
                        row("空闲教室", "按节次查找", "door.left.hand.open") { FreeClassroomView() }
                        divider
                        row("座位预约", "图书馆自习", "chair.lounge") { SeatListView() }
                        divider
                        row("考研院校库", "院校与专业", "books.vertical") { KaoyanView() }
                    }
                    group("校园生活") {
                        row("宿舍电费", "用电趋势与缴费", "bolt") { PowerView() }
                        divider
                        row("U净", "洗衣、洗澡与饮水", "washer") { UJingView() }
                        divider
                        row("快递取件", "取件码与包裹", "shippingbox") { ExpressView() }
                        divider
                        row("好友课表", "查看好友日程", "person.2") { FriendsView() }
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

    private func shortcut<Destination: View>(_ title: String, _ icon: String,
                                             @ViewBuilder destination: () -> Destination) -> some View {
        NavigationLink(destination: destination()) {
            HStack(spacing: 10) {
                Image(systemName: icon).font(.title2).foregroundStyle(theme.accent)
                Text(title).font(.headline)
            }
            .frame(maxWidth: .infinity, minHeight: 74)
            .campusCard(featured: true)
            .contentShape(Rectangle())
        }.buttonStyle(.plain)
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

                Section("上课提醒") {
                    NavigationLink {
                        UpcomingRemindersView()
                    } label: {
                        Label("即将提醒", systemImage: "bell.badge")
                    }
                    Toggle(
                        "开启上课提醒",
                        isOn: Binding(
                            get: { model.settings.classReminderEnabled },
                            set: { newValue in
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
                        "课前提前：\(model.settings.classReminderAdvanceMinutes) 分钟",
                        value: Binding(
                            get: { model.settings.classReminderAdvanceMinutes },
                            set: { newValue in
                                model.updateSettings { $0.classReminderAdvanceMinutes = newValue }
                                Task { await model.rescheduleReminders() }
                            }
                        ),
                        in: 0...60,
                        step: 5
                    )
                    .disabled(!model.settings.classReminderEnabled)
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
                        AboutAppView()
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

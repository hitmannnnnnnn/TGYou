import SwiftUI
import Charts

/// 公开的本地示例入口，不授予任何服务器权限。
enum DemoRoute: Equatable {
    case school, preview, invalid

    static func resolve(_ account: String, _ input: String) -> Self {
        guard account.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == "tgyou-demo"
        else { return .school }
        return input == "CampusDemo" ? .preview : .invalid
    }
}

/// 所有内容均为合成示例。离开全屏演示后销毁，不使用正式仓库和持久化。
@Observable final class DemoSession {
    let liveSchool: Bool

    init(liveSchool: Bool = false) {
        self.liveSchool = liveSchool
    }

    func usesSchool(_ id: Int) -> Bool {
        liveSchool && [0, 6, 7].contains(id)
    }

    var order = ""
    var hidden = 0
    var theme = AppTheme.system
    var notes = [String: String]()
    var skipped = Set<String>()
    var extra = [String]()
    var booking: String?
    var checkedIn = false
    var balance = 20
    var laundry = ""
    var reminder = true
    var minutes = 20
    var focusEnd: Date?
    var friendAdded = false
    var dorm = "示例公寓 A"
    var courses: [String] { ["高等数学", "大学英语", "程序设计"] + extra }

    func cancelBooking() {
        booking = nil
        checkedIn = false
    }

    func wash(_ name: String, cost: Int) {
        guard laundry.isEmpty, cost > 0, cost <= balance else { return }
        balance -= cost
        laundry = name
    }
}

struct DemoCampus: View {
    @Environment(\.dismiss) private var dismiss
    var launchComplete = true
    @State private var session: DemoSession

    init(liveSchool: Bool = false, launchComplete: Bool = true) {
        self.launchComplete = launchComplete
        _session = State(initialValue: DemoSession(liveSchool: liveSchool))
    }

    var body: some View {
        if session.liveSchool {
            MainTabView(launchComplete: launchComplete, previewSession: session)
        } else {
            offlineTabs
        }
    }

    private var offlineTabs: some View {
        VStack(spacing: 0) {
            HStack {
                Label("演示账号 · 仅本机模拟", systemImage: "person.crop.circle")
                    .font(.subheadline.bold())
                Spacer()
                Button("退出演示") { dismiss() }.frame(minHeight: 44)
                    .accessibilityIdentifier("demo.exit")
            }.padding(.horizontal).background(.thinMaterial)
            TabView {
                HomeView(previewSession: session)
                    .tabItem { Label("校园信息", systemImage: "house") }
                NavigationStack { DemoSchedule(session: session) }
                    .tabItem { Label("日程表", systemImage: "calendar") }
                NavigationStack { DemoDiscover(session: session) }
                    .tabItem { Label("发现", systemImage: "sparkles") }
                NavigationStack { profile }
                    .tabItem { Label("我的", systemImage: "person.crop.circle") }
            }
        }
        .id(ObjectIdentifier(session))
        .environment(\.campusTheme, session.theme)
        .preferredColorScheme(session.theme.colorScheme)
        .tint(session.theme.accent)
    }

    private var profile: some View {
        @Bindable var data = session
        return Form {
            Section("演示账号") {
                Text("全部数据为虚构示例。退出后清空，不会产生真实预约、支付或通知。")
                Button("重置演示数据") { session = DemoSession(liveSchool: session.liveSchool) }
            }
            Section("上课提醒") {
                Toggle("开启提醒", isOn: $data.reminder)
                if data.reminder {
                    Stepper("提前 \(data.minutes) 分钟", value: $data.minutes, in: 5...60, step: 5)
                    ForEach(data.courses, id: \.self) { Text($0 + " · 提前提醒") }
                }
            }
            Picker("外观", selection: $data.theme) {
                ForEach(AppTheme.allCases) { Text($0.label).tag($0) }
            }
            LabeledContent("运行环境", value: "离线演示")
            LabeledContent("作者", value: "Hitman")
        }.navigationTitle("我的")
    }
}

struct DemoCards: View {
    let session: DemoSession
    var body: some View {
        if !session.liveSchool {
            NavigationLink { DemoSchedule(session: session).toolbar(.visible, for: .navigationBar) } label: {
            card("calendar", "今日日程", session.courses.prefix(2).joined(separator: " · "))
        }.buttonStyle(.plain)
        }
        NavigationLink { DemoPower(session: session).toolbar(.visible, for: .navigationBar) } label: {
            card("bolt.fill", "宿舍电费", session.dorm + " · 余量 \(session.dorm.hasSuffix("A") ? 86 : 42) 度")
        }.buttonStyle(.plain)
    }

    private func card(_ icon: String, _ title: String, _ detail: String) -> some View {
        HStack(spacing: 16) {
            Image(systemName: icon).font(.title).foregroundStyle(Color.accentColor)
            VStack(alignment: .leading) {
                Text(title).font(.headline)
                Text(detail).foregroundStyle(.secondary)
            }
            Spacer()
            Image(systemName: "chevron.right").foregroundStyle(.secondary)
        }.padding(18).campusCard()
    }
}

struct DemoPower: View {
    @Bindable var session: DemoSession
    @State private var guide = false
    var body: some View {
        Form {
            Picker("宿舍", selection: $session.dorm) {
                ForEach(["示例公寓 A","示例公寓 B"], id: \.self) { Text($0) }
            }
            Text(session.dorm.hasSuffix("A") ? "86 度" : "42 度").font(.largeTitle.bold())
            Section("近 7 天日均 · 1.0 度") {
                Chart {
                    ForEach(0..<7, id: \.self) { i in
                        LineMark(x: .value("日期", Date.now.addingTimeInterval(Double(i-6)*86400), unit: .day),
                                 y: .value("用电", [1.2,0.8,1.1,0.9,1.4,0.7,0.9][i]))
                    }
                }.frame(height: 190)
            }
            Button("缴费指引") { guide = true }
        }.navigationTitle("宿舍电费")
        .alert("演示 · 不跳转或扣款", isPresented: $guide) {
            Button("知道了") {}
        } message: { Text("企业微信 → 工作台 → 校园一卡通 → 电费缴纳") }
    }
}

import SwiftUI
import UIKit

/// 首页：开屏第一页，只做「今天还剩什么课」「宿舍还有多少电」「常用功能入口」。
///
/// 刻意不堆信息：参照用户给的 XDYou 主页，一屏看完全部摘要，
/// 每张卡点进去才展开细节。所有数字都来自本机已有数据源，
/// 拿不到就明说（例如没绑定电费房间时写「未绑定」，不显示 0 度冒充）。
struct HomeView: View {
    var previewSession: DemoSession? = nil
    @Environment(AppModel.self) private var model

    @State private var power = PowerConfig()
    @State private var now = Date()

    private let ticker = Timer.publish(every: 60, on: .main, in: .common).autoconnect()

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        Text("校园信息")
                        .font(.largeTitle.bold())
                        .padding(.bottom, 4)
                        .accessibilityAddTraits(.isHeader)
                        Spacer()
                        if previewSession?.liveSchool == true && !editing {
                            Text("服务模拟").font(.caption.weight(.medium))
                                .foregroundStyle(.secondary).lineLimit(1)
                                .accessibilityLabel("真实教务，其他服务模拟")
                        }
                        if editing {
                            Button("完成") { editing = false }
                                .buttonStyle(.borderedProminent)
                                .accessibilityIdentifier("campus.done")
                        }
                    }
                    if let previewSession, !previewSession.liveSchool {
                        DemoCards(session: previewSession)
                    } else {
                        agendaCard
                        powerCard
                    }
                    functionGrid
                }
                .padding(.horizontal, 16)
                .padding(.top, 24)
                .padding(.bottom, 24)
            }
            .background { CampusBackdrop() }
            .toolbar(.hidden, for: .navigationBar)
            .scrollDisabled(drag != nil)
            .navigationDestination(item: $selected) { id in
                Group {
                    if let previewSession, id == Self.powerDestination {
                        DemoPower(session: previewSession).campusPage()
                    } else if let previewSession, Self.shortcuts.indices.contains(id), !previewSession.usesSchool(id) {
                        switch id {
                        case 1: SeatListView()
                        case 2: UJingView()
                        case 5: ExpressView(simulated: true)
                        default:
                            DemoService(id: id, session: previewSession)
                                .navigationTitle(Self.shortcuts[id].title + (previewSession.liveSchool ? " · 模拟" : ""))
                                .campusPage()
                        }
                    } else {
                        destination(id)
                    }
                }.toolbar(.visible, for: .navigationBar)
            }
            .onAppear { guard previewSession == nil else { return }; power = PowerStore().load(); now = Date() }
            .onReceive(ticker) { now = $0; guard previewSession == nil else { return }; power = PowerStore().load() }
        }
        .environment(previewSession)
    }

    // MARK: - 今日日程

    private var todayCourses: [CourseBlock] {
        let weekday = Self.mondayBasedWeekday(now)
        return model.currentCourses
            .filter { $0.dayOfWeek == weekday }
            .filter { course in
                guard let time = timeRange(of: course) else { return true }
                return time.end > AgendaBuilder.minutes(of: now)
            }
            .sorted { $0.startPeriod < $1.startPeriod }
    }

    private var agendaCard: some View {
        NavigationLink {
            AgendaView(embedded: true)
        } label: {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    Image(systemName: "calendar")
                        .font(.largeTitle)
                        .campusIcon(size: 46)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(todayCourses.isEmpty ? "今天没有课了" : "今天还有 \(todayCourses.count) 个日程")
                            .font(.title3.weight(.semibold))
                        Text(Self.dayLine(now, week: model.week))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right")
                        .font(.subheadline)
                        .foregroundStyle(.tertiary)
                }

                if todayCourses.isEmpty {
                    Text(model.isLoggedIn ? "没有后续课程。" : "还没有课表，先到「我的」同步一次。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(todayCourses.prefix(3)) { course in
                        courseRow(course)
                    }
                    if todayCourses.count > 3 {
                        Text("还有 \(todayCourses.count - 3) 个")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(20)
            .campusCard(featured: true)
        }
        .buttonStyle(.plain)
    }

    private func courseRow(_ course: CourseBlock) -> some View {
        HStack(spacing: 8) {
            RoundedRectangle(cornerRadius: 2)
                .fill(Color.accentColor)
                .frame(width: 3, height: 30)
            VStack(alignment: .leading, spacing: 1) {
                Text(course.name)
                    .font(.subheadline.weight(.medium))
                    .lineLimit(1)
                Text(course.place)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            if let time = timeRange(of: course) {
                VStack(alignment: .trailing, spacing: 1) {
                    Text(AgendaBuilder.clock(time.start))
                    Text(AgendaBuilder.clock(time.end))
                }
                .font(.caption2.monospacedDigit())
                .foregroundStyle(.secondary)
            }
        }
    }

    // MARK: - 电费

    private static let powerDestination = 9

    private var powerCard: some View {
        Button { selected = Self.powerDestination } label: {
            HStack(spacing: 10) {
                Image(systemName: "bolt.fill")
                    .font(.largeTitle)
                    .campusIcon(size: 46)
                VStack(alignment: .leading, spacing: 2) {
                    Text(previewSession.map { $0.dorm.hasSuffix("A") ? "余额 86" : "余额 42" } ?? (power.battery.isEmpty ? "未读取电费" : "余额 \(power.battery)"))
                        .font(.title3.weight(.semibold))
                    Text(previewSession.map { $0.dorm + " · 模拟数据" } ?? (power.meterAt > 0
                         ? "最后一次读表：\(Self.dayText(power.meterAt))"
                         : (power.bound ? "点进去刷新一次" : "还没绑定宿舍房间")))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.subheadline)
                    .foregroundStyle(.tertiary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(20)
            .campusCard()
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("home.power")
    }

    // MARK: - 功能格子

    @AppStorage("campus.grid.order.v1") private var storedOrder = ""
    private var savedOrder: String {
        get { previewSession?.order ?? storedOrder }
        nonmutating set {
            if let previewSession { previewSession.order = newValue } else { storedOrder = newValue }
        }
    }
    @State private var selected: Int?
    @State private var editing = false
    @State private var wiggleAngle = 0.0
    @Environment(\.scenePhase) private var scenePhase
    private var animatingGrid: Bool { editing && !reduceMotion && scenePhase == .active }
    @AppStorage("campus.grid.hidden.v1") private var storedHidden = 0
    private var hidden: Int {
        get { previewSession?.hidden ?? storedHidden }
        nonmutating set {
            if let previewSession { previewSession.hidden = newValue } else { storedHidden = newValue }
        }
    }
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var drag: GridDrag?

    private struct GridDrag {
        let id: Int
        let offset: CGSize
        let target: Int
    }

    private static let shortcuts: [(title: String, icon: String)] = [
        ("空闲教室", "door.left.hand.open"),
        ("座位预约", "chair.lounge"),
        ("U净", "washer"),
        ("好友课表", "person.2"),
        ("扫一扫", "qrcode.viewfinder"),
        ("快递取件", "shippingbox"),
        ("考试安排", "calendar.badge.clock"),
        ("成绩查询", "chart.bar.doc.horizontal"),
        ("我的待办", "checklist"),
    ]

    @ViewBuilder private func destination(_ id: Int) -> some View {
        switch id {
        case 0: FreeClassroomView()
        case 1: SeatListView()
        case 2: UJingView()
        case 3: FriendsView()
        case 4: ScannerView()
        case 5: ExpressView()
        case 6: ExamView()
        case 7: ScoreView()
        case 8: StudyTodoView()
        case Self.powerDestination: PowerView()
        default: EmptyView()
        }
    }

    private var functionGrid: some View {
        GeometryReader { proxy in
            let step = (proxy.size.width + 10) / 3
            let order = CampusGrid.order(savedOrder)
            let preview = drag.map { CampusGrid.move(order, $0.id, to: $0.target) } ?? order
            // 每个入口占用实际格位，只有拖动中的让位预览使用偏移。
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 10) {
                ForEach(order, id: \.self) { id in
                    let origin = order.firstIndex(of: id) ?? id
                    let lifted = drag?.id == id
                    let index = lifted ? origin : (preview.firstIndex(of: id) ?? origin)
                    tile(id, origin, index, step, order)
                    .scaleEffect(lifted ? 0.95 : 1)
                    .shadow(color: .black.opacity(lifted ? 0.24 : 0), radius: 8)
                    .offset(x: CGFloat(index % 3 - origin % 3) * step,
                            y: CGFloat(index / 3 - origin / 3) * step)
                    .animation(drag == nil ? nil : .snappy(duration: 0.2), value: index)
                    .offset(lifted ? (drag?.offset ?? .zero) : .zero)
                    .zIndex(lifted ? 1 : 0)

                }
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .onChange(of: drag?.id) { _, id in
            if id != nil { editing = true }
        }
        .sensoryFeedback(.impact(weight: .medium), trigger: editing) { _, new in new }
        .task(id: animatingGrid) {
            wiggleAngle = 0
            guard animatingGrid else { return }
            let start = ProcessInfo.processInfo.systemUptime
            while !Task.isCancelled && animatingGrid {
                let elapsed = ProcessInfo.processInfo.systemUptime - start
                wiggleAngle = 1.2 * sin(elapsed * 8 * .pi)
                do { try await Task.sleep(for: .milliseconds(25)) } catch { return }
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { drag = nil; editing = false }
        }
        .onDisappear { drag = nil; editing = false }
    }

    @ViewBuilder private func tile(_ id: Int, _ origin: Int, _ index: Int,
                                   _ step: CGFloat, _ order: [Int]) -> some View {
        let item = Self.shortcuts[id]
        let mask = 1 << id
        if hidden & mask != 0 {
            Button {
                hidden &= ~mask
            } label: {
                VStack {
                    Image(systemName: "plus").font(.title2)
                    Text("恢复" + item.title).font(.caption)
                }
                .frame(width: step - 10, height: step - 10)
                .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 18))
            }
            .accessibilityIdentifier("campus.restore.\(id)")
        } else {
            VStack(spacing: 8) {
                Image(systemName: item.icon)
                    .font(.system(size: 36))
                    .campusIcon(size: 44)
                Text(item.title)
                    .font(.system(size: 17, weight: .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .padding(.horizontal, 4)
            .frame(width: step - 10, height: step - 10)
            .campusCard(radius: 18)
            .rotationEffect(.degrees(animatingGrid && drag?.id != id ? wiggleAngle : 0))
            .animation(nil, value: animatingGrid)
            .contentShape(Rectangle())
            .overlay {
                ShortcutTouchSurface(tap: { if !editing { selected = id } }) { delta, finished in
                    if let delta {
                        let point = CampusGrid.position(origin, delta, step)
                        if finished {
                            if drag?.id == id { save(order, id, point.target) }
                        } else {
                            drag = GridDrag(id: id, offset: point.offset, target: point.target)
                        }
                    }
                    if finished && drag?.id == id { drag = nil }
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(item.title)
            .accessibilityIdentifier("campus.shortcut.\(id)")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { if !editing { selected = id } }
            .accessibilitySortPriority(Double(9 - index))
            .accessibilityAdjustableAction { direction in
                save(order, id, origin + (direction == .increment ? 1 : -1))
            }
            .overlay(alignment: .topTrailing) {
                if editing {
                    Button { hidden |= mask } label: {
                        Image(systemName: "minus.circle.fill")
                            .font(.title2).symbolRenderingMode(.palette)
                            .foregroundStyle(Color.primary, Color(uiColor: .secondarySystemGroupedBackground))
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("移除" + item.title)
                    .accessibilityIdentifier("campus.remove.\(id)")
                    .offset(x: 12, y: -12)
                }
            }
        }
    }

    private func save(_ order: [Int], _ id: Int, _ target: Int) {
        savedOrder = CampusGrid.move(order, id, to: target).map(String.init).joined(separator: ",")
    }

    // MARK: - 工具

    /// 某节课的开始/结束分钟数；节次超出作息表时返回 nil（不编时间）。
    private func timeRange(of course: CourseBlock) -> (start: Int, end: Int)? {
        let times = model.periodTimes
        let first = course.startPeriod - 1
        let last = course.endPeriod - 1
        guard first >= 0, first < times.count, last >= 0, last < times.count else { return nil }
        let start = times[first].startHour * 60 + times[first].startMinute
        let end = times[last].endHour * 60 + times[last].endMinute
        return (start, end)
    }

    /// Calendar 的 weekday 是 1=周日；课表用 1=周一。
    static func mondayBasedWeekday(_ date: Date, calendar: Calendar = .current) -> Int {
        let weekday = calendar.component(.weekday, from: date)
        return (weekday + 5) % 7 + 1
    }

    static func dayLine(_ date: Date, week: Int) -> String {
        let calendar = Calendar.current
        let month = calendar.component(.month, from: date)
        let day = calendar.component(.day, from: date)
        let weekday = mondayBasedWeekday(date, calendar: calendar)
        let names = ["周一", "周二", "周三", "周四", "周五", "周六", "周日"]
        let name = names[max(0, min(names.count - 1, weekday - 1))]
        let weekText = week > 0 ? " 第 \(week) 周" : ""
        return "\(month)月\(day)日 \(name)\(weekText)"
    }

    static func dayText(_ millis: Int64) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: Date(timeIntervalSince1970: Double(millis) / 1000))
    }
}

enum CampusGrid {
    static func order(_ saved: String) -> [Int] {
        let ids = saved.split(separator: ",").compactMap { Int($0) }
        return ids.count == 9 && Set(ids) == Set(0..<9) ? ids : Array(0..<9)
    }

    static func move(_ order: [Int], _ id: Int, to target: Int) -> [Int] {
        guard order.indices.contains(target), let from = order.firstIndex(of: id) else { return order }
        var result = order
        result.remove(at: from)
        result.insert(id, at: target)
        return result
    }

    static func position(_ origin: Int, _ delta: CGSize, _ step: CGFloat) -> (offset: CGSize, target: Int) {
        guard step > 0 else { return (.zero, origin) }
        let col = CGFloat(origin % 3), row = CGFloat(origin / 3)
        let x = min(2, max(0, col + delta.width / step))
        let y = min(2, max(0, row + delta.height / step))
        return (CGSize(width: (x-col)*step, height: (y-row)*step), Int(y.rounded())*3 + Int(x.rounded()))
    }
}

/// 普通滑动交给首页滚动视图。长按成立后才开始跟踪位移。
private struct ShortcutTouchSurface: UIViewRepresentable {
    let tap: () -> Void
    let update: (CGSize?, Bool) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        let press = UILongPressGestureRecognizer(target: context.coordinator,
                                                 action: #selector(Coordinator.handle(_:)))
        press.minimumPressDuration = 0.38
        press.allowableMovement = 10
        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.openTile))
        tap.require(toFail: press)
        view.addGestureRecognizer(tap)
        view.addGestureRecognizer(press)
        return view
    }

    func updateUIView(_ view: UIView, context: Context) {
        context.coordinator.surface = self
    }

    @MainActor final class Coordinator: NSObject {
        var surface: ShortcutTouchSurface
        private var start: CGPoint?

        init(_ surface: ShortcutTouchSurface) { self.surface = surface }
        @objc func openTile() { surface.tap() }

        @objc func handle(_ press: UILongPressGestureRecognizer) {
            let point = press.location(in: nil)
            switch press.state {
            case .began:
                start = point
                surface.update(.zero, false)
            case .changed, .ended:
                guard let origin = start else { return }
                let ended = press.state == .ended
                if ended { start = nil }
                surface.update(CGSize(width: point.x - origin.x, height: point.y - origin.y), ended)
            case .cancelled, .failed:
                if start != nil { start = nil; surface.update(nil, true) }
            default: break
            }
        }
    }
}

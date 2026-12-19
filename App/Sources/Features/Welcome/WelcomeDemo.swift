import SwiftUI

/// 引导中的示例只在本地绘制，不发起登录、预约或通知请求。
struct WelcomeDemo: View {
    let step: WelcomeStep
    let active: Bool
    let weekend: Bool
    let weeks: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var stage = 0

    private var title: String {
        switch step {
        case .intro: return "今日日程"
        case .teaching: return "教务同步"
        case .services: return "校园服务"
        case .preferences: return "共 \(weeks) 周"
        case .ready: return "上课提醒"
        }
    }

    var body: some View {
        ZStack {
            Circle().fill(Color.purple.opacity(0.12)).frame(width: 220, height: 220)
            Circle().stroke(Color.campusViolet.opacity(0.16), style: StrokeStyle(lineWidth: 1, dash: [4, 6]))
                .frame(width: 270, height: 270)
                .rotationEffect(.degrees(stage > 0 ? 18 : 0))
            VStack(spacing: 18) {
                HStack {
                    Label(title, systemImage: step.icon).font(.headline)
                    Spacer()
                    Text("示例").font(.caption).foregroundStyle(.secondary)
                }
                switch step {
                case .intro:
                    course("高等数学", time: "08:00", room: "第一教学楼", color: Color.campusViolet, index: 1)
                    course("大学英语", time: "10:00", room: "第二教学楼", color: .teal, index: 2)
                case .teaching:
                    HStack {
                        Image(systemName: "building.columns.fill")
                        ForEach(1...3, id: \.self) { index in
                            Capsule().fill(Color.campusViolet.opacity(stage >= index ? 1 : 0.15))
                                .frame(height: 5)
                        }
                        Image(systemName: "calendar")
                    }
                    .font(.title).foregroundStyle(Color.campusViolet)
                    ProgressView(value: Double(min(stage, 3)), total: 3)
                    Text(stage >= 3 ? "课表已导入" : "正在同步课程").font(.subheadline)
                case .services:
                    Grid(horizontalSpacing: 18, verticalSpacing: 18) {
                        GridRow {
                            service("空闲教室", "door.left.hand.open", Color.campusViolet, 1)
                            service("图书馆", "books.vertical.fill", .orange, 2)
                        }
                        GridRow {
                            service("宿舍电量", "bolt.fill", .green, 3)
                            service("U净", "drop.fill", .cyan, 4)
                        }
                    }
                case .preferences:
                    timetable
                case .ready:
                    Image(systemName: "bell.badge.fill")
                        .font(.system(size: 42)).foregroundStyle(Color.campusViolet)
                        .rotationEffect(.degrees(stage == 1 ? -15 : stage == 2 ? 12 : 0))
                    Text("还有 10 分钟上课").font(.headline)
                    Text("高等数学 · 第一教学楼").font(.subheadline).foregroundStyle(.secondary)
                        .reveal(stage >= 2)
                }
            }
            .padding(20)
            .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 26))
            .shadow(color: Color.campusViolet.opacity(0.13), radius: 18, y: 10)
            .padding(.horizontal, 8)
            .scaleEffect(stage > 0 ? 1 : 0.94)
        }
        .accessibilityElement(children: .combine)
        .task(id: [active, reduceMotion]) {
            guard active else { stage = 0; return }
            guard !reduceMotion else { stage = 4; return }
            for index in 1...4 {
                do { try await Task.sleep(for: .milliseconds(index == 1 ? 160 : 300)) }
                catch { return }
                withAnimation(.spring(duration: 0.42, bounce: 0.18)) { stage = index }
            }
        }
    }

    private func course(_ name: String, time: String, room: String, color: Color, index: Int) -> some View {
        HStack(spacing: 12) {
            Capsule().fill(color).frame(width: 4)
            VStack(alignment: .leading, spacing: 4) {
                Text(name).font(.headline)
                Text(room).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Text(time).font(.headline.monospacedDigit()).foregroundStyle(color)
        }
        .fixedSize(horizontal: false, vertical: true)
        .reveal(stage >= index)
    }

    private func service(_ name: String, _ icon: String, _ color: Color, _ index: Int) -> some View {
        VStack(spacing: 7) {
            Image(systemName: icon).font(.title3).foregroundStyle(color)
                .frame(width: 44, height: 44).background(color.opacity(0.12), in: Circle())
            Text(name).font(.subheadline)
        }
        .frame(maxWidth: .infinity)
        .reveal(stage >= index)
    }

    private var timetable: some View {
        let days = ["一", "二", "三", "四", "五", "六", "日"]
        return HStack(spacing: 5) {
            ForEach(0..<(weekend ? 7 : 5), id: \.self) { day in
                VStack(spacing: 6) {
                    Text(days[day]).font(.caption.bold())
                    ForEach(0..<3, id: \.self) { row in
                        RoundedRectangle(cornerRadius: 6)
                            .fill(cellColor(day, row))
                            .frame(height: 30)
                    }
                }
            }
        }
        .animation(reduceMotion ? nil : .smooth, value: weekend)
    }

    private func cellColor(_ day: Int, _ row: Int) -> Color {
        guard stage > row, (day + row) % 3 != 1 else { return .secondary.opacity(0.09) }
        return (day.isMultiple(of: 2) ? Color.campusViolet : Color.teal).opacity(0.6)
    }
}

private extension View {
    func reveal(_ visible: Bool) -> some View {
        opacity(visible ? 1 : 0).offset(y: visible ? 0 : 12)
    }
}

import SwiftUI

/// 引导中的示例只在本地绘制，不发起登录、预约或通知请求。
struct WelcomeDemo: View {
    @Environment(\.campusTheme) private var theme
    let step: WelcomeStep
    let active: Bool
    let weekend: Bool
    let weeks: Int
    let minutes: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var stage = 0

    private var title: String {
        switch step {
        case .intro: return "今日日程"
        case .teaching: return "教务同步"
        case .services: return "图书馆选座"
        case .preferences: return "共 \(weeks) 周"
        case .ready: return "上课提醒"
        }
    }

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(theme.accent.opacity(0.11))
                .frame(width: 302, height: 180)
                .rotationEffect(.degrees(stage > 0 ? -5 : 0))
                .offset(y: 3)
            VStack(spacing: 15) {
                HStack(spacing: 8) {
                    Image(systemName: step.icon).foregroundStyle(theme.accent)
                    Text(title).font(.headline).contentTransition(.numericText())
                    Spacer()
                    Text("示例").font(.caption).foregroundStyle(.secondary)
                }
                switch step {
                case .intro:
                    course("高等数学", time: "08:20", room: "一公教 · A201", index: 1)
                    course("大学英语", time: "10:20", room: "二公教 · B302", index: 2)
                case .teaching:
                    HStack {
                        Image(systemName: "building.columns.fill")
                        ForEach(1...3, id: \.self) { index in
                            Capsule().fill(theme.accent.opacity(stage >= index ? 1 : 0.12))
                                .frame(height: 5)
                        }
                        Image(systemName: stage >= 3 ? "checkmark.circle.fill" : "calendar")
                            .contentTransition(.symbolEffect(.replace))
                    }
                    .font(.title).foregroundStyle(theme.accent)
                    HStack(spacing: 6) {
                        ForEach(["课表", "成绩", "考试"], id: \.self) { name in
                            Text(name).font(.subheadline.weight(.medium))
                                .frame(maxWidth: .infinity, minHeight: 36)
                                .background(theme.accent.opacity(0.1), in: RoundedRectangle(cornerRadius: 10))
                        }
                    }
                    .reveal(stage >= 3)
                case .services:
                    seats
                case .preferences:
                    timetable
                case .ready:
                    reminder
                }
            }
            .padding(18)
            .campusCard(radius: 26)
            .shadow(color: theme.accent.opacity(0.13), radius: 18, y: 10)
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

    private func course(_ name: String, time: String, room: String, index: Int) -> some View {
        let color = CoursePalette.color(for: name)
        return HStack(spacing: 10) {
            Capsule().fill(color).frame(width: 4, height: 33)
            VStack(alignment: .leading, spacing: 2) {
                Text(name).font(.subheadline.bold())
                Text(room).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Text(time).font(.headline.monospacedDigit())
        }
        .padding(.horizontal, 12).padding(.vertical, 6)
        .background(color.opacity(0.13), in: RoundedRectangle(cornerRadius: 12))
        .reveal(stage >= index)
    }

    private var seats: some View {
        VStack(spacing: 10) {
            HStack {
                Text("2F").foregroundStyle(theme.accent).bold()
                Text("文学借阅区")
                Spacer()
                Text(stage >= 3 ? "选中 08 号" : "挑个座位")
                    .foregroundStyle(.secondary)
            }
            .font(.subheadline)
            ForEach(0..<2, id: \.self) { row in
                HStack(spacing: 10) {
                    ForEach(1...6, id: \.self) { column in
                        let number = row * 6 + column
                        let selected = number == 8 && stage >= 3
                        let occupied = [2, 5, 9, 12].contains(number)
                        Image(systemName: selected ? "checkmark.circle.fill" : "chair.fill")
                            .font(.title3)
                            .foregroundStyle(occupied ? Color.secondary.opacity(0.35) : theme.accent)
                            .frame(maxWidth: .infinity, minHeight: 32)
                            .background(theme.accent.opacity(selected ? 0.2 : 0), in: RoundedRectangle(cornerRadius: 9))
                            .scaleEffect(selected && stage == 3 ? 1.2 : 1)
                    }
                }
                .reveal(stage > row)
            }
        }
    }

    private var reminder: some View {
        VStack(spacing: 14) {
            Image(systemName: "bell.badge.fill")
                .font(.system(size: 36)).foregroundStyle(theme.accent)
                .rotationEffect(.degrees(stage == 1 ? -15 : stage == 2 ? 12 : 0))
            VStack(alignment: .leading, spacing: 5) {
                Text(minutes == 0 ? "上课啦" : "还有 \(minutes) 分钟上课").font(.headline)
                Text("高等数学 · 一公教 A201").font(.subheadline).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .background(theme.accent.opacity(0.1), in: RoundedRectangle(cornerRadius: 14))
            .reveal(stage >= 2)
        }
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
        return theme.accent.opacity(day.isMultiple(of: 2) ? 0.6 : 0.38)
    }
}

private extension View {
    func reveal(_ visible: Bool) -> some View {
        opacity(visible ? 1 : 0).offset(y: visible ? 0 : 12)
    }
}

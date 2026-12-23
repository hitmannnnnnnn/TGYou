import SwiftUI

struct DemoSchedule: View {
    @Bindable var session: DemoSession
    var friend: String? = nil
    @State private var week = 1
    @State private var title = ""

    var body: some View {
        List {
            Stepper("第 \(week) 周", value: $week, in: 1...18)
            ForEach(session.courses.indices, id: \.self) { i in
                courseRow(i)
            }
            if friend == nil {
                Section("添加课程") {
                    TextField("课程名称", text: $title)
                    let clean = title.trimmingCharacters(in: .whitespacesAndNewlines)
                    Button("添加到示例课表") {
                        session.extra.append(clean)
                        title = ""
                    }.disabled(clean.isEmpty || session.courses.contains(clean))
                }
            }
        }.navigationTitle(friend ?? "日程表")
    }

    private func courseRow(_ i: Int) -> some View {
        let name = session.courses[i]
        let key = "\(week)/\(name)"
        let days = ["一", "二", "三", "四", "五"]
        let day = days[(i + (friend == nil ? 0 : 2)) % 5]
        let time = i.isMultiple(of: 2) ? "08:20" : "10:20"
        let note = Binding<String>(get: { session.notes[name] ?? "" }, set: { session.notes[name] = $0 })
        return NavigationLink {
            Form {
                Text("第 \(week) 周 · 示例教学楼 A\(201+i)")
                if friend == nil {
                    TextField("课程笔记", text: note, axis: .vertical)
                    Button(session.skipped.contains(key) ? "恢复本周课程" : "本周停课") {
                        if session.skipped.contains(key) { session.skipped.remove(key) }
                        else { session.skipped.insert(key) }
                    }
                }
            }.navigationTitle(name)
        } label: {
            VStack(alignment: .leading) {
                Text(name).font(.headline)
                if friend == nil && session.skipped.contains(key) {
                    Text("本周停课")
                } else {
                    Text("周\(day) · \(time) · A\(201 + i)")
                        .foregroundStyle(.secondary)
                }
            }
        }
    }
}

struct DemoDiscover: View {
    let session: DemoSession
    @Environment(AppModel.self) private var model
    @State private var duration = 25
    var body: some View {
        List {
            let titles = session.liveSchool ? model.currentCourses.map { $0.name } : session.courses
            NavigationLink("本周课程统计") {
                List {
                    LabeledContent("课程", value: "\(titles.count) 门")
                    ForEach(titles.indices, id: \.self) { Text(titles[$0]) }
                }.navigationTitle("课程统计")
            }
            Section("专注计时") {
                Picker("分钟", selection: $duration) {
                    ForEach([15,25,45], id: \.self) { Text("\($0)") }
                }.pickerStyle(.segmented).disabled(session.focusEnd != nil)
                if let until = session.focusEnd {
                    Text(timerInterval: until.addingTimeInterval(-Double(duration) * 60)...until, countsDown: true)
                        .font(.largeTitle.monospacedDigit())
                    Button("重置") { session.focusEnd = nil }
                } else {
                    Button("开始") { session.focusEnd = Date.now.addingTimeInterval(Double(duration)*60) }
                }
            }
            MealDraw()
            NavigationLink("学习通") { DemoAssignments().navigationTitle("学习通作业") }
            NavigationLink("考研院校库") { DemoCatalog().navigationTitle("考研院校库") }
        }.navigationTitle("发现")
    }
}

private struct DemoCatalog: View {
    @State private var query = ""
    var body: some View {
        List(["示例工科大学","示例师范大学"].filter { query.isEmpty || $0.contains(query) }, id: \.self) { name in
            NavigationLink(name) {
                List { Text(name.contains("工科") ? "计算机科学与技术" : "教育学") }
                    .navigationTitle("示例专业")
            }
        }.searchable(text: $query, prompt: "搜索示例院校")
    }
}

struct DemoAssignments: View {
    var body: some View {
        List {
            Section("学习通 · 待提交") {
                LabeledContent("程序设计 · 数组练习", value: "剩余 6 小时")
                LabeledContent("高等数学 · 积分", value: "剩余 2 天")
            }
        }
    }
}

struct DemoService: View {
    let id: Int
    @Bindable var session: DemoSession
    @State private var term = 1
    @ViewBuilder var body: some View {
        switch id {
        case 0: DemoRooms()
        case 1: DemoSeats(session: session)
        case 2: DemoWater(session: session)
        case 3:
            List {
                NavigationLink("示例同学 A") { DemoSchedule(session: session, friend: "示例同学 A") }
                if session.friendAdded {
                    NavigationLink("示例同学 B") { DemoSchedule(session: session, friend: "示例同学 B") }
                }
                Button(session.friendAdded ? "移除同学 B" : "添加示例同学 B") { session.friendAdded.toggle() }
            }
        case 4:
            List {
                Section("模拟扫码 · 不调用相机") {
                    NavigationLink("识别自习座位") { DemoSeats(session: session).navigationTitle("座位预约") }
                    NavigationLink("识别洗衣机") { DemoWater(session: session).navigationTitle("U净") }
                }
            }
        case 5: DemoParcels()
        case 6:
            List {
                LabeledContent("高等数学 · A201", value: "3 天后 08:20")
                LabeledContent("程序设计 · B302", value: "6 天后 10:20")
            }
        case 7:
            List {
                Picker("学期", selection: $term) {
                    Text("第一学期").tag(1)
                    Text("第二学期").tag(2)
                }
                LabeledContent("大学英语", value: term == 1 ? "86" : "90")
                LabeledContent("高等数学", value: term == 1 ? "92" : "88")
            }
        default: DemoAssignments()
        }
    }
}

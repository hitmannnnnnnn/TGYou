import SwiftUI

struct DemoRooms: View {
    @State private var campus = "东区"
    @State private var building = "A"
    @State private var periods: Set<Int> = [1]
    @State private var query = ""
    var body: some View {
        List {
            Picker("校区", selection: $campus) {
                Text("东区").tag("东区")
                Text("西区").tag("西区")
            }
            Picker("教学楼", selection: $building) {
                Text("第一教学楼").tag("A")
                Text("第二教学楼").tag("B")
            }
            Section("选择节次") {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 5)) {
                    ForEach(1...10, id: \.self) { n in
                        Button {
                            if periods.contains(n) { periods.remove(n) } else { periods.insert(n) }
                        } label: {
                            Text("\(n)").frame(maxWidth: .infinity, minHeight: 40)
                                .background(periods.contains(n) ? Color.accentColor.opacity(0.25) : Color.clear,
                                            in: RoundedRectangle(cornerRadius: 10))
                        }.buttonStyle(.plain)
                    }
                }
            }
            Section("所选节次均空闲") {
                let rooms = (1...8).filter { room in
                    let name = building + String(100 + room)
                    return (query.isEmpty || name.localizedCaseInsensitiveContains(query))
                        && !periods.contains(where: { (room + $0 + (campus == "东区" ? 0 : 1)) % 4 == 0 })
                }
                if rooms.isEmpty { Text("没有匹配的示例教室") }
                ForEach(rooms, id: \.self) { n in
                    LabeledContent(campus + " · " + building + String(100 + n), value: "\(30 + 5*n) 座")
                }
            }
        }.searchable(text: $query, prompt: "教室编号")
    }
}

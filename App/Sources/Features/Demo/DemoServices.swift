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

struct DemoSeats: View {
    let session: DemoSession
    @State private var room = "语言阅览区"
    @State private var time = "09:00–11:00"
    @State private var seat = 0
    var body: some View {
        Form {
            if let booking = session.booking {
                Section("我的预约 · 模拟") {
                    Text(booking)
                    Button(session.checkedIn ? "已模拟签到" : "模拟扫码签到") {
                        session.checkedIn = true
                    }.disabled(session.checkedIn)
                    Button("取消模拟预约", role: .destructive) { session.cancelBooking() }
                }
            } else {
                Picker("阅览区", selection: $room) {
                    ForEach(["语言阅览区","文学阅览区"], id: \.self) { Text($0) }
                }
                Picker("时段", selection: $time) {
                    ForEach(["09:00–11:00","14:00–16:00"], id: \.self) { Text($0) }
                }
                Section("座位图") {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 4)) {
                        ForEach(1...16, id: \.self) { n in
                            Button(String(format: "%03d", n)) { seat = n }
                                .buttonStyle(.borderedProminent)
                                .tint(seat == n ? Color.accentColor : Color.secondary)
                                .disabled(n.isMultiple(of: 3))
                        }
                    }
                }
                Button("模拟提交预约") {
                    session.booking = "\(room) · \(time) · \(seat) 号"
                }.disabled(seat == 0)
            }
        }
    }
}

struct DemoWater: View {
    let session: DemoSession
    @State private var mode = 3
    @State private var soap = false
    @State private var amount = 2
    @State private var running = Set<String>()
    var body: some View {
        Form {
            Section("模拟余额 · 不产生实际扣款") {
                LabeledContent("余额", value: "\(session.balance) 元")
                Picker("充值金额", selection: $amount) {
                    ForEach([2,10,20], id: \.self) { Text("\($0) 元") }
                }
                Button("模拟充值") { session.balance += amount }
            }
            Section("洗衣") {
                if session.laundry.isEmpty {
                    Picker("模式", selection: $mode) {
                        Text("标准洗 · 3 元").tag(3)
                        Text("小件洗 · 2 元").tag(2)
                    }
                    Toggle("洗衣液 · 1 元", isOn: $soap)
                    let cost = mode + (soap ? 1 : 0)
                    Button("模拟下单 · \(cost) 元") {
                        session.wash(mode == 3 ? "标准洗" : "小件洗", cost: cost)
                    }.disabled(cost > session.balance)
                } else {
                    Text("模拟运行中 · " + session.laundry)
                    Button("结束模拟订单") { session.laundry = "" }
                }
            }
            Section("模拟设备 · 不连接硬件") {
                ForEach(["洗澡","饮水","吹风机"], id: \.self) { item in
                    DisclosureGroup(item) {
                        Text(item == "洗澡" ? "示例浴室 · 8 个空位" : "示例设备 · 可用")
                        Button(running.contains(item) ? "模拟结束" : "模拟扫码启动") {
                            if running.contains(item) { running.remove(item) } else { running.insert(item) }
                        }
                    }
                }
            }
        }
    }
}

struct DemoParcels: View {
    @State private var platform = "拼多多"
    @State private var enlarged = false
    var body: some View {
        List {
            Picker("平台", selection: $platform) {
                ForEach(["拼多多","淘宝","京东","顺丰"], id: \.self) { Text($0) }
            }.pickerStyle(.segmented)
            Button { enlarged.toggle() } label: {
                VStack(spacing: 14) {
                    Image(systemName: "shippingbox").font(.largeTitle)
                    Text("DEMO").font(enlarged ? .system(size: 68, weight: .bold) : .title)
                    Text(enlarged ? "轻点收起" : "轻点放大")
                }.frame(maxWidth: .infinity).padding()
            }
            Section("包裹详情") {
                Text(platform + " · 示例驿站 · 待取件")
                Text("演示占位符，无法扫码或取件。").foregroundStyle(.secondary)
            }
        }
    }
}

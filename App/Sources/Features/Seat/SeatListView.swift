import Combine
import SwiftUI

/// 座位预约：先看有没有学习通登录态，再列房间。
struct SeatListView: View {
    @Environment(DemoSession.self) private var demo: DemoSession?
    @State private var rooms: [SeatRoom] = []
    @State private var errorText: String?
    @State private var loading = false
    @State private var day = SeatBookingDay.today
    @State private var reference = Date()
    @Environment(\.scenePhase) private var scenePhase
    @State private var hasSession = false
    @State private var bookingRoom: SeatRoom?
    @State private var requestID = UUID()

    @ScaledMetric(relativeTo: .headline) private var floorWidth: CGFloat = 40
    private let columnGap: CGFloat = 10

    private var dayText: String { day.key(at: reference) }

    var body: some View {
        List {
            Section {
                HStack(spacing: 4) {
                    ForEach(SeatBookingDay.allCases, id: \.self) { option in
                        let selected = day == option
                        Button {
                            day = option
                        } label: {
                            Text(option.title)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(selected ? Color.campusViolet : Color.secondary)
                                .frame(maxWidth: .infinity, minHeight: 34)
                                .background(Color.campusViolet.opacity(selected ? 0.16 : 0), in: Capsule())
                                .frame(minHeight: 44)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(selected ? .isSelected : [])
                    }
                }
                .padding(.horizontal, 5)
                .background { CampusRowBackground().clipShape(Capsule()) }
                .listRowInsets(EdgeInsets())
                .onChange(of: day) { _, _ in load() }
            }
            .listRowBackground(Color.clear)

            if !hasSession && demo == nil {
                Section {
                    Label("需要先在「学习通」里登录", systemImage: "person.badge.key")
                        .font(.footnote)
                        .foregroundStyle(.orange)
                    NavigationLink {
                        XuexitongView()
                    } label: {
                        Label("打开学习通登录", systemImage: "graduationcap")
                    }
                } footer: {
                    Text("登录成功后回到这一页，会自动带上登录态。")
                }
                .listRowBackground(CampusRowBackground())
            }

            if loading {
                Section {
                    HStack {
                        ProgressView()
                        Text("正在读取房间…").font(.footnote)
                    }
                }
                .listRowBackground(CampusRowBackground())
            }

            if let errorText {
                Section {
                    Label(errorText, systemImage: "exclamationmark.triangle")
                        .font(.footnote)
                        .foregroundStyle(.red)
                }
                .listRowBackground(CampusRowBackground())
            }

            if hasSession {
                Section {
                    NavigationLink {
                        MyReservesView()
                    } label: {
                        Label("我的预约", systemImage: "list.bullet.clipboard")
                    }
                }
                .listRowBackground(CampusRowBackground())
            }

            if hasSession && !rooms.isEmpty {
                Section {
                    ForEach(rooms) { room in
                        roomRow(room)
                    }
                } header: {
                    Text("可预约区域（\(rooms.count)）")
                }
                .listRowBackground(CampusRowBackground())
            } else if hasSession && !loading && errorText == nil {
                Section {
                    ContentUnavailableView(
                        "这一天没有可预约区域",
                        systemImage: "chair.lounge",
                        description: Text("换个日期试试")
                    )
                }
                .listRowBackground(CampusRowBackground())
            }
        }
        .campusPage()
        .navigationTitle(demo?.liveSchool == true ? "座位预约 · 模拟" : "座位预约")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $bookingRoom) { room in
            SeatBookingSheet(room: room, day: dayText)
        }
        .refreshable { load() }
        .task { load() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { checkDay() }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in
            checkDay()
        }
    }

    private func checkDay() {
        guard dayText != day.key(at: Date()) else { return }
        bookingRoom = nil
        load()
    }

    // MARK: - 行与空位

    @ViewBuilder
    private func roomRow(_ room: SeatRoom) -> some View {
        let separatorInset = floorWidth + columnGap
        Button {
            guard dayText == day.key(at: Date()) else { checkDay(); return }
            bookingRoom = room
        } label: {
            let parts = SeatRoom.displayParts(room.name)
            HStack(spacing: columnGap) {
                Text(parts.floor ?? "")
                    .font(.title3.bold().monospacedDigit())
                    .foregroundStyle(Color.campusViolet)
                    .frame(width: floorWidth, height: 40)
                    .background(Color.campusViolet.opacity(0.10), in: RoundedRectangle(cornerRadius: 11))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                VStack(alignment: .leading, spacing: 4) {
                    Text(parts.area).font(.headline)
                    if !room.openText.isEmpty || room.capacity > 0 {
                        let details = [
                            room.openText,
                            room.capacity > 0 ? "共 \(room.capacity) 座" : ""
                        ].filter { !$0.isEmpty }
                        Text(details.joined(separator: "  ·  "))
                            .font(.footnote.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.vertical, 6)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("seat.room." + room.id)
        .alignmentGuide(.listRowSeparatorLeading) { _ in separatorInset }
    }

    private func load() {
        reference = Date()
        if demo != nil {
            hasSession = true
            rooms = ["二楼 · 示例阅览区", "三楼 · 示例自习区"].enumerated().map { index, name in
                SeatRoom(id: "demo-\(index)", name: name, openText: "08:00–22:00", capacity: 48, available: 36)
            }
            return
        }
        let revision = UUID()
        requestID = revision
        loading = true
        errorText = nil
        rooms = []
        hasSession = XuexitongCookieBridge.hasSession()

        guard hasSession else {
            loading = false
            rooms = []
            return
        }

        let day = dayText
        Task {
            do {
                let fetched = try await SeatAPI.fetchRooms(day: day)
                guard requestID == revision else { return }
                rooms = fetched
            } catch {
                guard requestID == revision else { return }
                errorText = (error as? LocalizedError)?.errorDescription ?? "读取失败"
                rooms = []
            }
            guard requestID == revision else { return }
            loading = false
        }
    }
}

#Preview {
    NavigationStack { SeatListView() }
}

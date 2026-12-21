import Combine
import SwiftUI

/// 座位预约：先看有没有学习通登录态，再列房间。
struct SeatListView: View {
    @State private var rooms: [SeatRoom] = []
    @State private var errorText: String?
    @State private var loading = false
    @State private var day = SeatBookingDay.today
    @State private var reference = Date()
    @Environment(\.scenePhase) private var scenePhase
    @State private var hasSession = false
    @State private var bookingRoom: SeatRoom?
    @State private var requestID = UUID()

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
                                .font(.headline)
                                .foregroundStyle(selected ? Color.campusViolet : Color.secondary)
                                .frame(maxWidth: .infinity, minHeight: 44)
                                .background(Color.campusViolet.opacity(selected ? 0.16 : 0), in: Capsule())
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(selected ? .isSelected : [])
                    }
                }
                .padding(4)
                .background(Color.secondary.opacity(0.08), in: Capsule())
                .listRowInsets(EdgeInsets(top: 6, leading: 10, bottom: 6, trailing: 10))
                .onChange(of: day) { _, _ in load() }
            }
            .listRowBackground(CampusRowBackground())

            if !hasSession {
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
        .navigationTitle("座位预约")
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
        Button {
            guard dayText == day.key(at: Date()) else { checkDay(); return }
            bookingRoom = room
        } label: {
            let parts = SeatRoom.displayParts(room.name)
            HStack(spacing: 12) {
                if let floor = parts.floor {
                    Text(floor)
                        .font(.title3.bold())
                        .foregroundStyle(Color.campusViolet)
                        .frame(minWidth: 36)
                        .fixedSize()
                }
                VStack(alignment: .leading, spacing: 5) {
                    Text(parts.area).font(.headline)
                    HStack(spacing: 12) {
                        if !room.openText.isEmpty {
                            Label(room.openText, systemImage: "clock")
                        }
                        if room.capacity > 0 {
                            Label("共 \(room.capacity) 座", systemImage: "chair")
                        }
                    }
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
            .padding(.vertical, 3)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func load() {
        reference = Date()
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

import SwiftUI

/// 考试安排：考场、座位、倒计时。
///
/// 数据来自 Python 侧 `urp_bridge.fetch_exams`（页面抓取），
/// 与成绩共用 `ScoreRepository`；会话失效时 `needsLogin`，提示重新登录。
struct ExamView: View {
    @State private var page: ScoreRepository.ExamsPage?
    @State private var errorMessage: String?
    @State private var loading = false

    private let repository = ScoreRepository()
    @Environment(AppModel.self) private var model

    var body: some View {
        List {
            if loading {
                Section {
                    HStack {
                        Spacer()
                        ProgressView("正在查询考试安排…")
                        Spacer()
                    }
                }
                .listRowBackground(CampusRowBackground())
            }

            if let errorMessage {
                Section {
                    Label(errorMessage, systemImage: "exclamationmark.triangle")
                        .font(.footnote)
                        .foregroundStyle(.red)
                    Button("重新查询") { load() }
                        .disabled(loading)
                }
                .listRowBackground(CampusRowBackground())
            }
            if let page, !page.items.isEmpty {
                ForEach(page.items) { item in
                    Section {
                        ExamRow(item: item)
                            .listRowInsets(EdgeInsets(top: 18, leading: 18, bottom: 18, trailing: 18))
                    }
                    .listRowBackground(CampusRowBackground())
                }
                if !page.note.isEmpty {
                    Section {
                        Text(page.note)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    .listRowBackground(CampusRowBackground())
                }
            } else if let page, page.needsLogin {
                Section {
                    Button {
                        relogin()
                    } label: {
                        HStack {
                            Label(page.note.isEmpty ? "需要重新登录教务系统" : page.note,
                                  systemImage: "person.badge.key")
                                .font(.footnote)
                                .foregroundStyle(.orange)
                            Spacer()
                            Text("点此登录")
                                .font(.footnote.weight(.semibold))
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                } footer: {
                    Text("点一下会重新登录教务系统；如果需要图形验证码，会弹出验证码框。登录成功后这里会自动刷新。")
                }
                .listRowBackground(CampusRowBackground())
            } else if page != nil && !loading && errorMessage == nil {
                Section {
                    ContentUnavailableView(
                        "暂无考试安排",
                        systemImage: "calendar.badge.clock",
                        description: Text("本次查询返回 0 条记录，可在教务网页核对")
                    )
                }
                .listRowBackground(CampusRowBackground())
            }
        }
        .listStyle(.insetGrouped)
        .listSectionSpacing(14)
        .campusPage()
        .navigationTitle("考试安排")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Link("教务网页", destination: URL(string: "https://jwxs.tiangong.edu.cn/student/examinationManagement/examPlan/index")!)
            }
        }
        .task { load() }
        .onChange(of: model.sessionRevision) { _, _ in load() }
        .refreshable { load() }
    }

    /// 会话过期时点一下：走主流程重新登录（需要验证码会弹框），
    /// 登录成功后重查本页。
    private func relogin() {
        let started = model.reloginWithSavedCredentials()
        guard started else {
            let text = model.phase.message
            errorMessage = text.isEmpty
                ? "无法自动重新登录，请到「我的」里重新输入账号密码"
                : text
            return
        }

    }

    private func load() {
        guard !loading else { return }
        loading = true
        errorMessage = nil

        let repository = self.repository
        DispatchQueue.global(qos: .userInitiated).async {
            let result = repository.fetchExams()
            DispatchQueue.main.async {
                loading = false
                switch result {
                case .success(let value):
                    page = value
                case .failure(let error):
                    if page?.items.isEmpty == true { page = nil }
                    errorMessage = error.errorDescription ?? "查询失败"
                }
            }
        }
    }
}

// MARK: - 单条考试

/// 只拆分完整的教务时间串，遇到特殊安排时原样展示。
struct ExamTimeDisplay {
    let dateLine: String?
    let timeLine: String

    init(_ raw: String) {
        let pattern = #/^(?:第?(\d+)周\s*)?(\d{4})-(\d{1,2})-(\d{1,2})\s*(?:(?:星期|周)([一二三四五六日天])\s*)?(\d{1,2}:\d{2})\s*[-–—~至]\s*(\d{1,2}:\d{2})$/#
        guard let match = raw.wholeMatch(of: pattern),
              let month = Int(match.3), let day = Int(match.4) else {
            dateLine = nil
            timeLine = raw
            return
        }
        let weekday = match.5.map { " 周\($0)" } ?? ""
        let week = match.1.map { " · 第\($0)周" } ?? ""
        dateLine = "\(match.2)年\(month)月\(day)日\(weekday)\(week)"
        timeLine = "\(match.6) – \(match.7)"
    }
}

private struct ExamRow: View {
    let item: ExamItem
    @Environment(\.campusTheme) private var theme
    @ScaledMetric(relativeTo: .subheadline) private var iconWidth: CGFloat = 20

    var body: some View {
        let time = ExamTimeDisplay(item.timeText)
        VStack(alignment: .leading, spacing: 14) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    title.fixedSize(horizontal: true, vertical: true)
                    Spacer(minLength: 0)
                    badge
                }
                VStack(alignment: .leading, spacing: 8) {
                    title
                    badge
                }
            }
            VStack(alignment: .leading, spacing: 9) {
                if let date = time.dateLine {
                    detail("calendar", date)
                }
                if !time.timeLine.isEmpty {
                    detail("clock", time.timeLine, prominent: true)
                }
                if !item.place.isEmpty {
                    detail("mappin.and.ellipse", item.place)
                }
                if !item.seat.isEmpty {
                    detail("chair", "座位 \(item.seat)")
                }
                if !item.teacher.isEmpty {
                    detail("person", item.teacher)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private var title: some View {
        Text(item.course)
            .font(.title3.weight(.semibold))
            .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder private var badge: some View {
        if let countdown {
            Text(countdown)
                .font(.footnote.weight(.semibold))
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .foregroundStyle(tint)
                .background(tint.opacity(0.12), in: Capsule())
                .fixedSize()
        }
    }

    private func detail(_ icon: String, _ value: String, prominent: Bool = false) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: icon)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(theme.accent)
                .frame(width: iconWidth)
                .accessibilityHidden(true)
            Text(value)
                .font(prominent ? .body.weight(.semibold).monospacedDigit() : .subheadline)
                .foregroundStyle(prominent ? Color.primary : Color.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// 距考试还有多久。`startAt == 0` 表示教务没给结构化时间，不显示。
    private var countdown: String? {
        guard item.startAt > 0 else { return nil }
        let start = Date(timeIntervalSince1970: Double(item.startAt) / 1000)
        let interval = start.timeIntervalSinceNow
        if interval <= 0 { return "已结束" }

        let days = Int(interval / 86400)
        if days >= 1 { return "还有 \(days) 天" }
        let hours = Int(interval / 3600)
        if hours >= 1 { return "还有 \(hours) 小时" }
        return "即将开始"
    }

    private var tint: Color {
        guard item.startAt > 0 else { return .secondary }
        let interval = Date(timeIntervalSince1970: Double(item.startAt) / 1000)
            .timeIntervalSinceNow
        if interval <= 0 { return .secondary }
        return theme.accent
    }
}

#Preview {
    NavigationStack { ExamView() }
}

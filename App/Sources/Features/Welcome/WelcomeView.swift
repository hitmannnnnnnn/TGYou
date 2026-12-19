import SwiftUI

/// 新手引导的五步。
///
/// 与上游 `WelcomeStep` 一一对应（INTRO / TEACHING / SERVICES / PREFERENCES / READY），
/// 文案按 iOS 版的实际能力写 —— 不说做不到的事（比如「自动汇总作业」在
/// iOS 上是打开学习通网页，不是原生同步）。
enum WelcomeStep: Int, CaseIterable, Identifiable {
    case intro
    case teaching
    case services
    case preferences
    case ready

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .intro: return "欢迎使用 TGYou"
        case .teaching: return "把课表带进手机"
        case .services: return "在校园里，随手查"
        case .preferences: return "课表按你的习惯来"
        case .ready: return "准备好新学期了"
        }
    }

    var subtitle: String {
        switch self {
        case .intro: return "打开今日日程，看看下一节课在哪上。把小组件放到桌面，抬眼就能看到接下来的安排。"
        case .teaching: return "用学号、教务密码和图形验证码登录，导入本学期课程。还可以查成绩和考试安排。"
        case .services: return "找空闲教室、预约图书馆座位，或查电量、用 U净。部分服务需单独登录，学习通通过网页打开。"
        case .preferences: return "试试切换周末显示。之后也能在「我的」里修改。"
        case .ready: return "登录后，先核对当前教学周。需要提醒时，可以给课程和作业设置通知。"
        }
    }

    var icon: String {
        switch self {
        case .intro: return "sparkles"
        case .teaching: return "graduationcap"
        case .services: return "square.grid.2x2"
        case .preferences: return "slider.horizontal.3"
        case .ready: return "checkmark.seal"
        }
    }

    var next: WelcomeStep? {
        WelcomeStep(rawValue: rawValue + 1)
    }

    var previous: WelcomeStep? {
        WelcomeStep(rawValue: rawValue - 1)
    }

    /// 按钮文案与上游一致：INTRO 是「开始设置」，READY 是「开始使用」
    var primaryTitle: String {
        switch self {
        case .intro: return "开始设置"
        case .ready: return "开始使用"
        default: return "下一步"
        }
    }
}

struct WelcomeView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var step: WelcomeStep = .intro
    @State private var forward = true

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button { move(to: step.previous) } label: {
                    Image(systemName: "chevron.left").frame(width: 44, height: 44)
                }
                .accessibilityLabel("上一步")
                .disabled(step.previous == nil)
                .opacity(step.previous == nil ? 0 : 1)
                Spacer()
                ForEach(WelcomeStep.allCases) { page in
                    Capsule()
                        .fill(page == step ? Color.blue : Color.secondary.opacity(0.22))
                        .frame(width: page == step ? 24 : 7, height: 7)
                        .accessibilityHidden(true)
                }
                Spacer()
                Button("跳过") { finish() }.frame(minWidth: 44, minHeight: 44)
                    .foregroundStyle(.secondary)
                    .opacity(step == .ready ? 0 : 1)
                    .disabled(step == .ready)
            }
            .padding(.horizontal, 16)
            .padding(.top, 6)

            ScrollView {
                VStack(spacing: 18) {
                    WelcomeDemo(step: step, weekend: model.settings.showWeekend, weeks: model.weekCount)
                        .padding(.vertical, 14)
                    Text(step.title).font(.largeTitle.bold()).accessibilityAddTraits(.isHeader)
                    Text(step.subtitle).font(.body).foregroundStyle(.secondary)
                        .lineSpacing(5).fixedSize(horizontal: false, vertical: true)
                    if step == .preferences { preferencesPanel }
                }
                .multilineTextAlignment(.center)
                .padding(.horizontal, 24).padding(.bottom, 16)
                .frame(maxWidth: 520)
                .frame(maxWidth: .infinity)
            }
            .id(step)
            .transition(reduceMotion ? .opacity : .asymmetric(
                insertion: .move(edge: forward ? .trailing : .leading).combined(with: .opacity),
                removal: .move(edge: forward ? .leading : .trailing).combined(with: .opacity)))
            .clipped()

            Button {
                if let next = step.next { move(to: next) } else { finish() }
            } label: {
                HStack(spacing: 10) {
                    Text(step.primaryTitle)
                    Image(systemName: step == .ready ? "checkmark" : "arrow.right")
                        .accessibilityHidden(true)
                }
                .font(.headline).foregroundStyle(.white)
                .frame(maxWidth: .infinity, minHeight: 56)
                .background(Color(red: 0.05, green: 0.34, blue: 0.81).gradient, in: Capsule())
            }
            .accessibilityValue("第 \(step.rawValue + 1) 步，共 5 步")
            .frame(maxWidth: 480).padding(.horizontal, 24).padding(.vertical, 14)
        }
        .background(LinearGradient(colors: [.blue.opacity(0.11), .clear],
                                   startPoint: .top, endPoint: .center).ignoresSafeArea())
        .onAppear { step = WelcomeStep(rawValue: model.welcome.step) ?? .intro }
    }

    private func move(to target: WelcomeStep?) {
        guard let target else { return }
        forward = target.rawValue > step.rawValue
        withAnimation(reduceMotion ? nil : .smooth(duration: 0.38)) { step = target }
        model.setWelcomeStep(target.rawValue)
    }

    private func finish() {
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.24)) { model.completeWelcome() }
    }

    private var preferencesPanel: some View {
        VStack(spacing: 0) {
            Toggle("显示周六、周日", isOn: Binding(
                get: { model.settings.showWeekend },
                set: { value in model.updateSettings { $0.showWeekend = value } }
            ))

            Divider()

            Stepper(
                "学期周数：\(model.weekCount) 周",
                value: Binding(
                    get: { model.weekCount },
                    set: { value in model.updateSettings { $0.termWeeks = value } }
                ),
                in: 1...30
            )
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 4)
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 14))
    }

}

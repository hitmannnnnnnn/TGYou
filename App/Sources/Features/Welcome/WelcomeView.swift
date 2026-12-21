import SwiftUI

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
        case .teaching: return "把课表装进口袋"
        case .services: return "今天去哪儿自习？"
        case .preferences: return "排好这一周"
        case .ready: return "上课前，提醒你"
        }
    }

    var subtitle: String {
        switch self {
        case .intro: return "下一节在哪儿上？看一眼桌面就知道。"
        case .teaching: return "登录教务系统，导入这学期的课。"
        case .services: return "查空教室，或去图书馆挑个座。"
        case .preferences: return "试试切换周末，看看课表怎么变。"
        case .ready: return "在「我的」里打开上课提醒。"
        }
    }

    var icon: String {
        switch self {
        case .intro: return "sparkles"
        case .teaching: return "graduationcap"
        case .services: return "books.vertical"
        case .preferences: return "slider.horizontal.3"
        case .ready: return "bell"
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
    let visible: Bool
    @Environment(\.campusTheme) private var theme
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var step: WelcomeStep = .intro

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
                        .fill(page == step ? theme.accent : Color.secondary.opacity(0.22))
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

            TabView(selection: $step) {
                ForEach(WelcomeStep.allCases) { page in
                    GeometryReader { proxy in
                        let size = proxy.size
                        let wide = size.width > 540 && size.height < 450
                        let compact = size.height < 530
                        let gap: CGFloat = compact ? 12 : 24
                        let layout = wide ? AnyLayout(HStackLayout(spacing: 16)) : AnyLayout(VStackLayout(spacing: gap))
                        let reserve: CGFloat = page == .preferences ? 264 : 138
                        let space = wide ? size.height - 12 : min(size.height * 0.47, size.height - reserve)
                        let width = min(360, wide ? size.width * 0.42 : size.width - 40)
                        let scale = min(1, width / 340, space / 240)
                        layout {
                            if scale > 0.48 {
                                WelcomeDemo(step: page, active: visible && page == step,
                                            weekend: model.settings.showWeekend, weeks: model.weekCount,
                                            minutes: model.settings.classReminderAdvanceMinutes)
                                    .dynamicTypeSize(.large)
                                    .frame(width: 340, height: 240)
                                    .scaleEffect(scale)
                                    .frame(width: 340 * scale, height: 240 * scale)
                                    .accessibilityElement(children: .combine)
                            }
                            VStack(spacing: compact ? 10 : 15) {
                                Text(page.title)
                                    .font(compact ? .title2.bold() : .title.bold())
                                    .lineLimit(1).minimumScaleFactor(0.72)
                                    .accessibilityAddTraits(.isHeader)
                                if !wide || page != .preferences {
                                    Text(page.subtitle)
                                        .font(compact ? .subheadline : .body)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(2).minimumScaleFactor(0.85)
                                        .multilineTextAlignment(.center)
                                }
                                if page == .preferences {
                                    preferencesPanel.padding(.top, compact ? 2 : 8)
                                }
                            }
                            .padding(.horizontal, wide ? 8 : 22)
                            .frame(maxWidth: 500)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                    .tag(page)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .onChange(of: step) { _, page in model.setWelcomeStep(page.rawValue) }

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
                .background(theme.button, in: Capsule())
            }
            .accessibilityValue("第 \(step.rawValue + 1) 步，共 5 步")
            .frame(maxWidth: 480).padding(.horizontal, 24).padding(.vertical, 14)
        }
        .background { CampusBackdrop() }
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .onAppear { step = WelcomeStep(rawValue: model.welcome.step) ?? .intro }
    }

    private func move(to target: WelcomeStep?) {
        guard let target else { return }
        withAnimation(reduceMotion ? nil : .smooth(duration: 0.38)) { step = target }
    }

    private func finish() {
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.24)) { model.completeWelcome() }
    }

    private var preferencesPanel: some View {
        VStack(spacing: 0) {
            Toggle("显示周末", isOn: Binding(
                get: { model.settings.showWeekend },
                set: { value in model.updateSettings { $0.showWeekend = value } }
            ))
            .frame(minHeight: 50)

            Divider()

            Stepper(
                "学期共 \(model.weekCount) 周",
                value: Binding(
                    get: { model.weekCount },
                    set: { value in model.updateSettings { $0.termWeeks = value } }
                ),
                in: 4...30
            )
            .frame(minHeight: 50)
        }
        .font(.body.weight(.medium))
        .padding(.horizontal, 16)
        .padding(.vertical, 6)
        .campusCard(radius: 16)
    }

}

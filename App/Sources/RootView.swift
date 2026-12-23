import SwiftUI
import UIKit

/// 顶层容器：未登录显示登录页，已登录显示课表；验证码用 sheet 呈现。
struct RootView: View {
    @AppStorage("demo.sampleServices") private var sampleServices = false
    @State private var opening = true
    @State private var revealing = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var model = AppModel()
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        @Bindable var model = model
        let theme = AppTheme.resolve(model.settings.themeMode)

        let showingLaunch = opening && !reduceMotion
        ZStack {
            Group {
                if !model.welcome.completed {
                    WelcomeView(visible: !showingLaunch)
                } else if model.isLoggedIn {
                    if sampleServices {
                        DemoCampus(liveSchool: true, launchComplete: !showingLaunch)
                    } else {
                        MainTabView(launchComplete: !showingLaunch)
                    }
                } else {
                    LoginView()
                }
            }
            .allowsHitTesting(!showingLaunch)
            .accessibilityHidden(showingLaunch)

            if showingLaunch {
                CampusLaunchView(revealing: revealing)
                    .opacity(revealing ? 0 : 1)
                    .transition(.identity)
                    .zIndex(1)
            }
        }
        .environment(model)
        .task(id: reduceMotion) {
            guard showingLaunch else { opening = false; return }
            // 首页保持原尺寸。只淡出遮罩，等最后一帧显示完再解除交互限制。
            do { try await Task.sleep(for: .milliseconds(540)) } catch { return }
            guard !Task.isCancelled else { return }
            withAnimation(.easeInOut(duration: 0.46), completionCriteria: .removed) {
                revealing = true
            } completion: {
                opening = false
            }
        }
        .preferredColorScheme(theme.colorScheme)
        .sheet(isPresented: $model.isCaptchaPresented) {
            CaptchaSheet()
                .environment(model)
        }
        .environment(\.campusTheme, theme)
        .accentColor(theme.accent)
        .tint(theme.accent)
        .overlay(alignment: .bottom) {
            if model.isLoggedIn, case .failed(let message) = model.phase {
                HStack(spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill")
                    Text(message).lineLimit(2)
                }
                .font(.footnote)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(.thinMaterial, in: Capsule())
                .padding(.bottom, 12)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.easeInOut(duration: 0.2), value: model.phase)
        // 冷启动和回到前台走同一入口，避免重复构建和写入小组件快照。
        .task(id: !showingLaunch && scenePhase == .active) {
            guard !showingLaunch, scenePhase == .active, !Task.isCancelled else { return }
            model.handleForeground()
        }
    }
}

/// 验证码输入。教务系统的验证码与会话绑定，「换一张」必须同时重置 Python 侧会话。
struct CaptchaSheet: View {
    @Environment(AppModel.self) private var model
    @FocusState private var focused: Bool

    var body: some View {
        @Bindable var model = model

        NavigationStack {
            VStack(spacing: 20) {
                if let data = model.captchaImage, let image = UIImage(data: data) {
                    Button {
                        model.refreshCaptcha()
                    } label: {
                        Image(uiImage: image)
                            .resizable()
                            .interpolation(.none)
                            .scaledToFit()
                            .frame(height: 56)
                            .padding(8)
                            .background(.quaternary, in: RoundedRectangle(cornerRadius: 8))
                    }
                    .buttonStyle(.plain)
                } else if model.loadingCaptcha {
                    ProgressView("获取验证码…")
                        .frame(height: 72)
                } else {
                    Text("获取失败，请点换一张重试").foregroundStyle(.secondary)
                }

                TextField("请输入验证码", text: $model.captchaText)
                    .focused($focused)
                    .onAppear { focused = true }
                    .onSubmit { model.submitCaptcha() }
                    .textFieldStyle(.roundedBorder)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .multilineTextAlignment(.center)
                    .font(.title3.monospaced())
                    .frame(maxWidth: 200)

                HStack(spacing: 12) {
                    Button("换一张") {
                        model.refreshCaptcha()
                    }
                    .buttonStyle(.bordered)

                    Button("确定") {
                        model.submitCaptcha()
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(model.captchaImage == nil || model.captchaText.trimmingCharacters(in: .whitespaces).isEmpty)
                }

                Spacer()
            }
            .padding(.top, 24)
            .padding(.horizontal, 24)
            .navigationTitle("图形验证码")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { model.cancelCaptcha() }.disabled(model.loadingCaptcha)
                }
            }
        }
        .interactiveDismissDisabled()
        .presentationDetents([.medium, .large])
    }
}

import SwiftUI

struct LoginView: View {
    @Environment(\.campusTheme) private var theme
    @Environment(AppModel.self) private var model

    @State private var account: String = ""
    @State private var password: String = ""
    @Environment(\.scenePhase) private var scenePhase
    @State private var showsPassword = false
    @State private var demo = false
    @State private var sampleServices = false
    @AppStorage("demo.sampleServices") private var savedSampleServices = false
    @State private var demoError = false
    @State private var recovering = false
    private enum Field { case account, password }
    @FocusState private var focus: Field?

    private var busy: Bool {
        if case .syncing = model.phase { return true }
        return model.isCaptchaPresented
    }

    private var canLogin: Bool {
        !busy && !account.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !password.isEmpty
    }

    private func login() {
        guard canLogin else { return }
        showsPassword = false
        focus = nil
        switch DemoRoute.resolve(account, password) {
        case .preview:
            password = ""
            account = ""
            demo = true
            return
        case .invalid:
            demoError = true
            return
        case .school: break
        }
        savedSampleServices = sampleServices
        model.login(account: account, password: password,
                    baseUrl: schoolPresets.first?.baseUrl ?? TGYouDefaults.defaultBaseURL)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 22) {
                VStack(spacing: 10) {
                    CampusMark(size: focus == nil ? 86 : 54)
                        .padding(.bottom, 10)
                    Text("TGYou").font(.system(.largeTitle, design: .rounded, weight: .bold))
                    Text("天津工业大学 · 校园助手").font(.subheadline).foregroundStyle(.secondary)
                }
                .padding(.bottom, focus == nil ? 18 : 0)

                VStack(alignment: .leading, spacing: 10) {
                    Text("登录教务系统").font(.title2.bold()).padding(.bottom, 6)
                    VStack(spacing: 0) {
                        HStack(spacing: 14) {
                            Image(systemName: "person.fill").campusIcon(size: 34)
                            TextField("学号", text: $account)
                                .textContentType(.username)
                                .keyboardType(.asciiCapable)
                                .autocorrectionDisabled()
                                .textInputAutocapitalization(.never)
                                .focused($focus, equals: .account)
                                .submitLabel(.next)
                                .onSubmit { focus = .password }
                        }.frame(minHeight: 62)
                        Divider().padding(.leading, 48)
                        HStack(spacing: 14) {
                            Image(systemName: "lock.fill").campusIcon(size: 34)
                            Group {
                                if showsPassword {
                                    TextField("密码", text: $password)
                                } else {
                                    SecureField("密码", text: $password)
                                }
                            }
                            .textContentType(.password)
                            .autocorrectionDisabled()
                            .textInputAutocapitalization(.never)
                            .privacySensitive()
                            .focused($focus, equals: .password)
                            .submitLabel(.go)
                            .onSubmit { login() }
                            Button {
                                let editing = focus == .password
                                showsPassword.toggle()
                                if editing {
                                    DispatchQueue.main.async { focus = .password }
                                }
                            } label: {
                                Image(systemName: showsPassword ? "eye.slash" : "eye")
                                    .frame(width: 44, height: 44)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .foregroundStyle(.secondary)
                            .accessibilityLabel(showsPassword ? "隐藏密码" : "显示密码")
                        }.frame(minHeight: 62)
                    }
                    .disabled(busy)
                    .padding(.horizontal, 18)
                    .background(theme.surface, in: RoundedRectangle(cornerRadius: 18))
                    .overlay {
                        RoundedRectangle(cornerRadius: 18)
                            .stroke(theme.accent.opacity(focus == nil ? 0.1 : 0.6), lineWidth: 1)
                    }
                    .shadow(color: theme.accent.opacity(0.07), radius: 14, y: 7)
                    Toggle("其他服务使用演示数据", isOn: $sampleServices)
                        .disabled(busy)
                        .accessibilityIdentifier("demo.services")
                    if sampleServices {
                        Text("使用真实教务账号查询课表、空教室、考试和成绩。其他服务仅模拟，不会产生真实订单。")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                    Button("忘记密码") {
                        focus = nil
                        showsPassword = false
                        recovering = true
                    }
                    .font(.subheadline)
                    .frame(minHeight: 44)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .disabled(busy)
                    if case .failed(let message) = model.phase {
                        Label(message, systemImage: "exclamationmark.triangle")
                            .font(.footnote).foregroundStyle(.red)
                    }
                }
                Button(action: login) {
                    HStack {
                        if busy { ProgressView().tint(.white) }
                        Text(busy ? "正在登录" : "登录").font(.headline)
                        if !busy { Image(systemName: "arrow.right").accessibilityHidden(true) }
                    }
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, minHeight: 56)
                    .background(theme.button, in: Capsule())
                    .opacity(canLogin || busy ? 1 : 0.52)
                }
                .buttonStyle(.plain)
                .disabled(!canLogin)
            }
            .frame(maxWidth: 430)
            .padding(.horizontal, 24)
            .padding(.vertical, focus == nil ? 54 : 16)
            .frame(maxWidth: .infinity)
        }
        .background { CampusBackdrop() }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { showsPassword = false }
        }
        .sheet(isPresented: $recovering) { PasswordRecoveryView() }
        .fullScreenCover(isPresented: $demo) { DemoCampus() }
        .alert("演示密码不正确", isPresented: $demoError) {
            Button("确定", role: .cancel) {}
        }
        .scrollDismissesKeyboard(.interactively)
    }
}

#Preview {
    LoginView().environment(AppModel())
}

import SwiftUI

struct LoginView: View {
    @Environment(AppModel.self) private var model

    @State private var account: String = ""
    @State private var password: String = ""
    @Environment(\.scenePhase) private var scenePhase
    @State private var showsPassword = false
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
        model.login(account: account, password: password,
                    baseUrl: schoolPresets.first?.baseUrl ?? TGYouDefaults.defaultBaseURL)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 28) {
                VStack(spacing: 12) {
                    Image("AppIconPreview")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 72, height: 72)
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .accessibilityHidden(true)
                    Text("TGYou").font(.system(.largeTitle, design: .rounded, weight: .bold))
                }
                VStack(alignment: .leading, spacing: 12) {
                    Text("登录教务系统").font(.headline)
                    VStack(spacing: 0) {
                        HStack(spacing: 14) {
                            Image(systemName: "person").frame(width: 22).foregroundStyle(.secondary)
                            TextField("学号", text: $account)
                                .textContentType(.username)
                                .keyboardType(.asciiCapable)
                                .autocorrectionDisabled()
                                .textInputAutocapitalization(.never)
                                .focused($focus, equals: .account)
                                .submitLabel(.next)
                                .onSubmit { focus = .password }
                        }.frame(minHeight: 56)
                        Divider().padding(.leading, 36)
                        HStack(spacing: 14) {
                            Image(systemName: "lock").frame(width: 22).foregroundStyle(.secondary)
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
                        }.frame(minHeight: 56)
                    }
                    .disabled(busy)
                    .padding(.horizontal, 18)
                    .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18))
                    if let url = URL(string: "https://jwxs.tiangong.edu.cn/forgetPassword/inputLoginID") {
                        Link("忘记密码", destination: url)
                            .font(.subheadline)
                            .frame(minHeight: 44)
                            .frame(maxWidth: .infinity, alignment: .trailing)
                            .disabled(busy)
                    }
                    if case .failed(let message) = model.phase {
                        Label(message, systemImage: "exclamationmark.triangle")
                            .font(.footnote).foregroundStyle(.red)
                    }
                }
                Button(action: login) {
                    HStack {
                        if busy { ProgressView().tint(.white) }
                        Text("登录").font(.headline)
                    }
                    .frame(maxWidth: .infinity, minHeight: 40)
                }
                .buttonStyle(.borderedProminent)
                .buttonBorderShape(.roundedRectangle(radius: 16))
                .tint(.indigo)
                .disabled(!canLogin)
            }
            .frame(maxWidth: 430)
            .padding(.horizontal, 24)
            .padding(.vertical, 48)
            .frame(maxWidth: .infinity)
        }
        .background(Color(uiColor: .systemGroupedBackground).ignoresSafeArea())
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { showsPassword = false }
        }
        .scrollDismissesKeyboard(.interactively)
    }
}

#Preview {
    LoginView().environment(AppModel())
}

import SwiftUI

struct AboutAppView: View {
    var simulated = false
    @Environment(AppModel.self) private var model
    @State private var confirmingSignOut = false

    var body: some View {
        List {
            Section {
                LabeledContent("作者", value: "Hitman")
                LabeledContent("版本号", value: AppInfo.displayVersion)
            }
            .listRowBackground(CampusRowBackground())
            if !simulated {
                Section("数据") {
                    NavigationLink {
                        BackupView()
                    } label: {
                        Label("备份与恢复", systemImage: "externaldrive")
                    }
                }
                .listRowBackground(CampusRowBackground())
            }
            Section {
                DisclosureGroup {
                    Link("XDYou · BenderBlog", destination: URL(string: "https://github.com/BenderBlog/traintime_pda")!)
                    Link("SchedR · Alansmaolt", destination: URL(string: "https://github.com/Alansmaolt/SchedR")!)
                    Link("SchedR 原项目", destination: URL(string: "https://gitee.com/A3238267611/SchedR")!)
                    Link("MaShangQu · njpemo", destination: URL(string: "https://github.com/njpemo/MaShangQu-APP")!)
                    Text("本项目使用 MIT 许可证，第三方资源遵循各自许可证。")
                        .font(.footnote).foregroundStyle(.secondary)
                } label: {
                    Label("致谢", systemImage: "heart")
                }
            }
            .listRowBackground(CampusRowBackground())
            Section {
                Button("退出登录", role: .destructive) { confirmingSignOut = true }
                    .frame(maxWidth: .infinity)
                    .confirmationDialog("退出登录并清除本机缓存？", isPresented: $confirmingSignOut, titleVisibility: .visible) {
                        Button("退出登录", role: .destructive) { model.signOut() }
                        Button("取消", role: .cancel) {}
                    }
            }
            .listRowBackground(CampusRowBackground())
        }
        .campusPage()
        .navigationTitle("关于此应用")
        .navigationBarTitleDisplayMode(.inline)
    }
}

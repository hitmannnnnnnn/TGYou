import SwiftUI

struct StudyTodoView: View {
    @Environment(\.campusTheme) private var theme
    @State private var items: [StudyTodo] = []
    @State private var message = ""
    @State private var loading = true
    @State private var revision = UUID()

    var body: some View {
        List {
            Section("学习通作业") {
                if loading {
                    ProgressView("正在获取待办…")
                } else if !message.isEmpty {
                    Text(message).foregroundStyle(.secondary)
                    Button("重新获取") { Task { await refresh() } }
                } else if items.isEmpty {
                    Label("暂无未完成的作业", systemImage: "checkmark.circle")
                } else {
                    ForEach(items) { item in
                        if let url = item.destination {
                            NavigationLink {
                                XuexitongView(home: url)
                            } label: {
                                VStack(alignment: .leading, spacing: 7) {
                                    Text(item.title).font(.headline)
                                    if !item.course.isEmpty {
                                        Text(item.course).font(.subheadline).foregroundStyle(.secondary)
                                    }
                                    Label(item.remaining, systemImage: "clock")
                                        .font(.subheadline.weight(.medium)).foregroundStyle(theme.accent)
                                }
                                .padding(.vertical, 6)
                            }
                        }
                    }
                }
            }
            .listRowBackground(CampusRowBackground())
            Section {
                NavigationLink {
                    XuexitongView(home: CampusWebLists.workList)
                } label: {
                    Label("查看全部作业", systemImage: "list.bullet")
                }
                NavigationLink {
                    XuexitongView()
                } label: {
                    Label("登录学习通", systemImage: "person.crop.circle")
                }
            }
            .listRowBackground(CampusRowBackground())
        }
        .campusPage()
        .navigationTitle("我的待办")
        .navigationBarTitleDisplayMode(.inline)
        .task { await refresh() }
        .refreshable { await refresh() }
    }

    @MainActor private func refresh() async {
        let id = UUID()
        revision = id
        loading = true
        message = ""
        defer { if revision == id { loading = false } }
        do {
            let result = try await CampusWebLists.todos()
            guard id == revision, !Task.isCancelled else { return }
            items = result
        } catch {
            guard id == revision, !Task.isCancelled else { return }
            items = []
            message = (error as? ExpressFailure)?.errorDescription ?? "暂时无法获取作业，请打开学习通查看"
        }
    }
}

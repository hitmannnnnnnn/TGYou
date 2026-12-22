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
                    if message.contains("登录") { Text("请前往「发现」里的学习通登录。").font(.footnote) }
                    Button("重新获取") { Task { await refresh() } }
                } else if items.isEmpty {
                    Label("暂无未完成的作业", systemImage: "checkmark.circle")
                } else {
                    ForEach(items) { item in
                        NavigationLink {
                            if let route = CourseWorkRoute(item.id) {
                                XuexitongView(taskRequest: URLRequest(url: route.entry), route: route)
                            } else if let request = item.request {
                                XuexitongView(taskRequest: request)
                            } else {
                                ContentUnavailableView("作业链接不完整", systemImage: "link.badge.plus",
                                                       description: Text("返回后下拉刷新待办，或在学习通中打开这项作业。"))
                            }
                        } label: {
                            VStack(alignment: .leading, spacing: 7) {
                                Text(item.title).font(.headline)
                                if !item.course.isEmpty {
                                    Text(item.course).font(.subheadline).foregroundStyle(.secondary)
                                }
                                HStack(spacing: 5) { Image(systemName: "clock"); Text(item.remaining) }
                                    .font(.subheadline.weight(.medium)).foregroundStyle(theme.accent)
                            }
                            .padding(.vertical, 6)
                        }
                    }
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

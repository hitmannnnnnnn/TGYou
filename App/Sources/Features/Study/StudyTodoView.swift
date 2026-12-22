import SwiftUI
import UIKit

struct StudyTodoView: View {
    @Environment(\.campusTheme) private var theme
    @State private var items: [StudyTodo] = []
    @State private var message = ""
    @State private var loading = true
    @State private var fallback: StudyTodo?
    @State private var opening: String?
    @State private var unavailable = false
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
                        Button {
                            Task { await open(item) }
                        } label: {
                            VStack(alignment: .leading, spacing: 7) {
                                Text(item.title).font(.headline)
                                if !item.course.isEmpty {
                                    Text(item.course).font(.subheadline).foregroundStyle(.secondary)
                                }
                                HStack(spacing: 5) { Image(systemName: "clock"); Text(item.remaining) }
                                    .font(.subheadline.weight(.medium)).foregroundStyle(theme.accent)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.trailing, 26)
                            .overlay(alignment: .trailing) {
                                if opening == item.id { ProgressView() }
                                else { Image(systemName: "arrow.up.right").foregroundStyle(.secondary) }
                            }
                            .padding(.vertical, 6)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .disabled(opening != nil)
                        .contextMenu {
                            Button("复制作业名") { UIPasteboard.general.string = item.title }
                            Button("打开学习通") { launchApp() }
                            if let route = CourseWorkRoute(item.id) {
                                NavigationLink("在网页中查看课程") { XuexitongView(home: route.entry) }
                            }
                        }
                    }
                }
            }
            .listRowBackground(CampusRowBackground())
        }
        .campusPage()
        .navigationTitle("我的待办")
        .navigationBarTitleDisplayMode(.inline)
        .alert("无法直达这份作业", isPresented: Binding(
            get: { fallback != nil }, set: { if !$0 { fallback = nil } }
        ), presenting: fallback) { item in
            Button("复制作业名并打开学习通") {
                UIPasteboard.general.string = item.title
                launchApp()
            }
            Button("仅打开学习通") { launchApp() }
            Button("取消", role: .cancel) {}
        } message: { item in
            Text("请在学习通的「作业」中查找\n\(item.course)\n\(item.title)")
        }
        .alert("无法打开学习通", isPresented: $unavailable) {
            Button("知道了", role: .cancel) {}
        } message: { Text("请确认已安装学习通，或长按待办查看其他选项。") }
        .task { await refresh() }
        .refreshable { await refresh() }
    }

    @MainActor private func open(_ item: StudyTodo) async {
        guard opening == nil else { return }
        opening = item.id
        defer { opening = nil }
        if let link = item.appLink,
           await UIApplication.shared.open(link, options: [.universalLinksOnly: true]) { return }
        if let notice = item.noticeLink, await UIApplication.shared.open(notice, options: [:]) { return }
        fallback = item
    }

    @MainActor private func launchApp() {
        Task { @MainActor in
            let opened = await UIApplication.shared.open(URL(string: "cxStudy://")!, options: [:])
            unavailable = !opened
        }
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

import SwiftUI
import UIKit

struct StudyTodoView: View {
    @Environment(\.campusTheme) private var theme
    @State private var items: [StudyTodo] = []
    @State private var message = ""
    @State private var loading = true
    @State private var fallback: StudyTodo?
    @State private var opening: String?
    @State private var lastID: String?
    @State private var report = ""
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
                            Button("复制跳转诊断") { UIPasteboard.general.string = diagnostic(item) }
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
            Button("复制跳转诊断") { UIPasteboard.general.string = diagnostic(item) }
            Button("关闭", role: .cancel) {}
        } message: { item in
            Text(diagnostic(item))
        }
        .task { await refresh() }
        .refreshable { await refresh() }
    }

    @MainActor private func open(_ item: StudyTodo) async {
        guard opening == nil else { return }
        opening = item.id
        defer { opening = nil }
        lastID = item.id
        report = ""
        if let link = item.nativeLink {
            if await UIApplication.shared.open(link, options: [:]) {
                report = "系统已接收客户端链接，无法读取学习通内的落点"
                return
            }
            report = "系统未接收客户端链接"
        }
        if let link = item.appLink {
            let opened = await UIApplication.shared.open(link, options: [.universalLinksOnly: true])
            report += (report.isEmpty ? "" : "\n") + (opened ? "系统已接收通用链接，无法读取学习通内的落点" : "系统未接收通用链接")
            if opened { return }
        }
        if report.isEmpty { report = "没有可验证的作业直链" }
        fallback = item
    }

    private func diagnostic(_ item: StudyTodo) -> String {
        item.linkSummary + (lastID == item.id && !report.isEmpty ? "\n" + report : "")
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

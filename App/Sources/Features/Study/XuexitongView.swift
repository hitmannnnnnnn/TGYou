import SwiftUI
import WebKit

struct XuexitongView: View {
    @StateObject private var holder = WebViewHolder()
    @State private var exportResult: String?

    var home: URL = URL(string: "https://i.chaoxing.com")!

    var taskID: String? = nil

    /// 入口都用上游 Kotlin 里真实出现过的地址，没有一条是我凭印象写的。
    private let entries: [(title: String, systemImage: String, url: String)] = [
        ("首页", "house", "https://i.chaoxing.com"),
        ("通知", "bell", "https://notice.chaoxing.com/pc/notice/myNotice"),
        ("课程", "books.vertical", "https://mooc1.chaoxing.com/"),
        ("办公", "square.grid.2x2", "https://office.chaoxing.com"),
    ]

    var body: some View {
        VStack(spacing: 0) {
            if holder.isLoading {
                ProgressView()
                    .progressViewStyle(.linear)
                    .frame(height: 2)
            }

            entryBar
            WebViewContainer(webView: holder.webView)

            if holder.loadFailed {
                errorBanner
            }
        }
        .campusPage()
        .navigationTitle("学习通")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button {
                        holder.exportHTML { result in
                            exportResult = result
                        }
                    } label: {
                        Label("导出当前页面 HTML", systemImage: "doc.text.magnifyingglass")
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
            }
            ToolbarItemGroup(placement: .bottomBar) {
                Button {
                    holder.goBack()
                } label: {
                    Image(systemName: "chevron.backward")
                }
                .disabled(!holder.canGoBack)

                Spacer()

                Button {
                    holder.goForward()
                } label: {
                    Image(systemName: "chevron.forward")
                }
                .disabled(!holder.canGoForward)

                Spacer()

                Button {
                    holder.reload()
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
            }
        }
        .task {
            holder.load(home, taskID: taskID)
        }
        .alert("已复制", isPresented: Binding(
            get: { exportResult != nil },
            set: { if !$0 { exportResult = nil } }
        )) {
            Button("好", role: .cancel) { exportResult = nil }
        } message: {
            Text(exportResult ?? "")
        }
    }

    private var entryBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(entries, id: \.url) { entry in
                    Button {
                        holder.open(URL(string: entry.url)!)
                    } label: {
                        Label(entry.title, systemImage: entry.systemImage)
                            .font(.caption)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(.quaternary, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
        }
    }

    private var errorBanner: some View {
        HStack(spacing: 8) {
            Image(systemName: "wifi.exclamationmark")
            Text("页面加载失败，检查网络后重试")
                .font(.footnote)
            Spacer()
            Button("重试") { holder.reload() }
                .font(.footnote)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(.thinMaterial)
    }
}

// MARK: - WebView 容器

private struct WebViewContainer: UIViewRepresentable {
    let webView: WKWebView

    func makeUIView(context: Context) -> WKWebView { webView }

    func updateUIView(_ uiView: WKWebView, context: Context) {}
}

// MARK: - 状态持有者

/// WKWebView 的导航状态桥接。
///
/// 用 `ObservableObject` 而不是 `@Observable`：`WKNavigationDelegate` 是 ObjC 协议，
/// 在 NSObject 子类上实现更直接。
final class WebViewHolder: NSObject, ObservableObject {
    @Published var isLoading = false
    @Published var canGoBack = false
    @Published var canGoForward = false
    @Published var loadFailed = false

    let webView: WKWebView

    private var pendingTaskID: String?
    private var loadedOnce = false

    override init() {
        let configuration = WKWebViewConfiguration()
        configuration.allowsInlineMediaPlayback = true
        webView = WKWebView(frame: .zero, configuration: configuration)
        super.init()

        webView.navigationDelegate = self
        webView.uiDelegate = self
        webView.allowsBackForwardNavigationGestures = true
    }

    func load(_ url: URL, taskID: String?) {
        guard !loadedOnce else { return }
        loadedOnce = true
        pendingTaskID = taskID
        if url == CampusWebLists.workList {
            var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData)
            request.setValue("https://mobilelearn.chaoxing.com/", forHTTPHeaderField: "Referer")
            webView.load(request)
            return
        }
        isLoading = true
        loadFailed = false
        webView.load(URLRequest(url: url))
    }

    /// 从入口条跳转（不受 loadedOnce 限制）
    func open(_ url: URL) {
        pendingTaskID = nil
        loadedOnce = true
        isLoading = true
        loadFailed = false
        webView.load(URLRequest(url: url))
    }

    /// 导出当前页面 HTML，用于核对解析规则。
    ///
    /// 只在用户主动点击时执行；不做常驻注入、不上传。复制到剪贴板的文本里
    /// 含有姓名、学号、课程等个人信息，所以提示文案要求先脱敏。
    func exportHTML(completion: @escaping (String) -> Void) {
        let script = "document.documentElement.outerHTML"
        webView.evaluateJavaScript(script) { result, error in
            DispatchQueue.main.async {
                if let error {
                    completion("导出失败：\(error.localizedDescription)")
                    return
                }
                guard let html = result as? String, !html.isEmpty else {
                    completion("当前页面没有可导出的内容（可能还没加载完）")
                    return
                }
                let trimmed = Diagnostics.trim(html, limit: 60_000)
                UIPasteboard.general.string = trimmed
                completion(
                    "已复制 \(trimmed.count) 字符到剪贴板。\n\n"
                    + "HTML 里含姓名、学号、课程等个人信息，发出去之前请先删掉。"
                )
            }
        }
    }

    func reload() {
        loadFailed = false
        isLoading = true
        if webView.url == nil {
            webView.load(URLRequest(url: URL(string: "https://i.chaoxing.com")!))
        } else {
            webView.reload()
        }
    }

    func goBack() {
        if webView.canGoBack { webView.goBack() }
    }

    func goForward() {
        if webView.canGoForward { webView.goForward() }
    }

    private func syncState() {
        canGoBack = webView.canGoBack
        canGoForward = webView.canGoForward
    }
}

extension WebViewHolder: WKNavigationDelegate {
    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        isLoading = true
        loadFailed = false
        syncState()
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        isLoading = false
        syncState()
        if let id = pendingTaskID, let url = webView.url, url.scheme == "https",
           url.host == CampusWebLists.workList.host, url.path == CampusWebLists.workList.path {
            pendingTaskID = nil
            Task { @MainActor in
                guard let script = try? CampusWebLists.openTaskScript(id) else { return }
                for _ in 0..<16 {
                    guard webView.url == url, !webView.isLoading else { return }
                    guard let result = try? await CampusWebLists.evaluate(script, on: webView),
                          result != "clicked", result != "login" else { return }
                    try? await Task.sleep(for: .milliseconds(250))
                }
            }
        }
        // 网页登录成功后把 Cookie 复制到 HTTPCookieStorage，
        // 座位/作业这些用 URLSession 的接口才拿得到登录态。
        Task { @MainActor in
            await XuexitongCookieBridge.syncFromWebView()
        }
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        isLoading = false
        loadFailed = true
        syncState()
    }

    func webView(
        _ webView: WKWebView,
        didFailProvisionalNavigation navigation: WKNavigation!,
        withError error: Error
    ) {
        isLoading = false
        loadFailed = true
        syncState()
    }
}

extension WebViewHolder: WKUIDelegate {
    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for action: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if action.targetFrame == nil, let url = action.request.url, url.scheme == "https",
           let host = url.host, host == "chaoxing.com" || host.hasSuffix(".chaoxing.com") {
            webView.load(action.request)
        }
        return nil
    }
}

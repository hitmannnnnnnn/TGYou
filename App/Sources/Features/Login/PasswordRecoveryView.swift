import SwiftUI
import WebKit

enum RecoverySite {
    static let home = URL(string: "https://jwxs.tiangong.edu.cn/")!
    static let login = home.appendingPathComponent("login")

    static func allowed(_ url: URL) -> Bool {
        url.scheme == "https" && url.host == home.host && (url.port == nil || url.port == 443)
            && url.user == nil && url.password == nil
    }

    static func secureRedirect(_ url: URL, method: String?) -> URL? {
        guard method == "GET", url.scheme == "http", url.host == home.host,
              url.user == nil, url.password == nil, url.port == nil,
              ["/gotoLogin", "/login"].contains(url.path),
              var parts = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return nil }
        parts.scheme = "https"
        return parts.url
    }
}

struct PasswordRecoveryView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var session = UUID()
    @State private var error: String?

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if let error {
                    Text(error).font(.footnote).foregroundStyle(.secondary).padding(10)
                }
                RecoveryBrowser(error: $error).id(session)
            }
            .navigationTitle("教务密码找回")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        error = nil
                        session = UUID()
                    } label: {
                        Label("从首页重新开始", systemImage: "arrow.clockwise")
                    }
                }
            }
        }
    }
}

private struct RecoveryBrowser: UIViewRepresentable {
    @Binding var error: String?

    func makeCoordinator() -> Coordinator { Coordinator(error: $error) }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        let view = WKWebView(frame: .zero, configuration: config)
        view.navigationDelegate = context.coordinator
        view.load(URLRequest(url: RecoverySite.home))
        return view
    }

    func updateUIView(_ view: WKWebView, context: Context) {}

    static func dismantleUIView(_ view: WKWebView, coordinator: Coordinator) {
        view.navigationDelegate = nil
        view.stopLoading()
    }

    final class Coordinator: NSObject, WKNavigationDelegate {
        private let error: Binding<String?>
        private var attempted = false
        private var redirects = 0

        init(error: Binding<String?>) { self.error = error }

        func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                     decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            guard action.targetFrame?.isMainFrame == true else {
                decisionHandler(action.targetFrame == nil ? .cancel : .allow)
                return
            }
            guard let url = action.request.url else { decisionHandler(.cancel); return }
            if RecoverySite.allowed(url) {
                decisionHandler(.allow)
                return
            }
            decisionHandler(.cancel)
            if !attempted, redirects < 2,
               let secure = RecoverySite.secureRedirect(url, method: action.request.httpMethod) {
                redirects += 1
                webView.load(URLRequest(url: secure))
            } else {
                error.wrappedValue = "已停止跳转，请通过学校教务官网找回密码。"
            }
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            guard let url = webView.url, RecoverySite.allowed(url) else { return }
            error.wrappedValue = nil
            guard !attempted, ["/", "/gotoLogin", "/login"].contains(url.path) else { return }
            // 只点击一次官网可见入口。表单、验证码及后续操作全部由官网处理。
            attempted = true
            webView.evaluateJavaScript(#"""
            (() => {
                if (location.origin !== 'https://jwxs.tiangong.edu.cn' ||
                    !['/', '/login', '/gotoLogin'].includes(location.pathname)) return;
                const link = document.querySelector('a[onclick="toModifyPwd();"]');
                if (link && link.getClientRects().length && link.textContent.includes('忘记密码')
                    && typeof window.toModifyPwd === 'function') link.click();
            })()
            """#, completionHandler: nil)
        }

        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!,
                     withError failure: Error) {
            let reason = failure as NSError
            if reason.code == NSURLErrorCancelled { return }
            if !attempted, redirects < 2, reason.code == NSURLErrorAppTransportSecurityRequiresSecureConnection {
                redirects = 2
                webView.load(URLRequest(url: RecoverySite.login))
                return
            }
            error.wrappedValue = "教务网页加载失败，请点右上角刷新。"
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError failure: Error) {
            if (failure as NSError).code != NSURLErrorCancelled {
                error.wrappedValue = "页面加载失败，请点右上角刷新。"
            }
        }
    }
}

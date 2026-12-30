import SwiftUI
import WebKit

struct KeCardTable: View {
    let close: () -> Void
    @ObservedObject private var session = TableSession.shared
    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button(action: close) {
                    Image(systemName: "chevron.left").frame(width: 44, height: 44)
                }.accessibilityLabel("返回柯的")
                Spacer()
            }.overlay(Text("牌桌").font(.headline)).foregroundStyle(.white)
            ZStack {
                if let web = session.web, session.authorized { CardWeb(web: web).id(ObjectIdentifier(web)) }
                if let error = session.error {
                    VStack(spacing: 18) {
                        Text(error).multilineTextAlignment(.center)
                        Button("重新打开") { session.prepare(force: true) }
                            .buttonStyle(.borderedProminent).tint(.pink)
                    }.foregroundStyle(.white).padding()
                } else if session.loading { ProgressView().tint(.white) }
            }
        }.background(Color(red: 0.051, green: 0.031, blue: 0.063).ignoresSafeArea())
        .preferredColorScheme(.dark)
        .onAppear { session.presented = true; session.prepare() }
        .onDisappear { session.presented = false; session.scheduleExpiry() }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
            if !session.authorized { session.prepare(force: true) }
        }
    }
}

private struct CardWeb: UIViewRepresentable {
    let web: WKWebView
    func makeUIView(context: Context) -> WKWebView { web }
    func updateUIView(_ web: WKWebView, context: Context) {}
}

@MainActor final class TableSession: NSObject, ObservableObject, WKNavigationDelegate {
    static let shared = TableSession()
    static let url = ChatLine.test1.apiBaseURL.appendingPathComponent("table", isDirectory: true)
    @Published private(set) var web: WKWebView?
    @Published private(set) var error: String?
    @Published private(set) var loading = true
    var presented = false
    private var key: String?
    private var expiry: Task<Void, Never>?
    private var cookie: HTTPCookie? {
        HTTPCookieStorage.shared.cookies(for: Self.url)?.first { $0.name == "ke_home" }
    }
    var authorized: Bool { key != nil && key == cookie?.value }
    func scheduleExpiry() {
        expiry?.cancel()
        expiry = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(300)) } catch { return }
            self?.discardIfIdle()
        }
    }
    func discardIfIdle() { if !presented { reset() } }
    private func reset() {
        expiry?.cancel()
        web?.navigationDelegate = nil
        web?.stopLoading()
        web = nil; key = nil; error = nil; loading = true
    }
    func prepare(force: Bool = false) {
        guard !force, web != nil, authorized, error == nil else {
            reset()
            guard let cookie else {
                if presented { error = "请先回聊天页连接柯，再来开局。" }
                return
            }
            create(cookie)
            if !presented { scheduleExpiry() }
            return
        }
        if presented { expiry?.cancel() }
    }
    private func create(_ cookie: HTTPCookie) {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = WKWebsiteDataStore(forIdentifier: UUID(uuidString: "9BBBCD80-2893-4C50-BEB1-13CB7E6279E2")!)
        let web = WKWebView(frame: .zero, configuration: config)
        web.isOpaque = false
        web.backgroundColor = .clear
        web.navigationDelegate = self
        key = cookie.value
        self.web = web
        Task { @MainActor [weak web] in
            guard let web, web === self.web else { return }
            await web.configuration.websiteDataStore.httpCookieStore.setCookie(cookie)
            guard web === self.web else { return }
            guard authorized else { failed(); return }
            web.load(URLRequest(url: Self.url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 25))
        }
    }
    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        let url = action.request.url?.absoluteString.split(separator: "#").first.map(String.init)
        decisionHandler(url == Self.url.absoluteString ? .allow : .cancel)
    }
    func webView(_ webView: WKWebView, decidePolicyFor response: WKNavigationResponse, decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void) {
        let ok = (response.response as? HTTPURLResponse)?.statusCode == 200
        if !ok { failed() }
        decisionHandler(ok ? .allow : .cancel)
    }
    func failed() { loading = false; error = "牌桌暂时没连上，请稍后重试。" }
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) { loading = false; error = nil }
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) { failed() }
    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) { failed() }
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) { failed() }
}

import SwiftUI
import UIKit
import WebKit
import WidgetKit

/// 웹 화면(index.html)을 그대로 띄우고, bridge.js가 보내는 일정을 위젯·라이브 액티비티로 넘긴다.
@MainActor
final class WebHost: NSObject, ObservableObject {
    static let shared = WebHost()

    /// 웹 화면의 시간대별 배경색 (상태 막대 뒤까지 같은 색으로)
    @Published var background: Color = MeterPalette.at(Date()).bg.color
    @Published var dark: Bool = MeterPalette.at(Date()).isDark

    let webView: WKWebView
    private(set) var snapshot: MeterSnapshot?
    private var backgroundedAt: Date?
    private var tick: Timer?
    private var pendingReload = false

    override init() {
        let config = WKWebViewConfiguration()
        config.setURLSchemeHandler(WebAssets.shared, forURLScheme: WebAssets.scheme)
        config.websiteDataStore = .default()
        config.allowsInlineMediaPlayback = true
        config.preferences.javaScriptCanOpenWindowsAutomatically = false
        let ucc = WKUserContentController()
        config.userContentController = ucc

        webView = WKWebView(frame: .zero, configuration: config)
        super.init()

        ucc.addUserScript(WKUserScript(source: Self.bridgeSource(), injectionTime: .atDocumentStart, forMainFrameOnly: true))
        ucc.add(MessageProxy(host: self), name: "tm")
        ucc.addScriptMessageHandler(ReplyProxy(), contentWorld: .page, name: "tmReply")

        let bg = MeterPalette.at(Date()).bg
        webView.isOpaque = false
        webView.backgroundColor = UIColor(red: bg.r, green: bg.g, blue: bg.b, alpha: 1)
        webView.scrollView.backgroundColor = .clear
        webView.scrollView.contentInsetAdjustmentBehavior = .never
        webView.scrollView.bounces = false
        webView.scrollView.alwaysBounceVertical = false
        webView.allowsLinkPreview = false
        webView.allowsBackForwardNavigationGestures = false
        if #available(iOS 16.4, *) { webView.isInspectable = true }
        webView.navigationDelegate = self
        webView.uiDelegate = self

        snapshot = SnapshotStore.load()
        webView.load(URLRequest(url: WebAssets.startURL))
        WebFiles.checkForUpdate()
    }

    // MARK: 페이지 앞에 붙이는 스크립트

    static func bridgeSource() -> String {
        var prefix = ""
        let args = ProcessInfo.processInfo.arguments
        if args.contains("-demo") {
            prefix = "window.__tmRestore=" + demoRestoreJSON() + ";\n"
        } else if let backup = WebFiles.loadBackup(),
                  let d = try? JSONSerialization.data(withJSONObject: backup),
                  let s = String(data: d, encoding: .utf8) {
            prefix = "window.__tmRestore=" + s + ";\n"
        }
        let bridge = Bundle.main.url(forResource: "bridge", withExtension: "js")
            .flatMap { try? String(contentsOf: $0, encoding: .utf8) } ?? ""
        return prefix + bridge
    }

    /// 화면 확인용 예시 일정 (-demo로 실행할 때만)
    static func demoRestoreJSON() -> String {
        let now = Date().ms, m = 60_000.0
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        let f = DateFormatter()
        f.calendar = cal
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        let from = f.string(from: today.addingTimeInterval(-3 * 86_400))
        let dl = today.addingTimeInterval(2 * 86_400 - 60).ms
        let events: [[String: Any]] = [
            ["id": "a1", "title": "워크스테이션 프레임 조립", "cat": "project", "src": "manual", "kind": "block", "start": now - 25 * m, "end": now + 35 * m, "place": "작업실"],
            ["id": "a2", "title": "공업디자인 스튜디오", "cat": "class", "src": "feed", "kind": "block", "start": now + 50 * m, "end": now + 170 * m, "place": "조형관 302"],
            ["id": "a3", "title": "렌더링 공부", "cat": "study", "src": "manual", "kind": "block", "start": now + 200 * m, "end": now + 260 * m],
            ["id": "r1", "title": "매일 스케치", "cat": "study", "src": "manual", "kind": "block",
             "repeat": ["days": [0, 1, 2, 3, 4, 5, 6], "st": "21:00", "et": "22:00", "from": from, "until": NSNull()] as [String: Any],
             "skips": [String]()],
            ["id": "d1", "title": "조명 과제 제출", "cat": "project", "src": "feed", "kind": "deadline", "at": dl]
        ]
        let st: [String: Any] = ["v": 1, "zoom": 2, "rev": now, "goals": [String: String](), "checks": [String: String](), "events": events]
        let stJSON = (try? JSONSerialization.data(withJSONObject: st)).flatMap { String(data: $0, encoding: .utf8) } ?? "{}"
        let restore: [String: Any] = ["timemeter.v1": stJSON, "__force": true]
        return (try? JSONSerialization.data(withJSONObject: restore)).flatMap { String(data: $0, encoding: .utf8) } ?? "{}"
    }

    // MARK: 웹 → 앱 메시지

    func handle(type: String, data: Any?) {
        switch type {
        case "snapshot":
            if let s = data as? String, let d = s.data(using: .utf8), let snap = MeterSnapshot.decode(d) {
                receive(snap, raw: d)
            }
        case "backup":
            if let s = data as? String { WebFiles.saveBackup(s) }
        case "theme":
            if let s = data as? String, let rgb = MeterPalette.RGB(hexString: s) {
                background = rgb.color
                dark = rgb.luminance < 0.4
                webView.backgroundColor = UIColor(red: rgb.r, green: rgb.g, blue: rgb.b, alpha: 1)
            }
        case "haptic":
            haptic((data as? [NSNumber])?.map { $0.doubleValue } ?? [30])
        case "wake":
            UIApplication.shared.isIdleTimerDisabled = (data as? NSNumber)?.boolValue ?? false
        default:
            break
        }
    }

    private func receive(_ snap: MeterSnapshot, raw: Data) {
        let changed = !snap.sameContent(as: snapshot)
        snapshot = snap
        SnapshotStore.save(raw)
        if changed { WidgetCenter.shared.reloadAllTimelines() }
        Task { await LiveActivityController.shared.sync(snapshot: snap) }
        BackgroundRefresh.schedule(snapshot: snap)
    }

    private func haptic(_ pattern: [Double]) {
        let g = UIImpactFeedbackGenerator(style: .rigid)
        g.prepare()
        var t = 0.0
        for (i, ms) in pattern.prefix(8).enumerated() {
            if i % 2 == 0 {
                DispatchQueue.main.asyncAfter(deadline: .now() + t) { g.impactOccurred(intensity: 0.9) }
            }
            t += max(0, ms) / 1000
        }
    }

    // MARK: 앱 상태

    func scenePhaseChanged(_ phase: ScenePhase) {
        switch phase {
        case .active:
            if let at = backgroundedAt, Date().timeIntervalSince(at) > 3600, pendingReload {
                pendingReload = false
                webView.reload()
            }
            backgroundedAt = nil
            startTick()
            WebFiles.checkForUpdate { [weak self] updated in
                guard updated else { return }
                Task { @MainActor in self?.pendingReload = true }
            }
            Task { await LiveActivityController.shared.sync(snapshot: snapshot) }
        case .background:
            backgroundedAt = Date()
            stopTick()
            requestSnapshot()
            BackgroundRefresh.schedule(snapshot: snapshot)
        default:
            break
        }
    }

    /// 페이지에 지금 일정을 바로 보내 달라고 한다 (앱이 뒤로 갈 때). 답은 "snapshot" 메시지로 온다.
    func requestSnapshot() {
        webView.evaluateJavaScript("if (window.__tm) { window.__tm.backup(); window.__tm.snapshotJSON(); } void 0;", completionHandler: nil)
    }

    private func startTick() {
        tick?.invalidate()
        tick = Timer.scheduledTimer(withTimeInterval: 20, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                await LiveActivityController.shared.sync(snapshot: self.snapshot)
            }
        }
    }

    private func stopTick() {
        tick?.invalidate()
        tick = nil
    }

    // MARK: 창 찾기 (알림창 띄우기)

    private var topController: UIViewController? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let window = scenes.flatMap { $0.windows }.first { $0.isKeyWindow } ?? scenes.first?.windows.first
        var vc = window?.rootViewController
        while let p = vc?.presentedViewController { vc = p }
        return vc
    }
}

// MARK: - 링크·알림창

extension WebHost: WKNavigationDelegate, WKUIDelegate {
    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction) async -> WKNavigationActionPolicy {
        guard let url = navigationAction.request.url else { return .cancel }
        let scheme = url.scheme?.lowercased() ?? ""
        if scheme == WebAssets.scheme || scheme == "about" || scheme == "blob" || scheme == "data" { return .allow }
        if navigationAction.targetFrame?.isMainFrame == false && (scheme == "https" || scheme == "http") { return .allow }
        // 바깥 링크(노션 안내 등)는 사파리로
        _ = await UIApplication.shared.open(url)
        return .cancel
    }

    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if let url = navigationAction.request.url { UIApplication.shared.open(url) }
        return nil
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        webView.reload()
    }

    func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo) async {
        await withCheckedContinuation { (cont: CheckedContinuation<Void, Never>) in
            let a = UIAlertController(title: nil, message: message, preferredStyle: .alert)
            a.addAction(UIAlertAction(title: "확인", style: .default) { _ in cont.resume() })
            if let vc = topController { vc.present(a, animated: true) } else { cont.resume() }
        }
    }

    func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo) async -> Bool {
        await withCheckedContinuation { (cont: CheckedContinuation<Bool, Never>) in
            let a = UIAlertController(title: nil, message: message, preferredStyle: .alert)
            a.addAction(UIAlertAction(title: "취소", style: .cancel) { _ in cont.resume(returning: false) })
            a.addAction(UIAlertAction(title: "확인", style: .default) { _ in cont.resume(returning: true) })
            if let vc = topController { vc.present(a, animated: true) } else { cont.resume(returning: false) }
        }
    }
}

// MARK: - 메시지 받는 곳 (WKUserContentController가 강하게 잡고 있어서 따로 둔다)

@MainActor
final class MessageProxy: NSObject, WKScriptMessageHandler {
    weak var host: WebHost?
    init(host: WebHost) { self.host = host }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let body = message.body as? [String: Any], let type = body["type"] as? String else { return }
        host?.handle(type: type, data: body["data"])
    }
}

/// 답이 필요한 요청: 클립보드, 막힌 요청 다시 보내기
@MainActor
final class ReplyProxy: NSObject, WKScriptMessageHandlerWithReply {
    func userContentController(_ userContentController: WKUserContentController,
                               didReceive message: WKScriptMessage) async -> (Any?, String?) {
        guard let body = message.body as? [String: Any], let op = body["op"] as? String else { return (nil, "bad request") }
        switch op {
        case "clipRead":
            return (UIPasteboard.general.string ?? "", nil)
        case "clipWrite":
            UIPasteboard.general.string = body["text"] as? String ?? ""
            return (true, nil)
        case "fetch":
            return await Self.fetch(body)
        default:
            return (nil, "unknown op")
        }
    }

    private static func fetch(_ body: [String: Any]) async -> (Any?, String?) {
        guard let s = body["url"] as? String, let url = URL(string: s), url.scheme == "https" else { return (nil, "bad url") }
        var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 30)
        req.httpMethod = (body["method"] as? String)?.uppercased() ?? "GET"
        if let h = body["headers"] as? [String: Any] {
            for (k, v) in h { if let v = v as? String { req.setValue(v, forHTTPHeaderField: k) } }
        }
        if let b = body["body"] as? String, !b.isEmpty, req.httpMethod != "GET" { req.httpBody = b.data(using: .utf8) }
        do {
            let (data, resp) = try await URLSession.shared.data(for: req)
            let http = resp as? HTTPURLResponse
            let text = String(data: data, encoding: .utf8) ?? ""
            let result: [String: Any] = [
                "status": http?.statusCode ?? 200,
                "body": text,
                "type": http?.value(forHTTPHeaderField: "Content-Type") ?? "text/plain"
            ]
            return (result, nil)
        } catch {
            return (nil, "network")
        }
    }
}

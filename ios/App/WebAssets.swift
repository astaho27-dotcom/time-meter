import Foundation
import WebKit

/// 웹 화면 파일을 앱 안에서 내준다 (timemeter://app/…).
///
/// - 빌드할 때 넣어 둔 index.html(Web 폴더)과, GitHub Pages에서 새로 받아 둔 index.html 중 버전이 높은 쪽을 쓴다.
///   그래서 웹 앱을 고치면 아이폰 앱도 다시 빌드하지 않고 따라간다.
/// - 주소(origin)가 늘 같아서 이 기기 저장(localStorage)이 유지된다.
@MainActor
final class WebAssets: NSObject, WKURLSchemeHandler {
    static let shared = WebAssets()
    static let scheme = "timemeter"
    static let startURL = URL(string: "timemeter://app/index.html")!

    private var stopped = Set<ObjectIdentifier>()

    // MARK: WKURLSchemeHandler

    func webView(_ webView: WKWebView, start urlSchemeTask: WKURLSchemeTask) {
        guard let url = urlSchemeTask.request.url else {
            urlSchemeTask.didFailWithError(URLError(.badURL))
            return
        }
        var name = url.path
        while name.hasPrefix("/") { name.removeFirst() }
        if name.isEmpty { name = "index.html" }
        if name.contains("..") {
            respond(urlSchemeTask, url: url, status: 404, data: Data(), type: "text/plain")
            return
        }
        if let data = WebFiles.file(named: name) {
            respond(urlSchemeTask, url: url, status: 200, data: data, type: WebFiles.mime(name))
            return
        }
        if name == "index.html" {
            // 빌드에 웹 파일이 빠졌고 받아 둔 것도 없으면 바로 받아 온다
            let key = ObjectIdentifier(urlSchemeTask)
            WebFiles.download { data in
                Task { @MainActor [weak self] in
                    guard let self, !self.stopped.contains(key) else { return }
                    let body = data ?? Data(WebFiles.offlinePage.utf8)
                    self.respond(urlSchemeTask, url: url, status: 200, data: body, type: "text/html; charset=utf-8")
                }
            }
            return
        }
        respond(urlSchemeTask, url: url, status: 404, data: Data(), type: "text/plain")
    }

    func webView(_ webView: WKWebView, stop urlSchemeTask: WKURLSchemeTask) {
        stopped.insert(ObjectIdentifier(urlSchemeTask))
    }

    private func respond(_ task: WKURLSchemeTask, url: URL, status: Int, data: Data, type: String) {
        let headers = [
            "Content-Type": type,
            "Content-Length": String(data.count),
            "Cache-Control": "no-store",
            "Access-Control-Allow-Origin": "*"
        ]
        let resp: URLResponse = HTTPURLResponse(url: url, statusCode: status, httpVersion: "HTTP/1.1", headerFields: headers)
            ?? URLResponse(url: url, mimeType: type, expectedContentLength: data.count, textEncodingName: "utf-8")
        task.didReceive(resp)
        task.didReceive(data)
        task.didFinish()
    }
}

/// 웹 파일 위치·버전·백업. 어느 스레드에서 불러도 된다.
enum WebFiles {
    static let remoteIndex = URL(string: "https://astaho27-dotcom.github.io/time-meter/index.html")!

    // MARK: 파일 위치

    static var supportDir: URL {
        let base = (try? FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                                  appropriateFor: nil, create: true))
            ?? FileManager.default.temporaryDirectory
        return base
    }
    static var downloadedIndex: URL { supportDir.appendingPathComponent("web/index.html") }
    static var backupURL: URL { supportDir.appendingPathComponent("web-backup.json") }
    static var bundledDir: URL? { Bundle.main.url(forResource: "Web", withExtension: nil) }

    // MARK: 어떤 index.html을 쓸지

    static func file(named name: String) -> Data? {
        if name == "index.html" { return bestIndex() }
        if let dir = bundledDir, let d = try? Data(contentsOf: dir.appendingPathComponent(name)) { return d }
        return nil
    }

    static func bestIndex() -> Data? {
        let bundled = bundledDir.flatMap { try? Data(contentsOf: $0.appendingPathComponent("index.html")) }
        let downloaded = try? Data(contentsOf: downloadedIndex)
        switch (bundled, downloaded) {
        case let (b?, d?):
            return compareVersions(version(of: d), version(of: b)) >= 0 ? d : b
        case let (b?, nil): return b
        case let (nil, d?): return d
        default: return nil
        }
    }

    /// index.html 안의 const VER='0.6'
    static func version(of data: Data) -> String {
        guard let s = String(data: data.prefix(40_000), encoding: .utf8) ?? String(data: data, encoding: .utf8),
              let r = s.range(of: "const VER='") else { return "0" }
        let rest = s[r.upperBound...]
        guard let end = rest.firstIndex(of: "'") else { return "0" }
        return String(rest[..<end])
    }

    static func compareVersions(_ a: String, _ b: String) -> Int {
        let pa = a.split(separator: ".").map { Int($0) ?? 0 }, pb = b.split(separator: ".").map { Int($0) ?? 0 }
        for i in 0..<max(pa.count, pb.count) {
            let x = i < pa.count ? pa[i] : 0, y = i < pb.count ? pb[i] : 0
            if x != y { return x < y ? -1 : 1 }
        }
        return 0
    }

    static func mime(_ name: String) -> String {
        let ext = (name as NSString).pathExtension.lowercased()
        switch ext {
        case "html": return "text/html; charset=utf-8"
        case "js": return "text/javascript; charset=utf-8"
        case "css": return "text/css; charset=utf-8"
        case "json", "webmanifest": return "application/json"
        case "png": return "image/png"
        case "svg": return "image/svg+xml"
        default: return "application/octet-stream"
        }
    }

    // MARK: 새 버전 받기

    private static let lastCheckKey = "web.lastCheck"

    /// 3시간에 한 번 GitHub Pages의 index.html을 확인한다. 받은 파일은 다음에 화면을 열 때 쓰인다.
    static func checkForUpdate(force: Bool = false, done: ((Bool) -> Void)? = nil) {
        let ud = UserDefaults.standard
        let last = ud.double(forKey: lastCheckKey)
        if !force && Date().timeIntervalSince1970 - last < 3 * 3600 { done?(false); return }
        ud.set(Date().timeIntervalSince1970, forKey: lastCheckKey)
        download { data in
            guard let data else { done?(false); return }
            let old = try? Data(contentsOf: downloadedIndex)
            if old == data { done?(false); return }
            try? FileManager.default.createDirectory(at: downloadedIndex.deletingLastPathComponent(), withIntermediateDirectories: true)
            do {
                try data.write(to: downloadedIndex, options: .atomic)
                done?(true)
            } catch {
                done?(false)
            }
        }
    }

    static func download(_ done: @escaping (Data?) -> Void) {
        var req = URLRequest(url: remoteIndex, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
        req.setValue("no-cache", forHTTPHeaderField: "Cache-Control")
        URLSession.shared.dataTask(with: req) { data, resp, _ in
            guard let data, (resp as? HTTPURLResponse)?.statusCode == 200, data.count < 4_000_000,
                  let html = String(data: data, encoding: .utf8),
                  html.contains("time.meter"), html.contains("function buildOcc") else { done(nil); return }
            done(data)
        }.resume()
    }

    // MARK: 이 기기 저장 백업

    static func saveBackup(_ json: String) {
        guard let d = json.data(using: .utf8),
              (try? JSONSerialization.jsonObject(with: d)) as? [String: Any] != nil else { return }
        try? d.write(to: backupURL, options: .atomic)
    }

    static func loadBackup() -> [String: String]? {
        guard let d = try? Data(contentsOf: backupURL),
              let obj = try? JSONSerialization.jsonObject(with: d) as? [String: Any] else { return nil }
        var out: [String: String] = [:]
        for (k, v) in obj { if let s = v as? String { out[k] = s } }
        return out.isEmpty ? nil : out
    }

    static let offlinePage = """
    <!doctype html><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
    <body style="margin:0;height:100vh;display:flex;align-items:center;justify-content:center;background:#EBEBE8;color:#141414;font:15px -apple-system,sans-serif;text-align:center">
    <div><b style="font-family:Menlo,monospace">time.meter</b><p>화면 파일을 받지 못했어요.<br>인터넷에 연결한 뒤 앱을 다시 열어 주세요.</p></div>
    """
}

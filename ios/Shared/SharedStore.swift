import Foundation

/// 앱과 위젯이 함께 쓰는 저장 공간(App Group).
///
/// Sideloadly 같은 도구로 무료 Apple ID 서명을 하면 그룹 이름이 바뀔 수 있어서,
/// 이름을 코드에 박아 두지 않고 앱에 들어 있는 프로비저닝 프로파일에서 실제 그룹 이름을 읽는다.
enum AppGroup {
    static let preferred = "group.com.astaho27.timemeter"

    static let identifier: String? = {
        let groups = provisionedGroups()
        if let g = groups.first(where: { $0.lowercased().contains("timemeter") }) { return g }
        if let g = groups.first { return g }
        return preferred
    }()

    static var containerURL: URL? {
        guard let id = identifier else { return nil }
        return FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: id)
    }

    /// embedded.mobileprovision 안의 Entitlements → com.apple.security.application-groups
    static func provisionedGroups() -> [String] {
        guard let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
              let data = try? Data(contentsOf: url) else { return [] }
        guard let start = data.range(of: Data("<?xml".utf8)),
              let end = data.range(of: Data("</plist>".utf8), in: start.lowerBound..<data.endIndex) else { return [] }
        let plistData = data.subdata(in: start.lowerBound..<end.upperBound)
        guard let plist = try? PropertyListSerialization.propertyList(from: plistData, options: [], format: nil) as? [String: Any],
              let ent = plist["Entitlements"] as? [String: Any],
              let groups = ent["com.apple.security.application-groups"] as? [String] else { return [] }
        return groups
    }
}

/// 일정 스냅숏 파일. 앱이 쓰고 위젯이 읽는다.
enum SnapshotStore {
    static let fileName = "snapshot.json"

    static var sharedURL: URL? { AppGroup.containerURL?.appendingPathComponent(fileName) }

    /// 앱 자신의 저장 공간 (그룹을 못 쓸 때, 그리고 백그라운드 갱신용)
    static var localURL: URL? {
        guard let dir = try? FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                                     appropriateFor: nil, create: true) else { return nil }
        return dir.appendingPathComponent(fileName)
    }

    static var canShare: Bool { AppGroup.containerURL != nil }

    static func save(_ data: Data) {
        for url in [sharedURL, localURL].compactMap({ $0 }) {
            try? data.write(to: url, options: .atomic)
        }
    }

    static func load() -> MeterSnapshot? {
        for url in [sharedURL, localURL].compactMap({ $0 }) {
            if let d = try? Data(contentsOf: url), let s = MeterSnapshot.decode(d) { return s }
        }
        return nil
    }
}

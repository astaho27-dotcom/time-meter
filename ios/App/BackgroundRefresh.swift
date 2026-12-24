import BackgroundTasks
import Foundation

/// 앱이 닫혀 있을 때도 가끔 깨어나 라이브 액티비티를 다음 일정으로 넘긴다.
/// (언제 깨울지는 iOS가 정한다. 늦게 와도 라이브 액티비티의 '낡은 화면'이 그 사이를 메운다.)
enum BackgroundRefresh {
    /// SideStore 같은 도구는 다시 서명할 때 번들 ID와 함께 Info.plist의 작업 이름도 바꾼다.
    /// 이름이 어긋나면 iOS가 등록을 거절하므로, 코드에 박아 두지 않고 Info.plist에 있는 이름을 쓴다.
    static let identifier: String = {
        let ids = Bundle.main.object(forInfoDictionaryKey: "BGTaskSchedulerPermittedIdentifiers") as? [String]
        return ids?.first ?? "com.astaho27.timemeter.refresh"
    }()

    static func schedule(snapshot: MeterSnapshot?) {
        let now = Date()
        var when = now.addingTimeInterval(30 * 60)
        if let snap = snapshot,
           let b = snap.boundaries(after: now.addingTimeInterval(30), until: now.addingTimeInterval(12 * 3600)).first {
            when = b.addingTimeInterval(15)
        }
        let req = BGAppRefreshTaskRequest(identifier: identifier)
        req.earliestBeginDate = when
        try? BGTaskScheduler.shared.submit(req)
    }

    @MainActor
    static func run() async {
        let snap = SnapshotStore.load()
        await LiveActivityController.shared.sync(snapshot: snap)
        schedule(snapshot: snap)
    }
}

import BackgroundTasks
import Foundation

/// 앱이 닫혀 있을 때도 가끔 깨어나 라이브 액티비티를 다음 일정으로 넘긴다.
/// (언제 깨울지는 iOS가 정한다. 늦게 와도 라이브 액티비티의 '낡은 화면'이 그 사이를 메운다.)
enum BackgroundRefresh {
    static let identifier = "com.astaho27.timemeter.refresh"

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

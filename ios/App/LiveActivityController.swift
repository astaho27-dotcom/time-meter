import ActivityKit
import UIKit

/// 잠금화면·다이내믹 아일랜드에 지금 일정을 띄운다.
///
/// - 앱을 열면 지금(또는 3시간 안의 다음) 일정으로 시작하고, 앱을 닫아도 남는다.
/// - 일정이 바뀌는 순간에 앱이 깨어나지 못해도, 낡은(stale) 화면이 다음 단계를 스스로 보여 준다.
/// - 끄고 싶으면 아이폰 설정 → 계량기 → 실시간 현황.
@MainActor
final class LiveActivityController {
    static let shared = LiveActivityController()

    private typealias State = MeterActivityAttributes.ContentState

    func sync(snapshot: MeterSnapshot?, now: Date = Date()) async {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }

        var desired: State?
        if let snap = snapshot, !snap.isExhausted(at: now) {
            desired = State.make(from: snap.situation(at: now))
        }
        let running = Activity<MeterActivityAttributes>.activities

        guard let want = desired else {
            for a in running { await a.end(nil, dismissalPolicy: .immediate) }
            return
        }

        if let a = running.first {
            for extra in running.dropFirst() { await extra.end(nil, dismissalPolicy: .immediate) }
            if !Self.same(a.content.state, want) {
                await a.update(ActivityContent(state: want, staleDate: want.staleDate))
            }
        } else if UIApplication.shared.applicationState == .active {
            // 새로 띄우는 건 앱이 앞에 있을 때만 된다
            _ = try? Activity<MeterActivityAttributes>.request(
                attributes: MeterActivityAttributes(),
                content: ActivityContent(state: want, staleDate: want.staleDate),
                pushType: nil
            )
        }
    }

    /// 빈 시간에는 카운트다운 시작점(from)이 매분 바뀌므로 그건 빼고 비교한다
    private static func same(_ a: State, _ b: State) -> Bool {
        if a.phase == "idle" && b.phase == "idle" {
            var x = a
            x.from = b.from
            return x == b
        }
        return a == b
    }
}

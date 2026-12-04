import Foundation
import ActivityKit

/// 잠금화면·다이내믹 아일랜드의 라이브 액티비티.
/// 시스템이 화면을 다시 그릴 때 앱이 깨어 있지 않을 수 있어서,
/// 지금 일정이 끝난 뒤 보여 줄 '다음 일정'까지 미리 담아 둔다.
struct MeterActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        /// "warm" | "now" | "idle"
        var phase: String
        var title: String
        var cat: String
        var seq: Int
        var place: String?
        /// 카운트다운 구간: warm → 예열 시작~일정 시작, now → 일정 시작~끝, idle → 갱신 시각~다음 일정 시작
        var from: Date
        var to: Date
        /// 일정 자체의 시작·끝 (warm·now일 때)
        var blockStart: Date
        var blockEnd: Date
        var next: MeterSlot?
        var then: MeterSlot?

        var isWarm: Bool { phase == "warm" }
        var isIdle: Bool { phase == "idle" }
    }

    var name: String = "계량기"
}

extension MeterActivityAttributes.ContentState {
    /// 지금 상황을 라이브 액티비티 내용으로. 보여 줄 게 없으면 nil
    /// - idleLimit: 빈 시간일 때 다음 일정이 이보다 멀면 띄우지 않는다
    static func make(from s: MeterSituation, idleLimit: TimeInterval = 3 * 3600) -> Self? {
        switch s.phase {
        case .warm:
            guard let f = s.focus, let ws = s.warmStart, let we = s.warmEnd else { return nil }
            return .init(phase: "warm", title: f.title, cat: f.cat, seq: f.seq, place: f.place,
                         from: ws, to: we, blockStart: f.start, blockEnd: f.end, next: s.next, then: s.then)
        case .now:
            guard let f = s.focus else { return nil }
            return .init(phase: "now", title: f.title, cat: f.cat, seq: f.seq, place: f.place,
                         from: f.start, to: f.end, blockStart: f.start, blockEnd: f.end, next: s.next, then: s.then)
        case .idle:
            guard let n = s.next, n.start.timeIntervalSince(s.date) <= idleLimit else { return nil }
            // 분 단위로 맞춰 같은 상황에서 매번 갱신되지 않게
            let from = Calendar.current.dateInterval(of: .minute, for: s.date)?.start ?? s.date
            return .init(phase: "idle", title: n.title, cat: n.cat, seq: n.seq, place: n.place,
                         from: min(from, n.start), to: n.start, blockStart: n.start, blockEnd: n.end, next: s.then, then: nil)
        case .empty:
            return nil
        }
    }

    /// 이 내용이 낡는 시각 (이후엔 위젯이 '다음 일정' 화면으로 바꿔 그린다)
    var staleDate: Date { to }

    /// 끝난 뒤 보여 줄 일정이 하나도 없어서 지워도 되는 시각
    var dismissDate: Date {
        if isIdle { return blockEnd }
        return next?.end ?? to
    }
}

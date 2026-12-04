import Foundation

/// 위젯 고르기 화면과 앱 미리보기에서 쓰는 예시 일정
enum MeterDemo {
    static func snapshot(now: Date) -> MeterSnapshot {
        let n = (Calendar.current.dateInterval(of: .minute, for: now)?.start ?? now).ms
        let m = 60_000.0
        let blocks: [MeterSnapshot.Block] = [
            .init(k: "d1", t: "아침 스케치", c: "study", s: n - 200 * m, e: n - 140 * m, p: nil),
            .init(k: "d2", t: "워크스테이션 프레임 조립", c: "project", s: n - 25 * m, e: n + 35 * m, p: "작업실"),
            .init(k: "d3", t: "공업디자인 스튜디오", c: "class", s: n + 50 * m, e: n + 170 * m, p: "조형관 302"),
            .init(k: "d4", t: "렌더링 공부", c: "study", s: n + 200 * m, e: n + 260 * m, p: nil),
            .init(k: "d5", t: "저녁 약속", c: "personal", s: n + 300 * m, e: n + 390 * m, p: nil)
        ]
        let warms: [MeterSnapshot.Warm] = [
            .init(s: n - 30 * m, e: n - 25 * m, b: 1),
            .init(s: n + 195 * m, e: n + 200 * m, b: 3)
        ]
        let marks: [MeterSnapshot.Mark] = [.init(t: "조명 과제 제출", c: "project", at: n + 1_700 * m)]
        return MeterSnapshot(v: 1, ver: "demo", gen: n, from: n - 720 * m, to: n + 8 * 1_440 * m,
                             blocks: blocks, warms: warms, marks: marks)
    }
}

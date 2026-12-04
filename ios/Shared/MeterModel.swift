import Foundation

// MARK: - 웹 화면이 넘겨 주는 일정 스냅숏 (bridge.js의 snapshot()과 같은 모양)

/// 앞으로 8일 치 일정. 반복 일정·예열·건너뛰기는 웹의 buildOcc가 이미 펼쳐 둔 상태다.
/// 시간 값은 모두 epoch 밀리초.
struct MeterSnapshot: Codable, Equatable {
    struct Block: Codable, Equatable, Hashable {
        var k: String
        var t: String
        var c: String
        var s: Double
        var e: Double
        var p: String?
    }
    struct Warm: Codable, Equatable, Hashable {
        var s: Double
        var e: Double
        var b: Int
    }
    struct Mark: Codable, Equatable, Hashable {
        var t: String
        var c: String
        var at: Double
    }

    var v: Int
    var ver: String?
    var gen: Double
    var from: Double
    var to: Double
    var blocks: [Block]
    var warms: [Warm]
    var marks: [Mark]

    var generated: Date { Date(ms: gen) }
    var coversUntil: Date { Date(ms: to) }

    static func decode(_ data: Data) -> MeterSnapshot? {
        guard let s = try? JSONDecoder().decode(MeterSnapshot.self, from: data), s.v == 1 else { return nil }
        return s
    }

    /// 위젯·라이브 액티비티가 다시 그려야 하는지 판단할 때 쓰는 내용 비교 (생성 시각 제외)
    func sameContent(as other: MeterSnapshot?) -> Bool {
        guard let other else { return false }
        return blocks == other.blocks && warms == other.warms && marks == other.marks
    }
}

extension Date {
    init(ms: Double) { self.init(timeIntervalSince1970: ms / 1000) }
    var ms: Double { timeIntervalSince1970 * 1000 }
}

// MARK: - 카테고리 (index.html의 CATS와 같다)

enum MeterCategory {
    struct Info { let name: String; let code: String; let warm: Bool; let pixel: PixelStyle }
    static func info(_ key: String) -> Info {
        switch key {
        case "class": return Info(name: "수업", code: "CLS", warm: false, pixel: .square)
        case "study": return Info(name: "공부", code: "STD", warm: true, pixel: .dot)
        case "project": return Info(name: "프로젝트", code: "PRJ", warm: true, pixel: .gap)
        case "personal": return Info(name: "개인", code: "PSN", warm: false, pixel: .round)
        default: return Info(name: "기타", code: "ETC", warm: false, pixel: .gap)
        }
    }
}

enum PixelStyle: String, Codable, Hashable {
    case square, dot, gap, round
}

// MARK: - 한 시점의 상황 (index.html의 situation()과 같은 규칙)

/// 화면에 보여 줄 일정 한 칸
struct MeterSlot: Codable, Hashable {
    var title: String
    var cat: String
    var start: Date
    var end: Date
    var place: String?
    /// 오늘 몇 번째 일정인지 (0이면 어제 시작)
    var seq: Int
}

enum MeterPhase: String, Codable, Hashable {
    /// 공부·프로젝트 시작 5분 전 예열
    case warm
    /// 일정 진행 중
    case now
    /// 빈 시간, 다음 일정 기다리는 중
    case idle
    /// 앞으로 일정 없음
    case empty
}

struct MeterDeadline: Hashable {
    var title: String
    var at: Date
}

struct MeterSituation: Hashable {
    var date: Date
    var phase: MeterPhase
    /// warm: 곧 시작할 일정 / now: 진행 중인 일정
    var focus: MeterSlot?
    /// warm일 때 예열 구간
    var warmStart: Date?
    var warmEnd: Date?
    var next: MeterSlot?
    var then: MeterSlot?
    var deadline: MeterDeadline?
    /// 오늘 공부·프로젝트에 쓴 시간
    var focusToday: TimeInterval

    /// 지금 일정의 남은 시간 기준 (warm이면 시작까지)
    var countdownRange: ClosedRange<Date>? {
        switch phase {
        case .warm:
            guard let s = warmStart, let e = warmEnd else { return nil }
            return s...max(s, e)
        case .now:
            guard let f = focus else { return nil }
            return f.start...max(f.start, f.end)
        case .idle:
            guard let n = next else { return nil }
            return min(date, n.start)...n.start
        case .empty:
            return nil
        }
    }

    /// 10분 이하로 남은 진행 중 일정 (웹의 URGENT)
    var urgent: Bool {
        guard phase == .now, let f = focus else { return false }
        return f.end.timeIntervalSince(date) <= 10 * 60
    }
}

extension MeterSnapshot {
    private func slot(_ b: Block, dayStart: Double) -> MeterSlot {
        MeterSlot(title: b.t, cat: b.c, start: Date(ms: b.s), end: Date(ms: b.e),
                  place: (b.p ?? "").isEmpty ? nil : b.p, seq: seq(of: b, dayStart: dayStart))
    }

    /// seqToday: 오늘 0시 이후 시작한 일정 가운데 몇 번째인지
    private func seq(of b: Block, dayStart: Double) -> Int {
        if b.s < dayStart { return 0 }
        var n = 0
        for x in blocks where x.s >= dayStart {
            n += 1
            if x == b { return n }
        }
        return n
    }

    func situation(at date: Date, calendar: Calendar = .current) -> MeterSituation {
        let now = date.ms
        let dayStart = calendar.startOfDay(for: date).ms

        var cur: Block?
        for b in blocks where b.s <= now && now < b.e {
            if cur == nil || b.s > cur!.s { cur = b }
        }
        let warm = warms.first { $0.s <= now && now < $0.e && blocks.indices.contains($0.b) }
        let warmParent = warm.map { blocks[$0.b] }
        let upcoming = blocks.filter { $0.s > now && $0 != warmParent }
        let next = upcoming.first
        let then = upcoming.dropFirst().first
        let dl = marks.filter { $0.at > now }.min { $0.at < $1.at }

        var focusMs = 0.0
        for b in blocks where MeterCategory.info(b.c).warm {
            let a = max(b.s, dayStart), z = min(b.e, now)
            if z > a { focusMs += z - a }
        }

        var s = MeterSituation(date: date, phase: .empty, focus: nil, warmStart: nil, warmEnd: nil,
                               next: next.map { slot($0, dayStart: dayStart) },
                               then: then.map { slot($0, dayStart: dayStart) },
                               deadline: dl.map { MeterDeadline(title: $0.t, at: Date(ms: $0.at)) },
                               focusToday: focusMs / 1000)
        if let w = warm, let p = warmParent {
            s.phase = .warm
            s.focus = slot(p, dayStart: dayStart)
            s.warmStart = Date(ms: w.s)
            s.warmEnd = Date(ms: w.e)
        } else if let c = cur {
            s.phase = .now
            s.focus = slot(c, dayStart: dayStart)
        } else if s.next != nil {
            s.phase = .idle
        }
        return s
    }

    /// 상황이 바뀌는 시각들 (일정·예열의 시작과 끝)
    func boundaries(after date: Date, until limit: Date) -> [Date] {
        let a = date.ms, z = limit.ms
        var set = Set<Double>()
        for b in blocks {
            if b.s > a && b.s <= z { set.insert(b.s) }
            if b.e > a && b.e <= z { set.insert(b.e) }
        }
        for w in warms {
            if w.s > a && w.s <= z { set.insert(w.s) }
            if w.e > a && w.e <= z { set.insert(w.e) }
        }
        // 마무리(10분 전) 표시가 켜지는 순간
        for b in blocks {
            let u = b.e - 10 * 60_000
            if u > a && u <= z && u > b.s { set.insert(u) }
        }
        return set.sorted().map { Date(ms: $0) }
    }

    /// 스냅숏이 너무 오래돼 앞으로의 일정을 모르는지
    func isExhausted(at date: Date) -> Bool { date.ms > to - 3_600_000 }
}

// MARK: - 글자 모양

enum MeterFormat {
    static func hm(_ d: Date) -> String {
        let c = Calendar.current.dateComponents([.hour, .minute], from: d)
        return String(format: "%02d:%02d", c.hour ?? 0, c.minute ?? 0)
    }

    /// 웹의 seqTxt: 0을 Ø로 쓰는 두 자리 순번
    static func seq(_ n: Int) -> String {
        guard n > 0 else { return "--" }
        return String(format: "%02d", n % 100).replacingOccurrences(of: "0", with: "Ø")
    }

    /// 웹의 fmtDur
    static func duration(_ t: TimeInterval) -> String {
        let m = Int((t / 60).rounded())
        if m < 60 { return "\(m)분" }
        let h = m / 60, r = m % 60
        return "\(h)시간" + (r > 0 ? " \(r)분" : "")
    }

    /// 웹의 remainParts: 큰 글자(분 또는 시:분)와 단위
    static func remain(_ t: TimeInterval) -> (big: String, unit: String) {
        let s = Int(ceil(max(0, t)))
        let h = s / 3600, m = s % 3600 / 60
        if h > 0 { return ("\(h):" + String(format: "%02d", m), "시간 남음") }
        return ("\(m)", "분 남음")
    }

    /// 분 단위 남은 시간을 픽셀 숫자용으로 (초를 올림해 분이 0이 되기 전까지 1분으로)
    static func remainMinutes(_ t: TimeInterval) -> (big: String, unit: String) {
        let total = Int(ceil(max(0, t) / 60))
        let h = total / 60, m = total % 60
        if h > 0 { return ("\(h):" + String(format: "%02d", m), "시간 남음") }
        return ("\(total)", "분 남음")
    }

    /// 카운트다운이 h:mm:ss로 길게 나오는지 (한 시간 이상)
    static func isLong(_ r: ClosedRange<Date>) -> Bool {
        r.upperBound.timeIntervalSince(r.lowerBound) >= 3600
    }

    /// 12.05 (웹의 md 앞부분)
    static func monthDay(_ d: Date) -> String {
        let c = Calendar.current.dateComponents([.month, .day], from: d)
        return "\(c.month ?? 0)." + String(format: "%02d", c.day ?? 0)
    }

    /// 다음 일정이 오늘이 아니면 날짜를 붙인다
    static func dayLabel(_ d: Date, from now: Date) -> String? {
        let cal = Calendar.current
        let days = cal.dateComponents([.day], from: cal.startOfDay(for: now), to: cal.startOfDay(for: d)).day ?? 0
        if days == 0 { return nil }
        if days == 1 { return "내일" }
        let c = cal.dateComponents([.month, .day, .weekday], from: d)
        let dow = ["일", "월", "화", "수", "목", "금", "토"][((c.weekday ?? 1) - 1) % 7]
        return "\(c.month ?? 0).\(String(format: "%02d", c.day ?? 0)) (\(dow))"
    }
}

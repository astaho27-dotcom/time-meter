import SwiftUI

/// 라이브 액티비티에 실제로 보여 줄 것.
/// 내용이 낡으면(stale) 앱이 깨어나지 않아도 다음 단계(일정 시작, 다음 일정)를 스스로 보여 준다.
struct MeterLiveDisplay {
    var label: String
    var labelAccent: Bool
    var title: String
    var times: String
    var range: ClosedRange<Date>
    var unit: String
    var accent: Bool
    var next: MeterSlot?
    var paletteDate: Date

    static func resolve(_ s: MeterActivityAttributes.ContentState, stale: Bool, now: Date = Date()) -> MeterLiveDisplay? {
        func span(_ a: Date, _ b: Date) -> ClosedRange<Date> { a...max(a, b) }
        func head(_ seq: Int, _ cat: String) -> String { MeterFormat.seq(seq) + " · " + MeterCategory.info(cat).name }
        let times = MeterFormat.hm(s.blockStart) + "–" + MeterFormat.hm(s.blockEnd)

        if !stale {
            switch s.phase {
            case "warm":
                return MeterLiveDisplay(label: "● 예열 · " + head(s.seq, s.cat), labelAccent: true, title: s.title, times: times,
                                        range: span(s.from, s.to), unit: "시작까지", accent: true, next: s.next, paletteDate: s.from)
            case "idle":
                let day = MeterFormat.dayLabel(s.blockStart, from: s.from)
                return MeterLiveDisplay(label: "빈 시간 · 다음", labelAccent: false, title: s.title,
                                        times: (day.map { $0 + " " } ?? "") + MeterFormat.hm(s.blockStart) + " 시작",
                                        range: span(s.from, s.to), unit: "뒤", accent: false, next: s.next, paletteDate: s.from)
            default:
                return MeterLiveDisplay(label: head(s.seq, s.cat), labelAccent: false, title: s.title, times: times,
                                        range: span(s.from, s.to), unit: "남음", accent: false, next: s.next, paletteDate: s.from)
            }
        }

        // 낡은 뒤: 예열·빈 시간이었다면 그 일정이 시작됐다
        if s.phase == "warm" || s.phase == "idle" {
            if now < s.blockEnd {
                return MeterLiveDisplay(label: head(s.seq, s.cat), labelAccent: false, title: s.title, times: times,
                                        range: span(s.blockStart, s.blockEnd), unit: "남음", accent: false,
                                        next: s.next, paletteDate: s.blockStart)
            }
        }
        // 진행 중이던 일정이 끝났다 → 다음 일정
        let afterThen: MeterSlot? = s.then
        guard let n = s.next else { return nil }
        let nTimes = MeterFormat.hm(n.start) + "–" + MeterFormat.hm(n.end)
        if n.start <= now {
            return MeterLiveDisplay(label: head(n.seq, n.cat), labelAccent: false, title: n.title, times: nTimes,
                                    range: span(n.start, n.end), unit: "남음", accent: false, next: afterThen, paletteDate: n.start)
        }
        return MeterLiveDisplay(label: "빈 시간 · 다음", labelAccent: false, title: n.title, times: MeterFormat.hm(n.start) + " 시작",
                                range: span(min(now, n.start), n.start), unit: "뒤", accent: false, next: afterThen, paletteDate: now)
    }
}

/// 잠금화면·알림 배너
struct MeterLiveLockView: View {
    var state: MeterActivityAttributes.ContentState
    var stale: Bool

    var body: some View {
        let d = MeterLiveDisplay.resolve(state, stale: stale)
        let ink = MeterInk(MeterPalette.at(d?.paletteDate ?? Date()))
        Group {
            if let d {
                VStack(alignment: .leading, spacing: 7) {
                    HStack(spacing: 6) {
                        Text(d.label).font(MeterFont.mono(11)).foregroundColor(d.labelAccent ? ink.acc : ink.mid).lineLimit(1)
                        Spacer(minLength: 4)
                        Text(d.times).font(MeterFont.mono(11)).foregroundColor(ink.mid).lineLimit(1)
                    }
                    HStack(alignment: .lastTextBaseline, spacing: 8) {
                        Text(d.title).font(MeterFont.sans(17)).foregroundColor(ink.ink).lineLimit(1)
                        Spacer(minLength: 4)
                        Text(timerInterval: d.range, countsDown: true)
                            .font(MeterFont.mono(MeterFormat.isLong(d.range) ? 24 : 28, .medium)).monospacedDigit()
                            .foregroundColor(d.accent ? ink.acc : ink.ink)
                            .multilineTextAlignment(.trailing)
                            .lineLimit(1).minimumScaleFactor(0.6)
                            .frame(width: MeterFormat.isLong(d.range) ? 130 : 96, alignment: .trailing)
                    }
                    ProgressView(timerInterval: d.range, countsDown: false, label: { EmptyView() }, currentValueLabel: { EmptyView() })
                        .progressViewStyle(.linear)
                        .tint(d.accent ? ink.acc : ink.ink)
                    HStack(spacing: 6) {
                        if let n = d.next {
                            Text("다음").font(MeterFont.mono(11)).foregroundColor(ink.mid)
                            Text(n.title).font(MeterFont.sans(12.5)).foregroundColor(ink.ink2).lineLimit(1)
                            Spacer(minLength: 4)
                            Text(MeterFormat.hm(n.start)).font(MeterFont.mono(11)).foregroundColor(ink.mid)
                        } else {
                            Text("time.meter").font(MeterFont.mono(11, .medium)).foregroundColor(ink.mid)
                            Spacer(minLength: 0)
                        }
                    }
                }
            } else {
                HStack {
                    Text("time.meter").font(MeterFont.mono(12, .medium)).foregroundColor(ink.ink)
                    Spacer()
                    Text("오늘 일정 끝").font(MeterFont.sans(14)).foregroundColor(ink.mid)
                }
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
    }
}

/// 다이내믹 아일랜드 부품
enum MeterIsland {
    static func ring(_ d: MeterLiveDisplay?) -> some View {
        Group {
            if let d {
                ProgressView(timerInterval: d.range, countsDown: true, label: { EmptyView() }, currentValueLabel: { EmptyView() })
                    .progressViewStyle(.circular)
                    .tint(MeterInk.island.acc)
            } else {
                Circle().stroke(MeterInk.island.mid, lineWidth: 2)
            }
        }
        .frame(width: 20, height: 20)
    }

    /// width는 한 시간 미만(mm:ss) 기준. 한 시간 넘게 남으면 h:mm:ss라 넓히고 글자를 줄인다.
    static func timer(_ d: MeterLiveDisplay?, size: CGFloat, width: CGFloat) -> some View {
        let long = d.map { MeterFormat.isLong($0.range) } ?? false
        return Group {
            if let d {
                Text(timerInterval: d.range, countsDown: true)
                    .font(MeterFont.mono(long ? size * 0.88 : size, .medium)).monospacedDigit()
                    .foregroundColor(d.accent ? MeterInk.island.acc : MeterInk.island.ink)
                    .multilineTextAlignment(.trailing)
                    .lineLimit(1).minimumScaleFactor(0.6)
            } else {
                Text("끝").font(MeterFont.sans(size * 0.8)).foregroundColor(MeterInk.island.mid)
            }
        }
        .frame(width: long ? width * 1.35 : width, alignment: .trailing)
    }

    static func expandedLeading(_ d: MeterLiveDisplay?) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(d?.label ?? "time.meter").font(MeterFont.mono(11))
                .foregroundColor(d?.labelAccent == true ? MeterInk.island.acc : MeterInk.island.mid).lineLimit(1)
            Text(d?.title ?? "오늘 일정 끝").font(MeterFont.sans(15)).foregroundColor(MeterInk.island.ink).lineLimit(1)
        }
        .padding(.leading, 6)
    }

    static func expandedBottom(_ d: MeterLiveDisplay?) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            if let d {
                ProgressView(timerInterval: d.range, countsDown: false, label: { EmptyView() }, currentValueLabel: { EmptyView() })
                    .progressViewStyle(.linear)
                    .tint(d.accent ? MeterInk.island.acc : MeterInk.island.ink)
                HStack(spacing: 6) {
                    Text(d.times).font(MeterFont.mono(11)).foregroundColor(MeterInk.island.mid)
                    Spacer(minLength: 4)
                    if let n = d.next {
                        Text("다음 · " + n.title).font(MeterFont.sans(12)).foregroundColor(MeterInk.island.ink2).lineLimit(1)
                        Text(MeterFormat.hm(n.start)).font(MeterFont.mono(11)).foregroundColor(MeterInk.island.mid)
                    }
                }
            }
        }
        .padding(.horizontal, 6)
    }
}

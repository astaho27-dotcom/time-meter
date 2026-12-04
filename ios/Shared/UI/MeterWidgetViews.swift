import SwiftUI
import WidgetKit

/// 위젯 크기. WidgetKit의 WidgetFamily를 그대로 쓰지 않는 건, 앱 안 미리보기에서도 같은 화면을 그리기 위해서다.
enum MeterWidgetSize {
    case small, medium, rectangular, circular, inline
}

/// 위젯 한 장에 필요한 것
struct MeterWidgetModel {
    var date: Date
    var snap: MeterSnapshot?
    var sit: MeterSituation?

    init(date: Date, snap: MeterSnapshot?) {
        self.date = date
        self.snap = snap
        if let snap, !snap.isExhausted(at: date) { sit = snap.situation(at: date) } else { sit = nil }
    }

    var notice: String? {
        if snap == nil { return "앱을 한 번 열어 주세요" }
        if sit == nil { return "일정 정보가 오래됐어요 · 앱을 열어 주세요" }
        return nil
    }
}

// MARK: - 홈 화면·스탠바이 (작게·중간)

struct MeterHomeWidgetView: View {
    var size: MeterWidgetSize
    var model: MeterWidgetModel
    var ink: MeterInk

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            let medium = size == .medium
            let ix: CGFloat = medium ? 58 : 15
            let f: CGFloat = medium ? 0.62 : 0.56
            let panelX = ix + (medium ? 24 : 22)
            let rightW: CGFloat = medium ? min(118, w * 0.33) : 0
            let panelW = max(60, w - panelX - rightW - (medium ? 14 : 10))
            ZStack(alignment: .topLeading) {
                MeterDial(date: model.date, snap: model.snap, ink: ink, ix: ix, radius: h * 1.7,
                          degPerMin: 0.2, scale: f, hourLabels: medium)
                    .frame(width: w, height: h)
                MeterPanel(model: model, ink: ink, width: panelW, compact: !medium)
                    .frame(width: panelW, height: h, alignment: .leading)
                    .offset(x: panelX)
                if medium {
                    MeterNextColumn(model: model, ink: ink)
                        .frame(width: rightW, height: h - 28, alignment: .topLeading)
                        .offset(x: w - rightW - 12, y: 14)
                }
            }
        }
    }
}

/// 웹 화면 가운데의 큰 숫자 영역
struct MeterPanel: View {
    var model: MeterWidgetModel
    var ink: MeterInk
    var width: CGFloat
    var compact: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let notice = model.notice {
                Text("time.meter").font(MeterFont.mono(compact ? 11 : 12, .medium)).foregroundColor(ink.ink)
                Text(notice).font(MeterFont.sans(compact ? 12 : 13)).foregroundColor(ink.mid)
                    .lineLimit(3).padding(.top, 6)
            } else if let s = model.sit {
                content(s)
            }
        }
    }

    private var kFont: Font { MeterFont.mono(compact ? 10 : 11) }
    private var tFont: Font { MeterFont.sans(compact ? 13.5 : 15) }
    private var sFont: Font { MeterFont.mono(compact ? 10 : 11) }

    @ViewBuilder
    private func content(_ s: MeterSituation) -> some View {
        switch s.phase {
        case .warm:
            if let f = s.focus, let range = s.countdownRange {
                let cat = MeterCategory.info(f.cat)
                HStack(spacing: 6) {
                    Text("● 예열").foregroundColor(ink.acc)
                    Text(MeterFormat.seq(f.seq))
                    Text(cat.name)
                }
                .font(kFont).foregroundColor(ink.mid).lineLimit(1)
                HStack(alignment: .lastTextBaseline, spacing: 5) {
                    Text(timerInterval: range, countsDown: true, showsHours: false)
                        .font(MeterFont.mono(compact ? 24 : 28, .medium)).monospacedDigit()
                        .foregroundColor(ink.acc)
                        .lineLimit(1).minimumScaleFactor(0.6)
                        .frame(width: compact ? 62 : 72, alignment: .leading)
                    Text("시작까지").font(sFont).foregroundColor(ink.ink2)
                }
                .padding(.vertical, compact ? 4 : 6)
                Text(f.title).font(tFont).foregroundColor(ink.ink).lineLimit(2)
                Text(MeterFormat.hm(f.start) + "–" + MeterFormat.hm(f.end)).font(sFont).foregroundColor(ink.mid).padding(.top, 2)
            }
        case .now:
            if let f = s.focus, let range = s.countdownRange {
                let cat = MeterCategory.info(f.cat)
                let rp = MeterFormat.remainMinutes(f.end.timeIntervalSince(s.date))
                HStack(spacing: 6) {
                    Text(MeterFormat.seq(f.seq))
                    Text(cat.name)
                    if s.urgent { Text("● 마무리").foregroundColor(ink.acc) }
                }
                .font(kFont).foregroundColor(ink.mid).lineLimit(1)
                bigRow(rp.big, unit: rp.unit, range: range, style: cat.pixel, color: s.urgent ? ink.acc : ink.ink)
                Text(f.title).font(tFont).foregroundColor(ink.ink).lineLimit(2)
                Text(timeLine(f)).font(sFont).foregroundColor(ink.mid).lineLimit(1).padding(.top, 2)
            }
        case .idle:
            if let n = s.next, let range = s.countdownRange {
                let rp = MeterFormat.remainMinutes(n.start.timeIntervalSince(s.date))
                Text("빈 시간").font(kFont).foregroundColor(ink.mid)
                bigRow(rp.big, unit: rp.unit.replacingOccurrences(of: "남음", with: "뒤"), range: range, style: .gap, color: ink.mid)
                Text("다음 · " + n.title).font(tFont).foregroundColor(ink.ink2).lineLimit(2)
                Text(startLine(n, now: s.date)).font(sFont).foregroundColor(ink.mid).padding(.top, 2)
            }
        case .empty:
            Text("빈 시간").font(kFont).foregroundColor(ink.mid)
            Text("앞으로 일정이\n없어요").font(tFont).foregroundColor(ink.ink).padding(.top, 8)
        }
    }

    private func timeLine(_ f: MeterSlot) -> String {
        var t = MeterFormat.hm(f.start) + "–" + MeterFormat.hm(f.end)
        if !compact, let place = f.place, !place.isEmpty { t += " · " + place }
        return t
    }

    private func startLine(_ n: MeterSlot, now: Date) -> String {
        let day = MeterFormat.dayLabel(n.start, from: now)
        return (day.map { $0 + " " } ?? "") + MeterFormat.hm(n.start) + " 시작"
    }

    /// 픽셀 숫자 + 초까지 가는 작은 시계 + 단위
    private func bigRow(_ big: String, unit: String, range: ClosedRange<Date>, style: PixelStyle, color: Color) -> some View {
        let maxP: CGFloat = compact ? 6 : 7
        let p = PixelText.fit(big, width: width * (compact ? 0.56 : 0.6), max: big.count > 2 ? maxP - 1.5 : maxP)
        return HStack(alignment: .bottom, spacing: 6) {
            PixelText(text: big, pixel: p, style: style, color: color)
            VStack(alignment: .leading, spacing: 1) {
                Text(timerInterval: range, countsDown: true)
                    .font(MeterFont.mono(compact ? 9.5 : 10.5)).monospacedDigit()
                    .foregroundColor(ink.acc)
                    .lineLimit(1).minimumScaleFactor(0.6)
                    .frame(width: MeterFormat.isLong(range) ? (compact ? 50 : 56) : (compact ? 36 : 40), alignment: .leading)
                Text(unit).font(MeterFont.mono(compact ? 9.5 : 10.5)).foregroundColor(ink.ink2).lineLimit(1).fixedSize()
            }
        }
        .padding(.vertical, compact ? 5 : 7)
    }
}

/// 중간 위젯 오른쪽: 다음 · 그다음 · 마감
struct MeterNextColumn: View {
    var model: MeterWidgetModel
    var ink: MeterInk

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            if let s = model.sit {
                let first = s.phase == .idle ? s.then : s.next
                let second = s.phase == .idle ? nil : s.then
                if let n = first { item(s.phase == .idle ? "그다음" : "다음", n, s.date) }
                if let n = second { item("그다음", n, s.date) }
                if first == nil { item(nil, nil, s.date) }
                Spacer(minLength: 0)
                if let d = s.deadline, d.at.timeIntervalSince(s.date) < 7 * 86_400 {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("마감 · " + MeterFormat.monthDay(d.at)).font(MeterFont.mono(10)).foregroundColor(ink.acc)
                        Text(d.title).font(MeterFont.sans(11.5)).foregroundColor(ink.acc).lineLimit(1)
                    }
                }
            }
        }
    }

    private func whenLine(_ n: MeterSlot, now: Date) -> String {
        let day = MeterFormat.dayLabel(n.start, from: now)
        let gap = MeterFormat.duration(n.start.timeIntervalSince(now))
        return (day.map { $0 + " " } ?? "") + MeterFormat.hm(n.start) + " · " + gap + " 후"
    }

    @ViewBuilder
    private func item(_ label: String?, _ n: MeterSlot?, _ now: Date) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(label ?? "다음").font(MeterFont.mono(10)).foregroundColor(ink.mid)
            if let n {
                Text(n.title).font(MeterFont.sans(12.5)).foregroundColor(ink.ink).lineLimit(2)
                Text(whenLine(n, now: now)).font(MeterFont.mono(9.5)).foregroundColor(ink.mid).lineLimit(1)
            } else {
                Text("없음").font(MeterFont.sans(12.5)).foregroundColor(ink.mid)
            }
        }
    }
}

// MARK: - 잠금화면 (단색)

struct MeterAccessoryView: View {
    var size: MeterWidgetSize
    var model: MeterWidgetModel

    var body: some View {
        switch size {
        case .circular: circular
        case .inline: inline
        default: rectangular
        }
    }

    private struct Line {
        var label: String
        var title: String
        var times: String
        var range: ClosedRange<Date>
        var big: String
        var unit: String
        var style: PixelStyle
    }

    private var line: Line? {
        guard let s = model.sit, let range = s.countdownRange else { return nil }
        switch s.phase {
        case .warm:
            guard let f = s.focus else { return nil }
            let left = Int(ceil(max(0, f.start.timeIntervalSince(s.date)) / 60))
            return Line(label: "● 예열 · " + MeterCategory.info(f.cat).code, title: f.title,
                        times: MeterFormat.hm(f.start), range: range, big: "\(left)", unit: "예열", style: MeterCategory.info(f.cat).pixel)
        case .now:
            guard let f = s.focus else { return nil }
            let rp = MeterFormat.remainMinutes(f.end.timeIntervalSince(s.date))
            return Line(label: MeterFormat.seq(f.seq) + " · " + MeterCategory.info(f.cat).name + (s.urgent ? " · 마무리" : ""),
                        title: f.title, times: MeterFormat.hm(f.start) + "–" + MeterFormat.hm(f.end), range: range,
                        big: rp.big, unit: rp.big.contains(":") ? "시간" : "분", style: MeterCategory.info(f.cat).pixel)
        case .idle:
            guard let n = s.next else { return nil }
            let rp = MeterFormat.remainMinutes(n.start.timeIntervalSince(s.date))
            let day: String = MeterFormat.dayLabel(n.start, from: s.date) ?? ""
            let times: String = day.isEmpty ? MeterFormat.hm(n.start) : day + " " + MeterFormat.hm(n.start)
            return Line(label: "빈 시간 · 다음", title: n.title, times: times, range: range,
                        big: rp.big, unit: "뒤", style: .gap)
        case .empty:
            return nil
        }
    }

    private var rectangular: some View {
        VStack(alignment: .leading, spacing: 1) {
            if let l = line {
                HStack(spacing: 4) {
                    Text(l.label).font(MeterFont.mono(11)).lineLimit(1)
                    Spacer(minLength: 2)
                    Text(l.times).font(MeterFont.mono(10)).foregroundStyle(.secondary).lineLimit(1)
                }
                Text(l.title).font(MeterFont.sans(15)).lineLimit(1).widgetAccentable()
                HStack(spacing: 6) {
                    Text(timerInterval: l.range, countsDown: true)
                        .font(MeterFont.mono(13, .medium)).monospacedDigit()
                        .lineLimit(1).minimumScaleFactor(0.7)
                        .frame(width: MeterFormat.isLong(l.range) ? 62 : 44, alignment: .leading)
                    ProgressView(timerInterval: l.range, countsDown: false, label: { EmptyView() }, currentValueLabel: { EmptyView() })
                        .progressViewStyle(.linear)
                }
            } else {
                Text("time.meter").font(MeterFont.mono(11, .medium))
                Text(model.notice ?? "앞으로 일정이 없어요").font(MeterFont.sans(13)).lineLimit(2).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var circular: some View {
        ZStack {
            AccessoryWidgetBackground()
            if let l = line {
                ProgressView(timerInterval: l.range, countsDown: true, label: { EmptyView() }, currentValueLabel: { EmptyView() })
                    .progressViewStyle(.circular)
                    .widgetAccentable()
                VStack(spacing: 2) {
                    PixelText(text: l.big, pixel: l.big.count > 2 ? 2 : 3, style: l.style, color: nil)
                    Text(l.unit).font(MeterFont.mono(9))
                }
            } else {
                Text("—").font(MeterFont.mono(14, .medium))
            }
        }
    }

    private var inline: some View {
        Group {
            if let l = line {
                Text(timerInterval: l.range, countsDown: true) + Text(" · " + l.title)
            } else {
                Text("계량기 · " + (model.notice ?? "일정 없음"))
            }
        }
    }
}

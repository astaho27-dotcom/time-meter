import WidgetKit
import SwiftUI

struct MeterEntry: TimelineEntry {
    let date: Date
    let model: MeterWidgetModel
}

struct MeterProvider: TimelineProvider {
    func placeholder(in context: Context) -> MeterEntry {
        MeterEntry(date: Date(), model: MeterWidgetModel(date: Date(), snap: MeterDemo.snapshot(now: Date())))
    }

    func getSnapshot(in context: Context, completion: @escaping (MeterEntry) -> Void) {
        let now = Date()
        let snap = SnapshotStore.load() ?? (context.isPreview ? MeterDemo.snapshot(now: now) : nil)
        completion(MeterEntry(date: now, model: MeterWidgetModel(date: now, snap: snap)))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<MeterEntry>) -> Void) {
        let now = Date()
        let snap = SnapshotStore.load()
        let dates = MeterTimeline.dates(snap: snap, from: now, minuteDetail: true)
        let entries = dates.map { MeterEntry(date: $0, model: MeterWidgetModel(date: $0, snap: snap)) }
        // 픽셀 숫자는 1분 간격 항목으로 움직이므로, 한 시간마다 새로 받는다
        let reload = snap == nil ? now.addingTimeInterval(6 * 3600) : now.addingTimeInterval(55 * 60)
        completion(Timeline(entries: entries, policy: .after(reload)))
    }
}

/// 위젯 타임라인에 넣을 시각들
enum MeterTimeline {
    static func dates(snap: MeterSnapshot?, from now: Date, minuteDetail: Bool) -> [Date] {
        var set = Set<Date>([now])
        guard let snap else { return [now] }
        let horizon = now.addingTimeInterval(24 * 3600)
        let bounds = snap.boundaries(after: now, until: horizon)
        set.formUnion(bounds)
        // 색이 바뀌는 시각 (30분마다)
        var t = MeterPalette.nextChange(after: now)
        while t <= horizon { set.insert(t); t = t.addingTimeInterval(1800) }
        // 앞으로 한 시간은 남은 '분'이 바뀔 때마다
        if minuteDetail {
            let minuteEnd = now.addingTimeInterval(65 * 60)
            let anchors = snap.boundaries(after: now, until: minuteEnd.addingTimeInterval(3 * 3600))
            for a in anchors {
                var k = 1.0
                while k <= 240 {
                    let d = a.addingTimeInterval(-60 * k)
                    if d <= now { break }
                    if d <= minuteEnd { set.insert(d) }
                    k += 1
                }
            }
            // 일정이 없어도 다이얼은 돈다
            var m = Calendar.current.dateInterval(of: .minute, for: now)?.end ?? now.addingTimeInterval(60)
            while m <= minuteEnd { set.insert(m); m = m.addingTimeInterval(5 * 60) }
        }
        return Array(set.filter { $0 >= now }.sorted().prefix(220))
    }
}

struct MeterWidgetEntryView: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetRenderingMode) private var renderingMode
    var entry: MeterEntry

    var body: some View {
        let pal = MeterPalette.at(entry.date)
        let full = renderingMode == .fullColor
        let ink = full ? MeterInk(pal) : MeterInk.vibrant
        switch family {
        case .accessoryRectangular:
            MeterAccessoryView(size: .rectangular, model: entry.model)
                .containerBackground(for: .widget) { Color.clear }
        case .accessoryCircular:
            MeterAccessoryView(size: .circular, model: entry.model)
                .containerBackground(for: .widget) { Color.clear }
        case .accessoryInline:
            MeterAccessoryView(size: .inline, model: entry.model)
                .containerBackground(for: .widget) { Color.clear }
        case .systemMedium:
            MeterHomeWidgetView(size: .medium, model: entry.model, ink: ink)
                .containerBackground(for: .widget) { full ? ink.bg : Color.clear }
        default:
            MeterHomeWidgetView(size: .small, model: entry.model, ink: ink)
                .containerBackground(for: .widget) { full ? ink.bg : Color.clear }
        }
    }
}

struct MeterWidget: Widget {
    let kind = "TimeMeterWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: MeterProvider()) { entry in
            MeterWidgetEntryView(entry: entry)
        }
        .configurationDisplayName("시간 계량기")
        .description("지금 일정이 얼마나 남았는지, 다음 일정은 언제인지 보여 줘요.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular, .accessoryCircular, .accessoryInline])
        .contentMarginsDisabled()
    }
}

import ActivityKit
import WidgetKit
import SwiftUI

struct MeterLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: MeterActivityAttributes.self) { context in
            let d = MeterLiveDisplay.resolve(context.state, stale: context.isStale)
            let pal = MeterPalette.at(d?.paletteDate ?? Date())
            MeterLiveLockView(state: context.state, stale: context.isStale)
                .activityBackgroundTint(pal.bg.color)
                .activitySystemActionForegroundColor(pal.ink.color)
        } dynamicIsland: { context in
            let d = MeterLiveDisplay.resolve(context.state, stale: context.isStale)
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    MeterIsland.expandedLeading(d)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    MeterIsland.timer(d, size: 24, width: 108)
                        .padding(.trailing, 6)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    MeterIsland.expandedBottom(d)
                }
            } compactLeading: {
                MeterIsland.ring(d)
            } compactTrailing: {
                MeterIsland.timer(d, size: 14, width: 52)
            } minimal: {
                MeterIsland.ring(d)
            }
            .keylineTint(MeterInk.island.acc)
        }
    }
}

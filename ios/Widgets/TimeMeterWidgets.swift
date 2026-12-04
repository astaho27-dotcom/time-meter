import WidgetKit
import SwiftUI

@main
struct TimeMeterWidgets: WidgetBundle {
    var body: some Widget {
        MeterWidget()
        MeterLiveActivity()
    }
}

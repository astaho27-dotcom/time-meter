import SwiftUI
import WidgetKit

/// 위젯·라이브 액티비티를 앱 안에서 그려 보는 화면.
/// 평소에는 안 보이고, 빌드 서버가 화면을 찍을 때 `-gallery home` / `-gallery lock`으로 연다.
struct WidgetGalleryView: View {
    enum Page: String { case home, lock }

    static var requestedPage: Page? {
        let args = ProcessInfo.processInfo.arguments
        guard let i = args.firstIndex(of: "-gallery"), i + 1 < args.count else { return nil }
        return Page(rawValue: args[i + 1])
    }

    /// -galleryShift 40 → 40분 뒤 상황으로
    static var shift: TimeInterval {
        let args = ProcessInfo.processInfo.arguments
        guard let i = args.firstIndex(of: "-galleryShift"), i + 1 < args.count, let m = Double(args[i + 1]) else { return 0 }
        return m * 60
    }

    var page: Page

    var body: some View {
        let now = Date().addingTimeInterval(Self.shift)
        let snap = SnapshotStore.load() ?? MeterDemo.snapshot(now: Date())
        let model = MeterWidgetModel(date: now, snap: snap)
        switch page {
        case .home: home(model)
        case .lock: lock(model, snap: snap, now: now)
        }
    }

    private func home(_ model: MeterWidgetModel) -> some View {
        let pal = MeterPalette.at(model.date)
        let ink = MeterInk(pal)
        return ZStack {
            LinearGradient(colors: [Color(white: 0.42), Color(white: 0.22)], startPoint: .top, endPoint: .bottom).ignoresSafeArea()
            VStack(spacing: 22) {
                Text("홈 화면 위젯 · " + MeterFormat.hm(model.date)).font(MeterFont.mono(12)).foregroundColor(.white.opacity(0.8))
                HStack(spacing: 22) {
                    card(MeterHomeWidgetView(size: .small, model: model, ink: ink), w: 170, h: 170, bg: ink.bg)
                    card(MeterHomeWidgetView(size: .small, model: MeterWidgetModel(date: model.date, snap: nil), ink: ink),
                         w: 170, h: 170, bg: ink.bg)
                }
                card(MeterHomeWidgetView(size: .medium, model: model, ink: ink), w: 362, h: 170, bg: ink.bg)
                let night = MeterInk(.night)
                card(MeterHomeWidgetView(size: .medium, model: model, ink: night), w: 362, h: 170, bg: night.bg)
            }
        }
    }

    private func card<V: View>(_ v: V, w: CGFloat, h: CGFloat, bg: Color) -> some View {
        v.frame(width: w, height: h)
            .background(bg)
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private func lock(_ model: MeterWidgetModel, snap: MeterSnapshot, now: Date) -> some View {
        let state = MeterActivityAttributes.ContentState.make(from: snap.situation(at: now), idleLimit: 24 * 3600)
        let d = state.flatMap { MeterLiveDisplay.resolve($0, stale: false, now: now) }
        let staleD = state.flatMap { MeterLiveDisplay.resolve($0, stale: true, now: $0.staleDate.addingTimeInterval(60)) }
        let pal = MeterPalette.at(d?.paletteDate ?? now)
        return ZStack {
            LinearGradient(colors: [Color(red: 0.16, green: 0.2, blue: 0.3), Color(red: 0.05, green: 0.05, blue: 0.08)],
                           startPoint: .top, endPoint: .bottom).ignoresSafeArea()
            VStack(spacing: 14) {
                // 다이내믹 아일랜드 (작게)
                HStack(spacing: 0) {
                    MeterIsland.ring(d)
                    Spacer()
                    MeterIsland.timer(d, size: 14, width: 52)
                }
                .padding(.horizontal, 12)
                .frame(width: 250, height: 37)
                .background(Capsule().fill(Color.black))
                // 다이내믹 아일랜드 (펼침)
                VStack(spacing: 8) {
                    HStack(alignment: .top) {
                        MeterIsland.expandedLeading(d)
                        Spacer()
                        MeterIsland.timer(d, size: 24, width: 108)
                    }
                    MeterIsland.expandedBottom(d)
                }
                .padding(14)
                .frame(width: 370)
                .background(RoundedRectangle(cornerRadius: 40, style: .continuous).fill(Color.black))

                Text(MeterFormat.hm(now)).font(.system(size: 64, weight: .semibold)).foregroundColor(.white.opacity(0.9))
                HStack(spacing: 10) {
                    MeterAccessoryView(size: .circular, model: model)
                        .frame(width: 72, height: 72)
                    MeterAccessoryView(size: .rectangular, model: model)
                        .frame(width: 172, height: 72)
                }
                .foregroundStyle(.white)
                MeterAccessoryView(size: .inline, model: model).foregroundStyle(.white).font(MeterFont.mono(13))

                if let state {
                    MeterLiveLockView(state: state, stale: false)
                        .background(pal.bg.color)
                        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                        .frame(width: 370)
                    if staleD != nil {
                        MeterLiveLockView(state: state, stale: true)
                            .background(MeterPalette.at(staleD?.paletteDate ?? now).bg.color)
                            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                            .frame(width: 370)
                            .opacity(0.9)
                    }
                }
            }
        }
    }
}

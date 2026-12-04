import SwiftUI
import WebKit

@main
struct TimeMeterApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var host = WebHost.shared

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(host)
        }
        .onChange(of: scenePhase) { _, phase in
            host.scenePhaseChanged(phase)
        }
        .backgroundTask(.appRefresh(BackgroundRefresh.identifier)) {
            await BackgroundRefresh.run()
        }
    }
}

struct RootView: View {
    @EnvironmentObject private var host: WebHost

    var body: some View {
        if let page = WidgetGalleryView.requestedPage {
            WidgetGalleryView(page: page)
        } else {
            ZStack {
                host.background.ignoresSafeArea()
                WebContainer(webView: host.webView).ignoresSafeArea()
            }
            .preferredColorScheme(host.dark ? .dark : .light)
            .animation(.easeInOut(duration: 1.2), value: host.dark)
        }
    }
}

struct WebContainer: UIViewRepresentable {
    let webView: WKWebView
    func makeUIView(context: Context) -> WKWebView { webView }
    func updateUIView(_ uiView: WKWebView, context: Context) {}
}

import Combine
import SwiftData
import SwiftUI

struct ArtworkSession: ViewModifier {
    let journey: RouteProgressService
    let page: String
    @Environment(\.scenePhase) private var scenePhase
    @Query(sort: [
        SortDescriptor(\TravelEntry.date, order: .reverse),
        SortDescriptor(\TravelEntry.key, order: .reverse),
    ]) private var collection: [TravelEntry]
    @State private var queue: ArtworkQueue
    @State private var now = Date.now

    init(journey: RouteProgressService, page: String) {
        self.journey = journey
        self.page = page
        let privateRun = AppEnvironment.isTesting || AppDiagnostics.isStorageDegraded
        let root =
            privateRun
            ? URL.temporaryDirectory.appending(path: "StepJoyPreview-" + UUID().uuidString) : nil
        _queue = State(initialValue: ArtworkQueue(files: ArtworkFiles(root: root)))
    }

    private func policy() {
        let process = ProcessInfo.processInfo
        let powerOK =
            !process.isLowPowerModeEnabled
            && process.thermalState.rawValue < ProcessInfo.ThermalState.serious.rawValue
        queue.update(active: scenePhase == .active, mayPrepare: powerOK)
    }

    func body(content: Content) -> some View {
        let outlook = ArtForecast.current(journey, at: now)
        content
            .environment(queue)
            .environment(\.currentArtForecast, outlook)
            .onChange(of: scenePhase, initial: true) { _, phase in
                policy()
                if phase == .active { now = .now }
                if phase == .background { queue.releaseMemory() }
            }
            .onChange(of: outlook, initial: true) { _, value in
                queue.predict(value)
            }
            .onChange(of: collection.count, initial: true) { _, _ in
                queue.preserve(collection.map(\.art))
            }
            .onChange(of: page) { queue.interaction() }
            .onReceive(
                NotificationCenter.default.publisher(for: ProcessInfo.thermalStateDidChangeNotification)
            ) { _ in policy() }
            .onReceive(NotificationCenter.default.publisher(for: .NSProcessInfoPowerStateDidChange)) {
                _ in policy()
            }
            .onReceive(
                NotificationCenter.default.publisher(for: UIApplication.didReceiveMemoryWarningNotification)
            ) { _ in queue.releaseMemory() }
            .onReceive(Timer.publish(every: 60, on: .main, in: .common).autoconnect()) { date in
                if scenePhase == .active { now = date }
            }
            .simultaneousGesture(DragGesture(minimumDistance: 5).onChanged { _ in queue.interaction() })
    }
}

private struct ForecastKey: EnvironmentKey {
    static let defaultValue = ArtForecast(places: [], light: .daytime, day: "", finish: nil)
}
extension EnvironmentValues {
    var currentArtForecast: ArtForecast {
        get { self[ForecastKey.self] }
        set { self[ForecastKey.self] = newValue }
    }
}

struct TravelImage: View {
    let request: ArtRequest
    @Environment(ArtworkQueue.self) private var queue
    @State private var loaded: ArtRequest?
    @State private var picture: CGImage?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let size = request.art.pixels
        Color.clear
            .aspectRatio(CGFloat(size.0) / CGFloat(size.1), contentMode: .fit)
            .overlay {
                if let picture = loaded == request ? picture : queue.cached(request) {
                    Image(decorative: picture, scale: 1).resizable()
                } else {
                    LinearGradient(
                        colors: [Color(hex: 0x82b3af), Color(hex: 0xf8d59a)], startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                    .overlay {
                        Image(systemName: "mountain.2.fill").font(.largeTitle).foregroundStyle(
                            .white.opacity(0.8))
                    }
                }
            }
            .clipped()
            .accessibilityHidden(true)
            .onDisappear {
                picture = nil
                loaded = nil
            }
            .task(id: request) {
                let result = await queue.image(request)
                guard !Task.isCancelled else { return }
                withAnimation(reduceMotion || request.thumbnail ? nil : .easeOut(duration: 0.16)) {
                    picture = result
                    loaded = request
                }
            }
    }
}

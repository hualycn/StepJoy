import Observation
import UIKit

@MainActor @Observable
final class ArtworkQueue {
    private let files: ArtworkFiles
    private let memory = NSCache<NSString, CGImage>()
    private var waiting: [ArtRequest: [UUID: CheckedContinuation<CGImage?, Never>]] = [:]
    private var visible = [ArtRequest]()
    private var archive = [ArtRequest]()
    private var forecast = [ArtRequest]()
    private var nearby = [ArtRequest]()
    private var running: ArtRequest?
    private var active = true
    private var mayPrepare = true
    private var idleTask: Task<Void, Never>?
    private var scan: Task<Void, Never>?
    private var prediction: Task<Void, Never>?
    private var currentLandscape: ArtRequest?
    private var latestCard: ArtRequest?

    init(files: ArtworkFiles) {
        self.files = files
        memory.totalCostLimit = 20 * 1024 * 1024
    }

    func update(active: Bool, mayPrepare: Bool) {
        self.active = active
        self.mayPrepare = mayPrepare
        pump()
    }

    func interaction() {
        idleTask?.cancel()
        idleTask = Task { [weak self] in
            do { try await Task.sleep(for: .milliseconds(420)) } catch { return }
            self?.idleTask = nil
            self?.pump()
        }
    }

    func releaseMemory() { memory.removeAllObjects() }

    func predict(_ next: ArtForecast) {
        prediction?.cancel()
        forecast.removeAll()
        let candidates = next.candidates
        currentLandscape = candidates.first
        guard let first = candidates.first else { return }
        // 只预解码当前风景。换线或切换时段后，磁盘里已有的候选图无需再次解码。
        prediction = Task { [weak self, files] in
            let missing = await files.missing(Array(candidates.dropFirst()))
            guard !Task.isCancelled, let self else { return }
            self.forecast = ([first] + missing).filter { $0 != self.running && self.cached($0) == nil }
            self.pump()
        }
    }

    func preserve(_ collection: [TravelArtwork]) {
        scan?.cancel()
        latestCard = collection.first(where: { $0.kind == .postcard }).map { ArtRequest(art: $0, collected: true) }
        scan = Task { [weak self, files] in
            let requests = collection.map { ArtRequest(art: $0, collected: true) }
            let missing = await files.missing(requests)
            guard !Task.isCancelled, let self else { return }
            // 首屏使用最新明信片原图，其他缩略图在浏览时按页请求。
            let nearby =
                [self.latestCard].compactMap { $0 }
                + requests.filter { $0 != self.latestCard }.prefix(10).map {
                    ArtRequest(art: $0.art, thumbnail: !$0.art.isStamp, collected: true)
                }
            self.archive = (nearby.filter { self.cached($0) == nil } + missing.filter { !nearby.contains($0) })
                .filter { $0 != self.running }
            self.pump()
        }
    }

    func preheat(_ requests: [ArtRequest]) {
        nearby = requests.filter { !archive.contains($0) && running != $0 && cached($0) == nil }
        pump()
    }

    private func cacheKey(_ request: ArtRequest) -> NSString {
        (request.art.identity + (request.thumbnail ? ".thumb" : "") + (request.collected ? ".saved" : ""))
            as NSString
    }

    func cached(_ request: ArtRequest) -> CGImage? {
        memory.object(forKey: cacheKey(request))
    }

    func image(_ request: ArtRequest) async -> CGImage? {
        if let hit = cached(request) { return hit }
        let token = UUID()
        return await withTaskCancellationHandler {
            await withCheckedContinuation { waiter in
                guard !Task.isCancelled else {
                    waiter.resume(returning: nil)
                    return
                }
                waiting[request, default: [:]][token] = waiter
                if running != request && !visible.contains(request) { visible.append(request) }
                pump()
            }
        } onCancel: {
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.waiting[request]?.removeValue(forKey: token)?.resume(returning: nil)
                if self.waiting[request]?.isEmpty == true {
                    self.waiting.removeValue(forKey: request)
                    self.deferred.remove(request)
                    self.visible.removeAll { $0 == request }
                }
            }
        }
    }

    func postcardData(_ art: TravelArtwork) async -> Data? {
        guard art.kind == .postcard else { return nil }
        if let existing = await files.originalCard(art) { return existing }
        let request = ArtRequest(art: art, collected: true)
        memory.removeObject(forKey: cacheKey(request))
        guard await image(request) != nil else { return nil }
        return await files.originalCard(art)
    }

    private var deferred = Set<ArtRequest>()

    private func pump() {
        guard active, running == nil else { return }
        let item: ArtRequest
        let readingOnly: Bool
        if let next = visible.first(where: { idleTask == nil || !deferred.contains($0) }) {
            item = next
            visible.removeAll { $0 == item }
            readingOnly = idleTask != nil
        } else {
            guard idleTask == nil, mayPrepare else { return }
            readingOnly = false
            if !archive.isEmpty {
                item = archive.removeFirst()
            } else if !nearby.isEmpty {
                item = nearby.removeFirst()
            } else if !forecast.isEmpty {
                item = forecast.removeFirst()
            } else {
                return
            }
        }
        running = item
        Task(priority: waiting[item] == nil ? .utility : .userInitiated) {
            let result = await files.load(item, readOnly: readingOnly)
            running = nil
            if readingOnly && result == nil {
                if waiting[item] != nil {
                    deferred.insert(item)
                    visible.append(item)
                }
            } else {
                deferred.remove(item)
                // 其余候选图只写磁盘，避免 12 张大图把当前画面和手账缩略图挤出内存。
                if let result,
                    waiting[item] != nil || item == currentLandscape || item == latestCard || item.thumbnail
                        || (item.collected && item.art.isStamp)
                {
                    memory.setObject(result, forKey: cacheKey(item), cost: result.bytesPerRow * result.height)
                }
                if let callbacks = waiting.removeValue(forKey: item) {
                    for callback in callbacks.values { callback.resume(returning: result) }
                }
                archive.removeAll { $0 == item }
                forecast.removeAll { $0 == item }
                nearby.removeAll { $0 == item }
            }
            pump()
        }
    }
}

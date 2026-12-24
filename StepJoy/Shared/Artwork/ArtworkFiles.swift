import Foundation
import ImageIO
import OSLog
import UniformTypeIdentifiers

// 只有这个 actor 访问图片文件。它也限制了同时绘制的数量。
actor ArtworkFiles {
    typealias Paint = @Sendable (TravelArtwork, CGImage?) -> CGImage?
    private let cache: URL
    private let archive: URL
    private let budget: Int
    private var cacheSize: Int?
    private let paint: Paint
    private let files = FileManager.default
    private let log = Logger(subsystem: "cn.hualy.app.StepJoy", category: "artwork")

    init(
        root: URL? = nil, budget: Int = 30 * 1024 * 1024,
        paint: @escaping Paint = { TravelPainter.draw($0, background: $1) }
    ) {
        cache = (root ?? URL.cachesDirectory).appending(path: "TravelPreviews")
        archive = (root ?? URL.applicationSupportDirectory).appending(path: "TravelCollection")
        self.budget = budget
        self.paint = paint
    }

    func url(_ request: ArtRequest) -> URL {
        let folder = request.collected && !request.thumbnail ? archive : cache
        let ext = request.art.isStamp ? ".png" : ".jpg"
        return folder.appending(path: request.art.fileID + (request.thumbnail ? "-small" : "") + ext)
    }

    // 已收藏的高清图在内存被回收后仍保留。冷启动不解码整个手账。
    func missing(_ requests: [ArtRequest]) -> [ArtRequest] {
        requests.filter { request in
            guard !files.fileExists(atPath: url(request).path) else { return false }
            if !request.collected && !request.thumbnail && request.art.kind != .landscape {
                return !files.fileExists(atPath: url(ArtRequest(art: request.art, collected: true)).path)
            }
            return true
        }
    }

    func load(_ request: ArtRequest, readOnly: Bool = false) -> CGImage? {
        autoreleasepool {
            let destination = url(request)
            if let image = decode(destination) { return image }
            guard !readOnly else { return nil }
            let art = request.art
            if request.thumbnail {
                let full = ArtRequest(art: art, collected: request.collected)
                let source = url(full)
                if !files.fileExists(atPath: source.path), load(full) == nil { return nil }
                guard
                    let small = decode(source, maxSize: 480)
                        ?? load(full).flatMap({ TravelPainter.thumbnail($0) })
                else { return nil }
                save(small, to: destination)
                return small
            }

            // 获得收藏时直接提升候选文件，不重画、不二次压缩。
            if request.collected {
                let existing = url(ArtRequest(art: art))
                if let image = decode(existing) {
                    do {
                        try prepare(archive)
                        try Data(contentsOf: existing).write(to: destination, options: .atomic)
                        try? files.removeItem(at: existing)
                    } catch { log.error("保存预绘收藏失败：\(error.localizedDescription)") }
                    return image
                }
            } else if art.kind != .landscape,
                let image = decode(url(ArtRequest(art: art, collected: true)))
            {
                return image
            }
            let background = art.kind == .postcard ? load(.init(art: art.landscape)) : nil
            guard let image = paint(art, background) else { return nil }
            save(image, to: destination)
            return image
        }
    }

    func originalCard(_ art: TravelArtwork) -> Data? {
        guard art.kind == .postcard else { return nil }
        let saved = url(ArtRequest(art: art, collected: true))
        guard decode(saved) != nil else { return nil }
        return try? Data(contentsOf: saved)
    }

    private func prepare(_ folder: URL) throws {
        try files.createDirectory(at: folder, withIntermediateDirectories: true)
        var dir = folder
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try dir.setResourceValues(values)
    }

    private func decode(_ url: URL, maxSize: Int? = nil) -> CGImage? {
        guard files.fileExists(atPath: url.path),
            let source = CGImageSourceCreateWithURL(url as CFURL, nil),
            CGImageSourceGetStatus(source) == .statusComplete
        else { return nil }
        var options: [CFString: Any] = [kCGImageSourceShouldCacheImmediately: true]
        if let maxSize {
            options[kCGImageSourceCreateThumbnailFromImageAlways] = true
            options[kCGImageSourceThumbnailMaxPixelSize] = maxSize
            return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
        }
        return CGImageSourceCreateImageAtIndex(source, 0, options as CFDictionary)
    }

    private func save(_ image: CGImage, to url: URL) {
        let result = NSMutableData()
        let uti = url.pathExtension == "png" ? UTType.png : .jpeg
        guard let output = CGImageDestinationCreateWithData(result, uti.identifier as CFString, 1, nil)
        else { return }
        CGImageDestinationAddImage(
            output, image, [kCGImageDestinationLossyCompressionQuality: 0.9] as CFDictionary)
        guard CGImageDestinationFinalize(output) else { return }
        do {
            try prepare(url.deletingLastPathComponent())
            try (result as Data).write(to: url, options: .atomic)
            if url.deletingLastPathComponent().standardizedFileURL.path == cache.standardizedFileURL.path {
                // 覆盖文件或转存原图可能让估算偏大，接近预算时才重新遍历目录。
                if let size = cacheSize { cacheSize = size + result.length }
                if cacheSize == nil || (cacheSize ?? 0) > budget { trim() }
            }
        } catch { log.error("图片写入失败：\(error.localizedDescription)") }
    }

    private func trim() {
        let keys: Set<URLResourceKey> = [.fileSizeKey, .contentModificationDateKey]
        guard
            let items = try? files.contentsOfDirectory(
                at: cache, includingPropertiesForKeys: Array(keys), options: .skipsHiddenFiles)
        else { return }
        let details = items.compactMap { url -> (URL, Int, Date)? in
            guard let values = try? url.resourceValues(forKeys: keys) else { return nil }
            return (url, values.fileSize ?? 0, values.contentModificationDate ?? .distantPast)
        }
        var size = details.reduce(0) { $0 + $1.1 }
        defer { cacheSize = size }
        guard size > budget else { return }
        for (url, count, _) in details.sorted(by: { $0.2 < $1.2 }) {
            if size <= budget - budget / 10 { break }
            do {
                try files.removeItem(at: url)
                size -= count
            } catch { continue }
        }
    }
}

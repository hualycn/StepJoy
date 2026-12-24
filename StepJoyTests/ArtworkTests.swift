import ImageIO
import SwiftData
import XCTest

@testable import StepJoy

@MainActor
final class ArtworkTests: XCTestCase {
    private func directory() throws -> URL {
        let url = URL.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: url) }
        return url
    }
    private let desert = "敦煌·鸣沙山月牙泉"

    func testCatalogCoversEveryStopAndDaylightBoundary() throws {
        let nodes = SeedData.routes.flatMap(\.nodes)
        XCTAssertEqual(Set(nodes.map(\.name)), Set(TravelPlace.catalog.keys))
        XCTAssertEqual(Set(TravelPlace.catalog.values.map(\.id)).count, TravelPlace.catalog.count)
        XCTAssertEqual(Set(TravelPlace.catalog.values.map(\.theme)), Set(TravelTheme.allCases))
        XCTAssertEqual(TravelPlace.named(desert).motif, "骆驼")
        XCTAssertEqual(TravelPlace.named("金沙湾").theme, .lake)
        XCTAssertEqual(
            [4, 5, 7, 8, 15, 16, 18, 19].map { Daylight(hour: $0) },
            [.night, .morning, .morning, .daytime, .daytime, .sunset, .sunset, .night])
        let plan = ArtForecast(
            places: [desert, "莫高窟", "敦煌"], light: .night, day: "2026.12.17", finish: "河西走廊·丝路古道")
        XCTAssertEqual(plan.candidates.filter { $0.art.kind == .landscape }.count, 12)
        XCTAssertEqual(plan.candidates.first?.art.light, .night)
        XCTAssertEqual(Set(plan.candidates).count, 19)
        XCTAssertTrue(plan.candidates.allSatisfy { !$0.collected })
    }

    func testFilesAreReusedAfterRestartAndCacheLoss() async throws {
        let root = try directory()
        let first = ArtworkFiles(root: root)
        let art = TravelArtwork(kind: .postcard, place: desert, light: .night, subtitle: "2026.12.17")
        let requested = ArtRequest(art: art)
        let original = ArtRequest(art: art, collected: true)
        let thumb = ArtRequest(art: art, thumbnail: true, collected: true)
        let before = await first.load(requested)
        XCTAssertEqual(before?.width, 1080)
        let candidate = await first.url(requested)
        let data = try Data(contentsOf: candidate)
        let second = ArtworkFiles(root: root, paint: { _, _ in nil })
        let promoted = await second.load(original)
        XCTAssertEqual(promoted?.height, 844)
        let file = await second.url(original)
        XCTAssertEqual(try Data(contentsOf: file), data)
        let preview = await second.load(thumb)
        XCTAssertEqual(preview?.width, 480)
        try FileManager.default.removeItem(at: candidate.deletingLastPathComponent())
        let after = await second.load(original)
        XCTAssertNotNil(after)
        let rebuilt = await second.load(thumb)
        XCTAssertEqual(rebuilt?.width, 480)
        try Data([1, 2, 3]).write(to: file)
        let repaired = await first.load(original)
        XCTAssertEqual(repaired?.width, 1080)
        XCTAssertGreaterThan(try Data(contentsOf: file).count, 1000)
    }

    func testTrimmingDoesNotTouchPermanentImages() async throws {
        let root = try directory()
        let files = ArtworkFiles(root: root, budget: 1)
        let stamp = ArtRequest(art: .init(kind: .stamp, place: "曲院风荷"), collected: true)
        let scene = ArtRequest(art: .init(kind: .landscape, place: "黄布倒影"))
        let picture = await files.load(stamp)
        let background = await files.load(scene)
        XCTAssertEqual(picture?.height, 480)
        XCTAssertEqual(background?.width, 1080)
        let missing = await files.missing([stamp, scene])
        XCTAssertEqual(missing, [scene])
    }

    func testPauseCancellationAndVisibleRequestPriority() async throws {
        let files = ArtworkFiles(root: try directory())
        let queue = ArtworkQueue(files: files)
        let plan = ArtForecast(places: [desert], light: .morning, day: "2026.12.17", finish: nil)
        let item = try XCTUnwrap(plan.candidates.first)
        queue.update(active: false, mayPrepare: false)
        queue.predict(plan)
        let cancelled = Task { await queue.image(item) }
        await Task.yield()
        cancelled.cancel()
        let result = await cancelled.value
        XCTAssertNil(result)
        queue.update(active: true, mayPrepare: false)
        let found = await files.missing(plan.candidates)
        XCTAssertEqual(found, plan.candidates)
        async let first = queue.image(item)
        async let second = queue.image(item)
        let (a, b) = await (first, second)
        XCTAssertNotNil(a)
        XCTAssertTrue(a === b)
        let rest = await files.missing(plan.candidates)
        XCTAssertEqual(rest.count, plan.candidates.count - 1)
    }

    func testEveryPlaceRendersAtFourTimesAndHasAStamp() async throws {
        let root = try directory()
        let files = ArtworkFiles(root: root)
        for name in TravelPlace.catalog.keys.sorted() {
            var signatures = Set<Data>()
            for phase in Daylight.allCases {
                let request = ArtRequest(art: .init(kind: .landscape, place: name, light: phase))
                let picture = await files.load(request)
                XCTAssertEqual(picture?.width, 1080, name)
                XCTAssertEqual(picture?.height, 700, name)
                let url = await files.url(request)
                signatures.insert(try Data(contentsOf: url))
            }
            XCTAssertEqual(signatures.count, 4, name)
            let stamp = await files.load(ArtRequest(art: .init(kind: .stamp, place: name)))
            XCTAssertEqual(stamp?.height, 480, name)
        }
    }

    func testForecastWritesFilesWithoutUnlockingOrFillingTheMemoryCache() async throws {
        let files = ArtworkFiles(root: try directory())
        let queue = ArtworkQueue(files: files)
        let plan = ArtForecast(places: [desert, "莫高窟"], light: .sunset, day: "2026.12.17", finish: "河西")
        queue.update(active: false, mayPrepare: false)
        queue.predict(plan)
        queue.update(active: true, mayPrepare: true)
        for _ in 0..<200 {
            if await files.missing(plan.candidates).isEmpty { break }
            try await Task.sleep(for: .milliseconds(20))
        }
        let missing = await files.missing(plan.candidates)
        XCTAssertEqual(missing, [])
        XCTAssertNotNil(queue.cached(try XCTUnwrap(plan.candidates.first)))
        XCTAssertNil(queue.cached(try XCTUnwrap(plan.candidates.last)))
        let saved = plan.candidates.map { ArtRequest(art: $0.art, collected: true) }
        let unsaved = await files.missing(saved)
        XCTAssertEqual(unsaved, saved)
    }
}

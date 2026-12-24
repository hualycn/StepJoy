import CryptoKit
import Foundation

nonisolated enum TravelTheme: String, Codable, CaseIterable, Sendable {
    case forest, river, city, ancient, coast, village, lake, meadow, desert, alpine
}

nonisolated struct TravelPlace: Codable, Hashable, Sendable {
    let id: String
    let name: String
    let theme: TravelTheme
    let motif: String
    let features: [String]
    let accents: [String]

    static let catalog: [String: Self] = {
        guard let url = Bundle.main.url(forResource: "TravelPlaces", withExtension: "json"),
            let data = try? Data(contentsOf: url),
            let list = try? JSONDecoder().decode([Self].self, from: data)
        else { return [:] }
        return Dictionary(list.map { ($0.name, $0) }, uniquingKeysWith: { first, _ in first })
    }()

    static func named(_ name: String) -> Self {
        catalog[name]
            ?? Self(id: name, name: name, theme: .forest, motif: "山径", features: [], accents: [])
    }
}

nonisolated enum Daylight: String, CaseIterable, Sendable {
    case morning, daytime, sunset, night

    init(hour: Int) {
        switch hour {
        case 5..<8: self = .morning
        case 8..<16: self = .daytime
        case 16..<19: self = .sunset
        default: self = .night
        }
    }

    var title: String {
        switch self {
        case .morning: "晨光"
        case .daytime: "白昼"
        case .sunset: "日落"
        case .night: "星夜"
        }
    }
}

// 请求只携带值。目录名和文件名不包含地点原文，也不接受外部路径。
nonisolated struct TravelArtwork: Hashable, Sendable {
    enum Kind: String, Sendable { case landscape, postcard, stamp, finish, mileage, honor }
    let kind: Kind
    let place: String
    var light: Daylight = .daytime
    var subtitle = ""
    var version = 1

    var identity: String {
        [String(version), kind.rawValue, place, light.rawValue, subtitle]
            .map { "\($0.utf8.count):\($0)" }.joined()
    }

    var fileID: String {
        SHA256.hash(data: Data(identity.utf8)).prefix(16).map { String(format: "%02x", $0) }.joined()
    }
    var isStamp: Bool { kind != .postcard && kind != .landscape }
    var landscape: Self { Self(kind: .landscape, place: place, light: light, version: version) }
    var pixels: (Int, Int) {
        switch kind {
        case .landscape: (1080, 700)
        case .postcard: (1080, 844)
        case .stamp, .finish, .mileage, .honor: (480, 480)
        }
    }
}

nonisolated struct ArtRequest: Hashable, Sendable {
    let art: TravelArtwork
    var thumbnail = false
    var collected = false
}

nonisolated struct ArtForecast: Equatable, Sendable {
    let places: [String]
    let light: Daylight
    let day: String
    let finish: String?

    var candidates: [ArtRequest] {
        var jobs = [ArtRequest]()
        for name in places {
            jobs.append(.init(art: .init(kind: .landscape, place: name, light: light)))
            jobs.append(.init(art: .init(kind: .postcard, place: name, light: light, subtitle: day)))
            jobs.append(.init(art: .init(kind: .stamp, place: name)))
        }
        if let finish, let last = places.last {
            jobs.append(.init(art: .init(kind: .finish, place: last, subtitle: finish)))
        }
        for name in places {
            for phase in Daylight.allCases where phase != light {
                jobs.append(.init(art: .init(kind: .landscape, place: name, light: phase)))
            }
        }
        return jobs
    }
}

extension ArtForecast {
    @MainActor static func current(_ journey: RouteProgressService, at date: Date) -> Self {
        let nodes = journey.sortedSegments
        let index = journey.progressResult.prevIndex ?? 0
        let names = nodes.dropFirst(index).prefix(3).map { $0.node.name }
        return Self(
            places: Array(names), light: Daylight(hour: Calendar.current.component(.hour, from: date)),
            day: TravelEntry.dayString(date),
            finish: index + names.count == nodes.count ? journey.currentRoute?.name : nil)
    }
}

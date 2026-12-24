import SwiftData
import SwiftUI

struct TravelReport {
    let days: [TravelDay]
    let routes: [(name: String, meters: Double)]
    let entries: [TravelEntry]
    var meters: Double { routes.reduce(0) { $0 + $1.meters } }
    var steps: Int? {
        let values = days.compactMap(\.steps)
        return values.isEmpty ? nil : values.reduce(0, +)
    }
    var cover: TravelEntry? { entries.first { $0.kind == "postcard" } }

    init(period: String, days: [TravelDay], credits: [JournalDistance], entries: [TravelEntry]) {
        let prefix = period + "."
        self.days = days.filter { $0.day.hasPrefix(prefix) }
        self.entries = entries.filter { $0.day.hasPrefix(prefix) }
        let groups = Dictionary(grouping: credits.filter { $0.day.hasPrefix(prefix) }, by: \.route)
        routes = groups.map { (name: $0.key, meters: $0.value.reduce(0) { $0 + $1.meters }) }
            .sorted { $0.meters == $1.meters ? $0.name < $1.name : $0.meters > $1.meters }
    }
}

struct TravelReportView: View {
    @Query private var days: [TravelDay]
    @Query private var credits: [JournalDistance]
    @Query(sort: \TravelEntry.day, order: .reverse) private var entries: [TravelEntry]
    @Environment(\.currentArtForecast) private var forecast
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var annual = false
    @State private var selection: String?
    var body: some View {
        let length = annual ? 4 : 7
        let keys = [forecast.day] + days.map(\.day) + credits.map(\.day) + entries.map(\.day)
        let options = Set(keys.filter { !$0.isEmpty }.map { String($0.prefix(length)) }).sorted(by: >)
        let period = selection ?? options.first ?? ""
        let report = TravelReport(period: period, days: days, credits: credits, entries: entries)
        AdaptivePage(spacing: 16) {
            VStack(alignment: .leading, spacing: 16) {
                ReportTypePicker(annual: $annual)
                Menu {
                    ForEach(options, id: \.self) { key in Button(key) { selection = key } }
                } label: {
                    Label(period + (annual ? " 年" : " 月"), systemImage: "calendar")
                }
                if let cover = report.cover {
                    TravelImage(request: .init(art: cover.art.landscape))
                        .overlay(alignment: .bottomLeading) {
                            if !typeSize.isAccessibilitySize {
                                headline(place: cover.place, meters: report.meters)
                                    .padding().frame(maxWidth: .infinity, alignment: .leading)
                                    .foregroundStyle(.white).background(
                                        LinearGradient(
                                            colors: [.clear, .black.opacity(0.72)], startPoint: .top,
                                            endPoint: .bottom
                                        ))
                            }
                        }.clipShape(RoundedRectangle(cornerRadius: 16))
                    if typeSize.isAccessibilitySize {
                        headline(place: cover.place, meters: report.meters)
                    }
                } else {
                    Text("有新里程后，这里会留下这一段旅程的风景。").font(.themeBody).foregroundStyle(.secondary)
                }
            }.frame(maxWidth: .infinity, alignment: .leading)
            VStack(alignment: .leading, spacing: 16) {
                VStack(spacing: 14) {
                    LabeledContent("累计旅行里程", value: Formatters.distance(report.meters))
                    LabeledContent("有记录的步数", value: report.steps.map { Formatters.steps($0) } ?? "—")
                    LabeledContent("活动天数", value: "\(report.days.filter(\.active).count) 天")
                    LabeledContent("达到步数目标", value: "\(report.days.filter(\.reached).count) 天")
                    LabeledContent("与伙伴同行", value: "\(report.days.filter(\.paired).count) 天")
                    Divider()
                    LabeledContent("新地点", value: "\(report.entries.filter { $0.kind == "stamp" }.count) 个")
                    LabeledContent("走完全线或章节", value: "\(report.entries.filter { $0.kind == "finish" }.count) 次")
                    LabeledContent("明信片", value: "\(report.entries.filter { $0.kind == "postcard" }.count) 张")
                    LabeledContent("获得印章", value: "\(report.entries.filter { $0.kind != "postcard" }.count) 枚")
                }.font(.themeBody).padding().background(Color.themeCard, in: RoundedRectangle(cornerRadius: 16))
                if !report.routes.isEmpty {
                    Text("走过的线路").font(.themeSectionTitle)
                    ForEach(report.routes, id: \.name) { route in
                        VStack(spacing: 7) {
                            LabeledContent(route.name, value: Formatters.distance(route.meters)).font(.themeBody)
                            ProgressView(value: route.meters, total: max(1, report.meters)).tint(
                                Color.themeAccentFill)
                        }
                    }
                }
                Text("按手账留存的日期统计。没有读到的活动不会补零，历史补发且没有日期的印章不计入报告。")
                    .font(.themeFootnote).foregroundStyle(.secondary)
            }.frame(maxWidth: .infinity, alignment: .leading).pageColumn(.secondary)
        }.background(Color.themeBackground).navigationTitle("旅行报告")
            .navigationBarTitleDisplayMode(.inline)
            .onChange(of: annual) { _, _ in selection = nil }
    }

    private func headline(place: String, meters: Double) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(place).font(.themeFootnote)
            Text("走过 " + Formatters.distance(meters)).font(.themeMetricLarge)
        }
    }
}

private struct ReportTypePicker: View {
    @Binding var annual: Bool
    @Environment(\.pageMetrics) private var pageMetrics
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        if typeSize.isAccessibilitySize || pageMetrics.contentWidth < 250 {
            picker.pickerStyle(.menu)
        } else {
            picker.pickerStyle(.segmented)
        }
    }

    private var picker: some View {
        Picker("报告类型", selection: $annual) {
            Text("月度报告").tag(false)
            Text("年度报告").tag(true)
        }
    }
}

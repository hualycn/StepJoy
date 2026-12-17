//
//  JourneySummaryView.swift
//  StepJoy
//
//  职责：菜单 →「我的旅程」内容页：累计里程/步数、点亮节点、走过与完成的线路、伙伴战绩与旅行日记。
//  依赖：JourneyStats（汇总计算）、OvertakeEvent / CompanionDiary（@Query 计数）、Formatters。
//  被谁使用：SideMenuSheetView（菜单二级页）。
//
//  统计口径：只统计"已计入线路"的数据——即线路被选中期间同步到的步数与距离，
//  未选线路期间的数据不计入任何线路，因此这里的累计值偏保守（不会虚高）。
//

import SwiftUI
import SwiftData

struct JourneySummaryView: View {
    let stats: JourneyStats
    /// 首次安装日期（AppState.installDate），用于"已使用 n 天"；缺失时不展示该行
    let installDate: Date?

    @Query private var overtakeEvents: [OvertakeEvent]
    @Query private var diaries: [CompanionDiary]

    init(routes: [Route], summaries: [RouteSummary], installDate: Date?) {
        self.stats = JourneyStats(routes: routes, summaries: summaries)
        self.installDate = installDate
    }

    private var userOvertakeCount: Int {
        overtakeEvents.filter { $0.type == .userOvertakes }.count
    }

    private var companionOvertakeCount: Int {
        overtakeEvents.filter { $0.type == .companionOvertakes }.count
    }

    /// 已使用天数（含安装当天）。
    private var usedDays: Int? {
        guard let installDate else { return nil }
        let days = Calendar.current.dateComponents([.day], from: installDate, to: .now).day ?? 0
        return max(days, 0) + 1
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                mileageCard
                if stats.hasProgress {
                    achievementCard
                    companionCard
                    if let leading = stats.leadingRoute {
                        leadingRouteCard(leading)
                    }
                } else {
                    emptyHint
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .padding(.bottom, 24)
        }
        .background(Color.themeBackground)
    }

    // MARK: - 累计里程

    private var mileageCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("累计里程")
                .font(.themeFootnote)
                .foregroundStyle(Color.themeSecondaryText)

            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(Formatters.kilometers(stats.totalDistance))
                    .font(.themeMetricHero)
                    .foregroundStyle(Color.themeAccentText)
                    .monospacedDigit()
                Text("km")
                    .font(.themeFootnote)
                    .foregroundStyle(Color.themeSecondaryText)
                Spacer(minLength: 0)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("累计里程 \(Formatters.kilometers(stats.totalDistance)) 公里")

            HStack(spacing: 6) {
                Image(systemName: "figure.walk")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Color.themeAccentText)
                Text("累计步数 \(Formatters.steps(stats.totalSteps)) 步")
                    .font(.themeBody)
                    .foregroundStyle(Color.themePrimaryText)
                    .monospacedDigit()
            }

            // 口径说明紧跟累计数字：此前只在页面最底部一行小字里提过，
            // 很容易被当成"所有步数"，让用户觉得数据凭空少了一截。
            Text("统计范围：本机安装以来、已计入线路的运动数据；未选线路期间的步数不计入任何线路。")
                .font(.themeCaption)
                .foregroundStyle(Color.themeTertiaryText)
                .fixedSize(horizontal: false, vertical: true)

            Divider().background(Color.themeTrack)

            HStack(spacing: 8) {
                if let installDate {
                    Text("自 \(installDate.formatted(date: .abbreviated, time: .omitted)) 开始")
                        .font(.themeCaption)
                        .foregroundStyle(Color.themeTertiaryText)
                    Spacer(minLength: 8)
                }
                if let usedDays {
                    Text("已使用 \(usedDays) 天")
                        .font(.themeCaption)
                        .foregroundStyle(Color.themeTertiaryText)
                        .monospacedDigit()
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.themeCard)
        .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.card))
        .shadow(color: .black.opacity(0.05), radius: 12, x: 0, y: 5)
    }

    // MARK: - 线路成就

    private var achievementCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("线路成就")
                .font(.themeSectionTitle)
                .foregroundStyle(Color.themeSecondaryText)

            HStack(alignment: .top, spacing: 12) {
                statBlock(
                    symbol: "flag.checkered",
                    tint: Color.themeLeadGreen,
                    title: "点亮节点",
                    value: "\(stats.litNodeCount)/\(stats.nodeCount)"
                )
                statBlock(
                    symbol: "map.fill",
                    tint: Color.themeAccentText,
                    title: "走过线路",
                    value: "\(stats.startedRouteCount)/\(stats.routeCount)"
                )
                statBlock(
                    symbol: "checkmark.seal.fill",
                    tint: Color.themeAccentText,
                    title: "走完线路",
                    value: "\(stats.finishedRouteCount)"
                )
            }

            // 口径说明：这三个数字都按主线路统计（不含长线路章节），与"点亮节点"同一口径；
            // 不写清楚的话，走过 3 章的用户会以为"走完线路 0"是数据丢了。
            Text("以上均按主线路统计（不含长线路章节）：走完某一章不会算作走完整条线路，但章节进度照常计入累计里程。")
                .font(.themeCaption)
                .foregroundStyle(Color.themeTertiaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.themeCard)
        .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.card))
    }

    private func statBlock(symbol: String, tint: Color, title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: symbol)
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(tint)
                .frame(width: 26, height: 26)
                .background(tint.opacity(0.14))
                .clipShape(Circle())
            Text(value)
                .font(.themeMetricMedium)
                .foregroundStyle(Color.themePrimaryText)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(title)
                .font(.themeCaption)
                .foregroundStyle(Color.themeSecondaryText)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    // MARK: - 伙伴战绩

    private var companionCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("伙伴战绩")
                .font(.themeSectionTitle)
                .foregroundStyle(Color.themeSecondaryText)

            HStack(alignment: .top, spacing: 12) {
                statBlock(
                    symbol: "arrow.up.circle.fill",
                    tint: Color.themeLeadGreen,
                    title: "你超越伙伴",
                    value: "\(userOvertakeCount) 次"
                )
                statBlock(
                    symbol: "arrow.down.circle.fill",
                    tint: Color.themeAccentText,
                    title: "伙伴超越你",
                    value: "\(companionOvertakeCount) 次"
                )
                statBlock(
                    symbol: "book.fill",
                    tint: Color.themeAccentText,
                    title: "旅行日记",
                    value: "\(diaries.count) 篇"
                )
            }

            if userOvertakeCount == 0 && companionOvertakeCount == 0 && diaries.isEmpty {
                Text("还没有超越记录：选一位伙伴同行，超越与被超越都会记进这里。")
                    .font(.themeCaption)
                    .foregroundStyle(Color.themeTertiaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.themeCard)
        .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.card))
    }

    // MARK: - 进度最高的一条线路

    private func leadingRouteCard(_ summary: RouteSummary) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text(summary.route.emoji)
                    .font(.system(size: 20))
                Text("走得最远的一条")
                    .font(.themeFootnote)
                    .foregroundStyle(Color.themeSecondaryText)
                Spacer(minLength: 0)
                Text("\(Formatters.percentText(summary.percent))%")
                    .font(.themeFootnote.weight(.semibold))
                    .foregroundStyle(Color.themeAccentText)
                    .monospacedDigit()
            }

            Text(summary.route.name)
                .font(.themeSectionTitle)
                .foregroundStyle(Color.themePrimaryText)
                .lineLimit(2)

            Text("已走 \(Formatters.kilometers(summary.doneDistance)) / \(Formatters.kilometers(summary.route.totalDistance)) km")
                .font(.themeCaption)
                .foregroundStyle(Color.themeSecondaryText)
                .monospacedDigit()

            ProgressTrack(progress: summary.percent / 100, height: 6)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.themeCard)
        .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.card))
    }

    // MARK: - 空状态与脚注

    private var emptyHint: some View {
        VStack(spacing: 8) {
            Image(systemName: "figure.walk.motion")
                .font(.system(size: 34))
                .foregroundStyle(Color.themeAccent.opacity(0.5))
            Text("还没有开始记录")
                .font(.themeSectionTitle)
            Text("选一条线路开始云旅行，这里会累计你的里程、点亮节点与伙伴战绩。")
                .font(.themeFootnote)
                .foregroundStyle(Color.themeSecondaryText)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 28)
        .padding(.horizontal, 16)
        .background(Color.themeCard)
        .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.card))
    }

}

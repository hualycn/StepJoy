import SwiftUI

extension GeometryProxy {
    /// 系统只返回与当前容器相交的活动折痕，frame 已包含避让边距。
    var activeDivision: CGRect? {
        if #available(iOS 27.1, *) {
            return reservedRegions(kind: .division).first?.frame
        }
        return nil
    }
}

extension ToolbarItemPlacement {
    static var pagePinnedAction: ToolbarItemPlacement {
        if #available(iOS 27.0, *) { return .topBarPinnedTrailing }
        return .topBarTrailing
    }
}

/// 在导航容器的安全区内计算分栏，不依赖屏幕型号或设备方向。
nonisolated struct PageMetrics: Equatable {
    static let margin: CGFloat = 16
    static let gap: CGFloat = 14
    static let minimumColumnWidth: CGFloat = 300
    let primary: CGRect
    let secondary: CGRect?

    var isSplit: Bool { secondary != nil }
    var contentWidth: CGFloat { min(primary.width, secondary?.width ?? primary.width) }
    var viewportHeight: CGFloat { min(primary.height, secondary?.height ?? primary.height) }

    init(size: CGSize, regular: Bool, accessibility: Bool, division: CGRect? = nil) {
        if let (first, second) = Self.panes(in: size, division: division) {
            // 书本姿态左右排列，桌面姿态上下排列。过窄的残留区域不放控件。
            let minimumWidth = Self.minimumColumnWidth + 2 * Self.margin
            // 辅助字号避免横向压缩。横折时上下两块仍各有整行宽度。
            let stacked = second.minY >= first.maxY
            if (!accessibility || stacked), min(first.width, second.width) >= minimumWidth,
               min(first.height, second.height) >= 180 {
                primary = Self.inset(first)
                secondary = Self.inset(second)
                return
            }
        } else if regular, !accessibility {
            let width = (size.width - 2 * Self.margin - Self.gap) / 2
            if width >= Self.minimumColumnWidth {
                primary = CGRect(x: Self.margin, y: 0, width: width, height: size.height)
                secondary = primary.offsetBy(dx: width + Self.gap, dy: 0)
                return
            }
        }
        primary = Self.inset(Self.usablePane(in: size, division: division))
        secondary = nil
    }

    private static func inset(_ rect: CGRect) -> CGRect {
        let inset = min(margin, rect.width / 2)
        return CGRect(x: rect.minX + inset, y: rect.minY, width: rect.width - inset * 2, height: rect.height)
    }

    static func usablePane(in size: CGSize, division: CGRect?) -> CGRect {
        guard let (a, b) = panes(in: size, division: division) else {
            return CGRect(origin: .zero, size: size)
        }
        return a.width * a.height >= b.width * b.height ? a : b
    }

    private static func panes(in size: CGSize, division: CGRect?) -> (CGRect, CGRect)? {
        let bounds = CGRect(origin: .zero, size: size)
        guard let division, !bounds.intersection(division).isEmpty else { return nil }
        let fold = bounds.intersection(division)
        if division.height > division.width {
            return (
                CGRect(x: 0, y: 0, width: fold.minX, height: size.height),
                CGRect(x: fold.maxX, y: 0, width: size.width - fold.maxX, height: size.height)
            )
        }
        return (
            CGRect(x: 0, y: 0, width: size.width, height: fold.minY),
            CGRect(x: 0, y: fold.maxY, width: size.width, height: size.height - fold.maxY)
        )
    }
}

extension EnvironmentValues {
    @Entry var pageMetrics = PageMetrics(size: .zero, regular: false, accessibility: false)
}

nonisolated enum PageColumn { case primary, secondary }

@available(iOS 18.0, *)
private extension ContainerValues {
    @Entry var pageColumn: PageColumn = .primary
}

extension View {
    @ViewBuilder func pageColumn(_ column: PageColumn) -> some View {
        if #available(iOS 18.0, *) {
            containerValue(\.pageColumn, column)
        } else {
            self
        }
    }

    /// 用在全屏前景上。背景可以铺满屏幕，文字与操作始终在同一块可见区域。
    func inVisiblePane(alignment: Alignment = .center) -> some View {
        GeometryReader { proxy in
            let pane = PageMetrics.usablePane(in: proxy.size, division: proxy.activeDivision)
            self.frame(width: pane.width, height: pane.height, alignment: alignment)
                .offset(x: pane.minX, y: pane.minY)
        }
    }
}

/// 在同一导航栈中重排卡片。窄屏沿用声明顺序，宽屏两栏各自滚动。
struct AdaptivePage<Content: View>: View {
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @Environment(\.dynamicTypeSize) private var typeSize
    private let spacing: CGFloat
    private let bottomPadding: CGFloat
    private let content: Content

    init(spacing: CGFloat = 14, bottomPadding: CGFloat = 20, @ViewBuilder content: () -> Content) {
        self.spacing = spacing
        self.bottomPadding = bottomPadding
        self.content = content()
    }

    var body: some View {
        GeometryReader { proxy in
            let regular = horizontalSizeClass == .regular && verticalSizeClass == .regular
            let metrics = PageMetrics(size: proxy.size, regular: regular,
                                      accessibility: typeSize.isAccessibilitySize, division: proxy.activeDivision)
            if #available(iOS 18.0, *) {
                Group(subviews: content) { cards in
                    PageColumns(cards: cards, metrics: metrics, spacing: spacing, bottomPadding: bottomPadding)
                }
                .environment(\.pageMetrics, metrics)
            } else {
                ScrollView {
                    VStack(spacing: spacing) { content }
                        .padding(.horizontal, PageMetrics.margin)
                        .padding(.bottom, bottomPadding)
                }
                .environment(\.pageMetrics, metrics)
            }
        }
    }
}

@available(iOS 18.0, *)
private struct PageColumns: View {
    let cards: SubviewsCollection
    let metrics: PageMetrics
    let spacing: CGFloat
    let bottomPadding: CGFloat

    @State private var primaryAnchor: Subview.ID?
    @State private var secondaryAnchor: Subview.ID?
    @State private var lastScrolled: PageColumn = .primary

    var body: some View {
        let primary = cards.filter { !metrics.isSplit || $0.containerValues.pageColumn == .primary }
        let secondary = cards.filter { $0.containerValues.pageColumn == .secondary }
        // 两个滚动区在栏间距中线交界，避免相互遮挡手势。折痕两侧各留完整边距。
        let gap = (metrics.secondary?.minX ?? 0) - metrics.primary.maxX
        let innerMargin = gap > 0 ? min(gap / 2, PageMetrics.margin) : PageMetrics.margin
        ZStack(alignment: .topLeading) {
            column(primary, in: metrics.primary, leading: PageMetrics.margin, trailing: innerMargin,
                   anchor: $primaryAnchor, side: .primary)
            if let frame = metrics.secondary {
                column(secondary, in: frame, leading: innerMargin, trailing: PageMetrics.margin,
                       anchor: $secondaryAnchor, side: .secondary)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .onChange(of: metrics.isSplit) { _, split in
            // 合栏时跟随最近滚动的一侧。拆栏时，把当前卡片的锚点带到对应一栏。
            if split, let id = primaryAnchor, secondary.contains(where: { $0.id == id }) {
                secondaryAnchor = id
                primaryAnchor = nil
                lastScrolled = .secondary
            } else if !split, lastScrolled == .secondary, let id = secondaryAnchor {
                primaryAnchor = id
            }
        }
    }

    private func column(_ cards: [Subview], in rect: CGRect, leading: CGFloat, trailing: CGFloat,
                        anchor: Binding<Subview.ID?>, side: PageColumn) -> some View {
        ScrollView {
            VStack(spacing: spacing) {
                ForEach(cards) { card in card }
            }
            .scrollTargetLayout()
            .frame(maxWidth: .infinity)
            .padding(.bottom, bottomPadding)
        }
        .scrollPosition(id: anchor)
        .onScrollPhaseChange { _, phase in
            if phase == .interacting { lastScrolled = side }
        }
        .frame(width: rect.width + leading + trailing, height: rect.height)
        .contentMargins(.leading, leading, for: .scrollContent)
        .contentMargins(.trailing, trailing, for: .scrollContent)
        .offset(x: rect.minX - leading, y: rect.minY)
    }
}

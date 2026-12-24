//
//  DiaryListView.swift
//  StepJoy
//
//  职责：旅行日记列表（伙伴第一人称记录，支持单条删除）。
//  依赖：CompanionDiary、Companion、Route。
//  被谁使用：CompanionTab。
//

import SwiftUI
import SwiftData

struct DiaryListView: View {
    let companion: Companion?
    let route: Route?

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @State private var diaryToDelete: CompanionDiary?
    @State private var showDeleteConfirm = false

    private var diaries: [CompanionDiary] {
        companion?.diaries
            .filter { route == nil || $0.route.id == route?.id }
            .sorted(by: { $0.date > $1.date }) ?? []
    }

    var body: some View {
        NavigationStack {
            Group {
                if diaries.isEmpty {
                    ScrollView {
                        emptyState
                            .padding(24)
                            .frame(maxWidth: 440)
                            .frame(maxWidth: .infinity)
                    }
                    .defaultScrollAnchor(.center)
                } else {
                    List {
                        ForEach(diaries) { diary in
                            diaryCard(diary)
                                .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                    Button(role: .destructive) {
                                        diaryToDelete = diary
                                        showDeleteConfirm = true
                                    } label: {
                                        Label("删除", systemImage: "trash")
                                    }
                                }
                        }
                    }
                    .listStyle(.plain)
                }
            }
            .frame(maxWidth: 620)
            .frame(maxWidth: .infinity)
            .navigationTitle("旅行日记")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .pagePinnedAction) {
                    Button { dismiss() } label: { Label("完成", systemImage: "checkmark") }
                        .accessibilityLabel("完成")
                }
            }
            .alert("删除日记", isPresented: $showDeleteConfirm) {
                Button("取消", role: .cancel) { }
                Button("删除", role: .destructive) {
                    if let diary = diaryToDelete {
                        modelContext.delete(diary)
                        modelContext.saveAndLog()
                    }
                    diaryToDelete = nil
                }
            } message: {
                Text("确定要删除这条日记吗？删除后无法恢复。")
            }
        }
    }

    private func diaryCard(_ diary: CompanionDiary) -> some View {
        // 用「淡色底 + 同色文字」而不是「实色底 + 白字」：
        // 亮橙/浅绿在深色模式下配白字对比度不足，主题里已有 accentText 之类的可读色。
        // 里程碑与完成线路都是"高光时刻"，用强调色；日常记录（超越）用次要色。
        let isHighlight = diary.type == .milestone || diary.type == .routeFinish
        let tint = isHighlight ? Color.themeAccentText : Color.themeSecondaryText
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(diary.type.title)
                    .font(.themeCaption.weight(.semibold))
                    .foregroundStyle(tint)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(tint.opacity(0.14))
                    .clipShape(Capsule())
                Spacer()
                Text(Formatters.dateTimeFull(diary.date))
                    .font(.themeFootnote)
                    .foregroundStyle(.secondary)
            }
            Text(diary.content)
                .font(.themeBody)
                .foregroundStyle(.primary.opacity(0.85))
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 8)
    }

    private var emptyState: some View {
        VStack(spacing: 16) {
            Image(systemName: "book")
                .font(.system(size: 48))
                .foregroundStyle(Color.themeAccent.opacity(0.4))
            Text("还没有旅行日记")
                .font(.themeSectionTitle)
            Text("到达节点、超越伙伴时会自动生成日记")
                .font(.themeBody)
                .foregroundStyle(.secondary)
        }
        .multilineTextAlignment(.center)
    }
}

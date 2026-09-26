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
                    emptyState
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
            .navigationTitle("旅行日记")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成") { dismiss() }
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
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(diary.type.title)
                    .font(.themeCaption.weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(diary.type == .milestone ? Color.themeAccent : Color.blue)
                    .clipShape(Capsule())
                Spacer()
                Text(diary.date, style: .date)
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
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

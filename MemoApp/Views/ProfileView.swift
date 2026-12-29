import SwiftUI
import SwiftData

/// “我的”页：设置、回收站、关于。
struct ProfileView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Note.updatedAt, order: .reverse) private var allNotes: [Note]

    @State private var isConfirmingClearSearches = false
    @State private var clearedMessage: String?

    private var trashedNotes: [Note] {
        allNotes.filter { $0.isInTrash }
    }

    private var activeCount: Int {
        allNotes.filter { !$0.isInTrash }.count
    }

    var body: some View {
        NavigationStack {
            List {
                Section("概览") {
                    LabeledContent("记录总数", value: "\(activeCount) 条")
                    LabeledContent("回收站", value: "\(trashedNotes.count) 条")
                }

                Section("设置") {
                    VStack(alignment: .leading, spacing: 4) {
                        Label("保险库自动锁定", systemImage: "lock.rotation")
                        Text("切到后台或手动点“锁定”后，保险库会立即重新锁定，需要 Face ID / 设备密码才能再次查看。")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Button(role: .destructive) {
                        isConfirmingClearSearches = true
                    } label: {
                        Label("清空最近搜索", systemImage: "clock.arrow.circlepath")
                    }
                    if let clearedMessage {
                        Text(clearedMessage)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                Section("回收站") {
                    if trashedNotes.isEmpty {
                        Text("回收站是空的。")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    ForEach(trashedNotes) { note in
                        VStack(alignment: .leading, spacing: 3) {
                            Text(note.displayTitle)
                                .lineLimit(1)
                            if let deletedAt = note.deletedAt {
                                Text("删除于 \(DateFormatting.relative(deletedAt))")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .swipeActions(edge: .leading) {
                            Button {
                                note.deletedAt = nil
                                note.updatedAt = Date()
                                try? modelContext.save()
                            } label: {
                                Label("恢复", systemImage: "arrow.uturn.backward")
                            }
                            .tint(Theme.primary)
                        }
                        .swipeActions(edge: .trailing) {
                            Button(role: .destructive) {
                                modelContext.delete(note)
                                try? modelContext.save()
                            } label: {
                                Label("彻底删除", systemImage: "trash.fill")
                            }
                        }
                    }
                }

                Section("关于") {
                    LabeledContent("应用名称", value: "备忘录")
                    LabeledContent("版本", value: "1.0（第一版）")
                    Text("打开就能瞬间找到任何记录：中文拼音、首字母、模糊匹配与图片文字都能搜；账号密码独立加密存储在保险库中。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("我的")
            .confirmationDialog(
                "确定清空最近搜索记录？",
                isPresented: $isConfirmingClearSearches,
                titleVisibility: .visible
            ) {
                Button("清空", role: .destructive) {
                    RecentSearchStore.clear()
                    clearedMessage = "最近搜索已清空。"
                }
                Button("取消", role: .cancel) {}
            }
        }
    }
}

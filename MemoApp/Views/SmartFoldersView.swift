import SwiftUI
import SwiftData

/// 智能文件夹页：全部标签及条数、保存的搜索。
/// 点击任意一项进入与搜索页一致的结果列表，不用学第二套操作。
struct SmartFoldersView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Note.updatedAt, order: .reverse) private var allNotes: [Note]
    @Query(sort: \SavedSearch.createdAt, order: .reverse) private var savedSearches: [SavedSearch]

    @State private var isAddingSearch = false
    @State private var newName = ""
    @State private var newQuery = ""
    @State private var newFilter: NoteFilter = .all

    private var tagCounts: [(tag: String, count: Int)] {
        var counts: [String: Int] = [:]
        for note in allNotes where !note.isInTrash {
            for tag in note.tags {
                counts[tag, default: 0] += 1
            }
        }
        return counts
            .map { (tag: $0.key, count: $0.value) }
            .sorted { $0.count > $1.count }
    }

    var body: some View {
        NavigationStack {
            List {
                Section("保存的搜索") {
                    if savedSearches.isEmpty {
                        Text("在搜索页点“保存搜索”，或点右上角新增。")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    ForEach(savedSearches) { saved in
                        NavigationLink {
                            SearchView(query: saved.query, filter: saved.filter)
                        } label: {
                            VStack(alignment: .leading, spacing: 3) {
                                Label(saved.name, systemImage: "folder.fill")
                                    .foregroundStyle(Theme.primary)
                                Text(savedSearchDescription(saved))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .swipeActions(edge: .trailing) {
                            Button(role: .destructive) {
                                modelContext.delete(saved)
                                try? modelContext.save()
                            } label: {
                                Label("删除", systemImage: "trash")
                            }
                        }
                    }
                }

                Section("标签") {
                    if tagCounts.isEmpty {
                        Text("给记录加 #标签 后会出现在这里。")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    ForEach(tagCounts, id: \.tag) { item in
                        NavigationLink {
                            SearchView(tag: item.tag)
                        } label: {
                            HStack {
                                Label("#\(item.tag)", systemImage: "tag")
                                Spacer()
                                Text("\(item.count) 条")
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
            .navigationTitle("智能文件夹")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        isAddingSearch = true
                    } label: {
                        Image(systemName: "plus")
                    }
                    .accessibilityLabel("新增保存的搜索")
                }
            }
            .sheet(isPresented: $isAddingSearch) {
                addSearchSheet
            }
        }
    }

    private func savedSearchDescription(_ saved: SavedSearch) -> String {
        var parts: [String] = []
        if !saved.query.isEmpty { parts.append("关键词：\(saved.query)") }
        if saved.filter != .all { parts.append("筛选：\(saved.filter.title)") }
        return parts.isEmpty ? "全部记录" : parts.joined(separator: " · ")
    }

    private var addSearchSheet: some View {
        NavigationStack {
            Form {
                TextField("名称，例如：待报销", text: $newName)
                TextField("关键词（可留空）", text: $newQuery)
                    .textInputAutocapitalization(.never)
                Picker("筛选", selection: $newFilter) {
                    ForEach(NoteFilter.allCases) { filter in
                        Text(filter.title).tag(filter)
                    }
                }
            }
            .navigationTitle("新增保存的搜索")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { isAddingSearch = false }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") { addSavedSearch() }
                        .disabled(newName.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
        .presentationDetents([.medium])
    }

    private func addSavedSearch() {
        let saved = SavedSearch(
            name: newName.trimmingCharacters(in: .whitespaces),
            query: newQuery.trimmingCharacters(in: .whitespaces),
            filter: newFilter
        )
        modelContext.insert(saved)
        try? modelContext.save()
        newName = ""
        newQuery = ""
        newFilter = .all
        isAddingSearch = false
    }
}

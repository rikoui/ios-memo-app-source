import SwiftUI
import SwiftData

/// 搜索页：即时输入过滤，支持拼音全拼 / 首字母 / 模糊匹配，
/// 结果带关键词高亮与上下文片段，图片 OCR 命中会标注“来自图片”。
struct SearchView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Note.updatedAt, order: .reverse) private var allNotes: [Note]

    @State private var query: String
    @State private var filter: NoteFilter
    @State private var tag: String?
    @State private var allowFuzzy = false
    @State private var recentSearches: [String] = RecentSearchStore.load()
    @State private var isSavingSearch = false
    @State private var savedSearchName = ""
    @FocusState private var searchFieldFocused: Bool

    init(query: String = "", filter: NoteFilter = .all, tag: String? = nil) {
        _query = State(initialValue: query)
        _filter = State(initialValue: filter)
        _tag = State(initialValue: tag)
    }

    private var activeNotes: [Note] {
        allNotes.filter { !$0.isInTrash }
    }

    private var results: [SearchResult] {
        SearchEngine.search(
            notes: activeNotes,
            query: query,
            filter: filter,
            tag: tag,
            allowFuzzy: allowFuzzy
        )
    }

    private var isQueryEmpty: Bool {
        query.trimmingCharacters(in: .whitespaces).isEmpty
    }

    var body: some View {
        VStack(spacing: 0) {
            searchField
            filterChips
            content
        }
        .navigationTitle("搜索")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if !isQueryEmpty {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("保存搜索") {
                        savedSearchName = query
                        isSavingSearch = true
                    }
                }
            }
        }
        .alert("保存为智能文件夹", isPresented: $isSavingSearch) {
            TextField("名称", text: $savedSearchName)
            Button("取消", role: .cancel) {}
            Button("保存") { saveSearch() }
        } message: {
            Text("保存后可在“智能文件夹”中一键查看这组结果。")
        }
        .onAppear {
            recentSearches = RecentSearchStore.load()
            if isQueryEmpty { searchFieldFocused = true }
        }
    }

    // MARK: - 子视图

    private var searchField: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
            TextField("搜索记录、拼音或图片文字", text: $query)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .focused($searchFieldFocused)
                .submitLabel(.search)
                .onSubmit { recordRecentSearch() }
            if !query.isEmpty {
                Button {
                    query = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("清除搜索")
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(Color(.secondarySystemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .padding(.horizontal)
        .padding(.top, 8)
    }

    private var filterChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(NoteFilter.allCases) { item in
                    FilterChip(title: item.title, isSelected: filter == item) {
                        filter = item
                    }
                }
                if let tag {
                    FilterChip(title: "#\(tag) ✕", isSelected: true) {
                        self.tag = nil
                    }
                }
                if allowFuzzy {
                    FilterChip(title: "模糊匹配 ✕", isSelected: true) {
                        allowFuzzy = false
                    }
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 10)
        }
    }

    @ViewBuilder
    private var content: some View {
        if isQueryEmpty {
            emptyQueryContent
        } else if results.isEmpty {
            noResultsContent
        } else {
            resultList
        }
    }

    private var emptyQueryContent: some View {
        List {
            if !recentSearches.isEmpty {
                Section("最近搜索") {
                    ForEach(recentSearches, id: \.self) { term in
                        Button {
                            query = term
                        } label: {
                            Label(term, systemImage: "clock.arrow.circlepath")
                                .foregroundStyle(.primary)
                        }
                        .swipeActions(edge: .trailing) {
                            Button(role: .destructive) {
                                RecentSearchStore.remove(term)
                                recentSearches = RecentSearchStore.load()
                            } label: {
                                Label("删除", systemImage: "trash")
                            }
                        }
                    }
                }
            }
            Section("试试这样搜") {
                Text("输入 huiyi 或 hy 可以找到“会议”；截图里的文字也能搜。")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            if !results.isEmpty {
                Section("全部记录") {
                    ForEach(results) { result in
                        resultRow(result)
                    }
                }
            }
        }
        .listStyle(.plain)
    }

    private var resultList: some View {
        List {
            Section("\(results.count) 条结果") {
                ForEach(results) { result in
                    resultRow(result)
                }
            }
        }
        .listStyle(.plain)
    }

    private func resultRow(_ result: SearchResult) -> some View {
        NavigationLink {
            NoteEditorView(note: result.note)
        } label: {
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    if result.note.isPinned {
                        Image(systemName: "pin.fill")
                            .font(.caption)
                            .foregroundStyle(Theme.primary)
                    }
                    Text(result.note.displayTitle)
                        .font(.headline)
                        .lineLimit(1)
                    if result.matchedInOCR {
                        Text("来自图片")
                            .font(.caption2)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Theme.accent.opacity(0.5))
                            .clipShape(Capsule())
                    }
                }
                HighlightedText(text: result.snippet, terms: result.highlightTerms)
                HStack(spacing: 6) {
                    Text(DateFormatting.relative(result.note.updatedAt))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    ForEach(result.note.tags.prefix(3), id: \.self) { tag in
                        TagBadge(tag: tag)
                    }
                }
            }
            .padding(.vertical, 4)
        }
        .simultaneousGesture(TapGesture().onEnded { recordRecentSearch() })
    }

    private var noResultsContent: some View {
        VStack(spacing: 16) {
            ContentUnavailableView(
                "没有找到“\(query)”",
                systemImage: "magnifyingglass",
                description: Text("可以清除筛选，或放宽为模糊匹配再试。")
            )
            HStack(spacing: 12) {
                Button("清除筛选") {
                    filter = .all
                    tag = nil
                }
                .buttonStyle(.bordered)
                Button("放宽匹配") {
                    allowFuzzy = true
                }
                .buttonStyle(.borderedProminent)
                .tint(Theme.primary)
            }
        }
        .padding()
    }

    // MARK: - 动作

    private func recordRecentSearch() {
        guard !isQueryEmpty else { return }
        RecentSearchStore.add(query)
        recentSearches = RecentSearchStore.load()
    }

    private func saveSearch() {
        let name = savedSearchName.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty else { return }
        let saved = SavedSearch(name: name, query: query, filter: filter)
        modelContext.insert(saved)
        try? modelContext.save()
        recordRecentSearch()
    }
}

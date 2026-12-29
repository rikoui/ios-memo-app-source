import SwiftUI
import SwiftData

/// 首页（记录）：大标题、搜索入口、筛选 chips、笔记列表、新建按钮。
struct HomeView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Note.updatedAt, order: .reverse) private var allNotes: [Note]

    @State private var filter: NoteFilter = .all
    @State private var selectedTag: String?
    @State private var newNote: Note?

    private var activeNotes: [Note] {
        allNotes.filter { !$0.isInTrash }
    }

    private var allTags: [String] {
        Array(Set(activeNotes.flatMap { $0.tags })).sorted()
    }

    private var visibleNotes: [Note] {
        SearchEngine.search(
            notes: activeNotes,
            query: "",
            filter: filter,
            tag: selectedTag
        ).map { $0.note }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                searchEntry
                filterChips
                noteList
            }
            .navigationTitle("备忘录")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        createNote()
                    } label: {
                        Image(systemName: "square.and.pencil")
                    }
                    .accessibilityLabel("新建记录")
                }
            }
            .sheet(item: $newNote) { note in
                NavigationStack {
                    NoteEditorView(note: note)
                }
            }
        }
    }

    // MARK: - 子视图

    private var searchEntry: some View {
        NavigationLink {
            SearchView()
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                Text("搜索记录、拼音或图片文字")
                    .foregroundStyle(.secondary)
                Spacer()
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(Color(.secondarySystemBackground))
            .clipShape(RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
        .padding(.horizontal)
        .padding(.top, 8)
    }

    private var filterChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(NoteFilter.allCases) { item in
                    FilterChip(title: item.title, isSelected: filter == item && selectedTag == nil) {
                        filter = item
                        selectedTag = nil
                    }
                }
                ForEach(allTags, id: \.self) { tag in
                    FilterChip(title: "#\(tag)", isSelected: selectedTag == tag) {
                        selectedTag = selectedTag == tag ? nil : tag
                    }
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 10)
        }
    }

    @ViewBuilder
    private var noteList: some View {
        if visibleNotes.isEmpty {
            ContentUnavailableView(
                "还没有记录",
                systemImage: "note.text",
                description: Text("点右上角按钮，写下第一条记录。")
            )
        } else {
            List {
                ForEach(visibleNotes) { note in
                    NavigationLink {
                        NoteEditorView(note: note)
                    } label: {
                        NoteRow(note: note)
                    }
                    .swipeActions(edge: .leading) {
                        Button {
                            note.isPinned.toggle()
                            note.updatedAt = Date()
                            try? modelContext.save()
                        } label: {
                            Label(note.isPinned ? "取消置顶" : "置顶",
                                  systemImage: note.isPinned ? "pin.slash" : "pin")
                        }
                        .tint(Theme.primary)
                    }
                    .swipeActions(edge: .trailing) {
                        Button(role: .destructive) {
                            note.deletedAt = Date()
                            try? modelContext.save()
                        } label: {
                            Label("删除", systemImage: "trash")
                        }
                    }
                }
            }
            .listStyle(.plain)
        }
    }

    private func createNote() {
        let note = Note()
        modelContext.insert(note)
        try? modelContext.save()
        newNote = note
    }
}

/// 笔记列表行：标题、摘要、标签、时间与状态图标。
struct NoteRow: View {
    let note: Note

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                if note.isPinned {
                    Image(systemName: "pin.fill")
                        .font(.caption)
                        .foregroundStyle(Theme.primary)
                }
                Text(note.displayTitle)
                    .font(.headline)
                    .lineLimit(1)
                if note.imageData != nil {
                    Image(systemName: "photo")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Text(note.previewText)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .lineLimit(2)
            HStack(spacing: 6) {
                Text(DateFormatting.relative(note.updatedAt))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                ForEach(note.tags.prefix(3), id: \.self) { tag in
                    TagBadge(tag: tag)
                }
            }
        }
        .padding(.vertical, 4)
    }
}

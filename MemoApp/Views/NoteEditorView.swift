import SwiftUI
import UIKit
import SwiftData
import PhotosUI

/// 编辑页：标题与正文、自动保存、#标签解析、加图片并做 OCR。
struct NoteEditorView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Bindable var note: Note

    @State private var photoItem: PhotosPickerItem?
    @State private var isPhotoPickerPresented = false
    @State private var isRecognizing = false
    @State private var savedAt: Date?
    @State private var tagInput = ""

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                TextField("标题", text: $note.title)
                    .font(.title2.bold())
                    .onChange(of: note.title) { _, _ in scheduleSave() }

                if !note.tags.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(note.tags, id: \.self) { tag in
                                TagBadge(tag: tag)
                            }
                        }
                    }
                }

                TextEditor(text: $note.body)
                    .font(.body)
                    .frame(minHeight: 260)
                    .scrollContentBackground(.hidden)
                    .onChange(of: note.body) { _, _ in scheduleSave() }

                if let imageData = note.imageData,
                   let uiImage = UIImage(data: imageData) {
                    VStack(alignment: .leading, spacing: 8) {
                        Image(uiImage: uiImage)
                            .resizable()
                            .scaledToFit()
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                        if isRecognizing {
                            Label("正在识别图片文字…", systemImage: "text.viewfinder")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        } else if !note.ocrText.isEmpty {
                            Label("图片文字已加入搜索", systemImage: "checkmark.circle")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Button(role: .destructive) {
                            note.imageData = nil
                            note.ocrText = ""
                            scheduleSave()
                        } label: {
                            Label("移除图片", systemImage: "trash")
                                .font(.subheadline)
                        }
                    }
                }

                Divider()

                HStack {
                    TextField("添加标签，回车确认", text: $tagInput)
                        .textInputAutocapitalization(.never)
                        .onSubmit { addTagFromInput() }
                    Button("添加") { addTagFromInput() }
                        .disabled(tagInput.trimmingCharacters(in: .whitespaces).isEmpty)
                }
                .font(.subheadline)

                Text("小提示：在正文里写 #工作 这样的标签，会自动识别。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding()
        }
        .navigationTitle(note.displayTitle)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .bottomBar) {
                Button {
                    isPhotoPickerPresented = true
                } label: {
                    Label("加图片", systemImage: "photo.badge.plus")
                }
                Button {
                    note.isPinned.toggle()
                    scheduleSave()
                } label: {
                    Label(note.isPinned ? "取消置顶" : "置顶",
                          systemImage: note.isPinned ? "pin.slash" : "pin")
                }
                Spacer()
                if let savedAt {
                    Text("已自动保存 · \(DateFormatting.timeString(savedAt))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("完成") {
                    save()
                    dismiss()
                }
            }
        }
        .photosPicker(
            isPresented: $isPhotoPickerPresented,
            selection: $photoItem,
            matching: .images
        )
        .onChange(of: photoItem) { _, newItem in
            guard let newItem else { return }
            Task { await loadPhoto(newItem) }
        }
        .onDisappear { save() }
    }

    // MARK: - 保存与标签

    /// 每次编辑都落库并更新时间；同时从标题与正文中解析 #标签 合并。
    private func scheduleSave() {
        mergeHashtagTags()
        note.updatedAt = Date()
        save()
    }

    private func save() {
        do {
            try modelContext.save()
            savedAt = Date()
        } catch {
            // 本地保存失败极少发生；保留编辑内容，下一次输入会再次尝试保存。
        }
    }

    private func mergeHashtagTags() {
        let found = Self.hashtags(in: note.title + " " + note.body)
        guard !found.isEmpty else { return }
        let merged = note.tags + found.filter { !note.tags.contains($0) }
        if merged != note.tags {
            note.tags = merged
        }
    }

    /// 提取文本中的 #标签（不含 # 本身）。
    static func hashtags(in text: String) -> [String] {
        let pattern = "#([^\\s#，。；：、,.!?！？]+)"
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        let range = NSRange(text.startIndex..., in: text)
        return regex.matches(in: text, range: range).compactMap { match in
            guard let tagRange = Range(match.range(at: 1), in: text) else { return nil }
            return String(text[tagRange])
        }
    }

    private func addTagFromInput() {
        let tag = tagInput
            .trimmingCharacters(in: .whitespaces)
            .replacingOccurrences(of: "#", with: "")
        guard !tag.isEmpty else { return }
        if !note.tags.contains(tag) {
            note.tags = note.tags + [tag]
        }
        tagInput = ""
        scheduleSave()
    }

    // MARK: - 图片与 OCR

    private func loadPhoto(_ item: PhotosPickerItem) async {
        guard let data = try? await item.loadTransferable(type: Data.self) else { return }
        note.imageData = data
        scheduleSave()
        isRecognizing = true
        let text = await OCRService.recognizeText(in: data)
        note.ocrText = text
        isRecognizing = false
        scheduleSave()
    }
}

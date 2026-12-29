import Foundation
import SwiftData

// MARK: - 笔记

/// 一条普通备忘录记录。
///
/// 标签以逗号分隔的字符串 `tagsRaw` 存储（SwiftData 对数组属性支持有限，
/// 字符串存储更稳妥），对外通过计算属性 `tags` 读写。
@Model
final class Note {
    @Attribute(.unique) var id: UUID
    var title: String
    var body: String
    /// 逗号分隔的标签，例如 "工作,报销"。
    var tagsRaw: String
    var isPinned: Bool
    var createdAt: Date
    var updatedAt: Date
    /// 图片经 Vision OCR 识别出的文字，参与搜索；无图片时为空字符串。
    var ocrText: String
    /// 笔记配图，外部存储避免撑大数据库文件。
    @Attribute(.externalStorage) var imageData: Data?
    /// 非空表示已移入回收站，记录删除时间。
    var deletedAt: Date?

    init(
        title: String = "",
        body: String = "",
        tags: [String] = [],
        isPinned: Bool = false,
        ocrText: String = "",
        imageData: Data? = nil
    ) {
        self.id = UUID()
        self.title = title
        self.body = body
        self.tagsRaw = tags.joined(separator: ",")
        self.isPinned = isPinned
        self.createdAt = Date()
        self.updatedAt = Date()
        self.ocrText = ocrText
        self.imageData = imageData
        self.deletedAt = nil
    }

    /// 标签数组视图，读写都会同步到 `tagsRaw` 并去重、去空白。
    var tags: [String] {
        get {
            tagsRaw
                .split(separator: ",")
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty }
        }
        set {
            var seen = Set<String>()
            let cleaned = newValue
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty && seen.insert($0).inserted }
            tagsRaw = cleaned.joined(separator: ",")
        }
    }

    /// 列表展示标题：优先用标题，其次取正文首行，最后给占位文案。
    var displayTitle: String {
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedTitle.isEmpty { return trimmedTitle }
        let firstLine = body
            .split(separator: "\n", omittingEmptySubsequences: true)
            .first
            .map(String.init)?
            .trimmingCharacters(in: .whitespaces) ?? ""
        return firstLine.isEmpty ? "无标题记录" : firstLine
    }

    /// 列表展示摘要：正文去掉换行后的前一段文字。
    var previewText: String {
        let flattened = body
            .replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespaces)
        return flattened.isEmpty ? "暂无正文" : flattened
    }

    var isInTrash: Bool { deletedAt != nil }
}

// MARK: - 保存的搜索（智能文件夹）

/// 一条保存下来的搜索条件，只存查询本身，不搬动笔记。
@Model
final class SavedSearch {
    @Attribute(.unique) var id: UUID
    var name: String
    var query: String
    /// 对应 `NoteFilter.rawValue`。
    var filterRaw: String
    var createdAt: Date

    init(name: String, query: String, filter: NoteFilter) {
        self.id = UUID()
        self.name = name
        self.query = query
        self.filterRaw = filter.rawValue
        self.createdAt = Date()
    }

    var filter: NoteFilter {
        NoteFilter(rawValue: filterRaw) ?? .all
    }
}

// MARK: - 保险库条目

/// 一条账号密码记录。
///
/// 安全约定：
/// - `usernameData` / `passwordData` 只能存放 VaultCrypto 输出的 AES-GCM 密文，
///   绝不允许把明文用户名或密码写入本模型；
/// - 服务名、网址、标签是非敏感元数据，可以参与保险库内搜索；
/// - 本模型不与普通笔记混存搜索索引，密码不进入任何搜索、日志或 OCR 流程。
@Model
final class Credential {
    @Attribute(.unique) var id: UUID
    /// 服务 / 应用名称，例如“邮箱”“银行”。
    var service: String
    var url: String
    /// 逗号分隔的标签。
    var tagsRaw: String
    /// AES-GCM 加密后的用户名密文。
    var usernameData: Data
    /// AES-GCM 加密后的密码密文。
    var passwordData: Data
    var createdAt: Date
    var updatedAt: Date

    init(
        service: String,
        url: String,
        tags: [String],
        usernameData: Data,
        passwordData: Data
    ) {
        self.id = UUID()
        self.service = service
        self.url = url
        self.tagsRaw = tags.joined(separator: ",")
        self.usernameData = usernameData
        self.passwordData = passwordData
        self.createdAt = Date()
        self.updatedAt = Date()
    }

    var tags: [String] {
        get {
            tagsRaw
                .split(separator: ",")
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty }
        }
        set {
            var seen = Set<String>()
            let cleaned = newValue
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty && seen.insert($0).inserted }
            tagsRaw = cleaned.joined(separator: ",")
        }
    }
}

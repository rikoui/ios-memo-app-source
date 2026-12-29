import Foundation

/// 笔记列表 / 搜索共用的筛选条件。
enum NoteFilter: String, CaseIterable, Identifiable {
    case all
    case pinned
    case withImages
    case tagged

    var id: String { rawValue }

    var title: String {
        switch self {
        case .all: return "全部"
        case .pinned: return "置顶"
        case .withImages: return "有图片"
        case .tagged: return "有标签"
        }
    }

    func matches(_ note: Note) -> Bool {
        switch self {
        case .all: return true
        case .pinned: return note.isPinned
        case .withImages: return note.imageData != nil
        case .tagged: return !note.tags.isEmpty
        }
    }
}

/// 一条搜索结果：笔记本体、相关度分数、带上下文的片段，
/// 以及需要在片段中高亮的词（拼音命中时为对应的中文子串）。
struct SearchResult: Identifiable {
    let note: Note
    let score: Int
    let snippet: String
    let highlightTerms: [String]
    /// 命中是否来自图片 OCR 文字，结果页据此标注“来自图片”。
    let matchedInOCR: Bool

    var id: UUID { note.id }
}

/// 内存全文搜索引擎。
///
/// 第一版不接入 SQLite FTS5，而是对本地笔记做内存索引式匹配：
/// 文本规范化 + 拼音全拼 + 拼音首字母 + 子序列模糊匹配，
/// 按标题 > 正文 > OCR 的权重打分，置顶与最近更新加权。
/// 笔记量达到数千条后可按 README 的说明迁移到 FTS5 trigram。
enum SearchEngine {

    // MARK: - 对外入口

    /// 在给定笔记中搜索。回收站中的笔记应由调用方预先过滤掉。
    /// - Parameters:
    ///   - query: 用户输入，可以是中文、拼音全拼、拼音首字母或片段。
    ///   - filter: 叠加的筛选条件。
    ///   - tag: 可选的标签限定（智能文件夹按标签进入时使用）。
    ///   - allowFuzzy: 是否允许子序列模糊匹配（无结果时“放宽匹配”会打开）。
    static func search(
        notes: [Note],
        query: String,
        filter: NoteFilter = .all,
        tag: String? = nil,
        allowFuzzy: Bool = true
    ) -> [SearchResult] {
        let trimmedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let candidates = notes.filter { note in
            filter.matches(note) && (tag == nil || note.tags.contains(tag!))
        }

        // 空查询：按置顶优先、最近更新排序直接返回。
        guard !trimmedQuery.isEmpty else {
            return candidates
                .sorted(by: defaultOrder)
                .map {
                    SearchResult(
                        note: $0,
                        score: 0,
                        snippet: snippet(from: $0.previewText, query: ""),
                        highlightTerms: [],
                        matchedInOCR: false
                    )
                }
        }

        let normalizedQuery = normalize(trimmedQuery)
        var results: [SearchResult] = []

        for note in candidates {
            guard let match = match(note: note, normalizedQuery: normalizedQuery, allowFuzzy: allowFuzzy) else {
                continue
            }
            var score = match.score
            if note.isPinned { score += 15 }
            // 最近 7 天更新过的笔记小幅加权，越新权重越高（最多 +7）。
            let daysAgo = Date().timeIntervalSince(note.updatedAt) / 86_400
            if daysAgo < 7 { score += max(0, 7 - Int(daysAgo)) }

            results.append(
                SearchResult(
                    note: note,
                    score: score,
                    snippet: match.snippet,
                    highlightTerms: match.highlightTerms,
                    matchedInOCR: match.matchedInOCR
                )
            )
        }

        return results.sorted {
            if $0.score != $1.score { return $0.score > $1.score }
            return $0.note.updatedAt > $1.note.updatedAt
        }
    }

    // MARK: - 单条匹配

    private struct Match {
        var score: Int
        var snippet: String
        var highlightTerms: [String]
        var matchedInOCR: Bool
    }

    private static func match(note: Note, normalizedQuery: String, allowFuzzy: Bool) -> Match? {
        // 字段与权重：标题最高，正文次之，标签与 OCR 较低。
        let fields: [(text: String, weight: Int, isOCR: Bool)] = [
            (note.displayTitle, 100, false),
            (note.body, 60, false),
            (note.tags.joined(separator: " "), 50, false),
            (note.ocrText, 40, true)
        ]

        var totalScore = 0
        var bestSnippet: String?
        var bestSnippetWeight = -1
        var highlightTerms: [String] = []
        var matchedInOCR = false

        for field in fields where !field.text.isEmpty {
            guard let fieldMatch = matchField(
                text: field.text,
                normalizedQuery: normalizedQuery,
                allowFuzzy: allowFuzzy
            ) else { continue }

            totalScore += field.weight + fieldMatch.bonus
            if field.isOCR { matchedInOCR = true }
            if let term = fieldMatch.highlightTerm, !highlightTerms.contains(term) {
                highlightTerms.append(term)
            }
            if field.weight > bestSnippetWeight {
                bestSnippetWeight = field.weight
                bestSnippet = snippet(from: field.text, query: fieldMatch.highlightTerm ?? "")
            }
        }

        guard totalScore > 0 else { return nil }
        return Match(
            score: totalScore,
            snippet: bestSnippet ?? snippet(from: note.previewText, query: ""),
            highlightTerms: highlightTerms,
            matchedInOCR: matchedInOCR
        )
    }

    private struct FieldMatch {
        var bonus: Int
        var highlightTerm: String?
    }

    /// 单个字段的匹配，依次尝试：原文包含、拼音全拼、拼音首字母、子序列模糊。
    private static func matchField(
        text: String,
        normalizedQuery: String,
        allowFuzzy: Bool
    ) -> FieldMatch? {
        let normalizedText = normalize(text)

        // 1. 原文直接包含（中文关键词、数字、字母片段）。
        if normalizedText.contains(normalizedQuery) {
            let bonus = normalizedText.hasPrefix(normalizedQuery) ? 20 : 10
            // 高亮词取原文中真实出现的子串，保留原始大小写。
            let term = originalSubstring(in: text, matchingNormalized: normalizedQuery)
            return FieldMatch(bonus: bonus, highlightTerm: term)
        }

        // 以下拼音类匹配只对纯字母查询有意义。
        let isAlphabeticQuery = normalizedQuery.allSatisfy { $0.isLetter && $0.isASCII }
        if isAlphabeticQuery {
            // 2. 拼音全拼，例如 huiyi 命中“会议”。
            let pinyin = pinyinString(of: text)
            if pinyin.contains(normalizedQuery) {
                let term = chineseSubstring(in: text, whosePinyinContains: normalizedQuery)
                return FieldMatch(bonus: 8, highlightTerm: term)
            }
            // 3. 拼音首字母，例如 hy 命中“会议”。
            let initials = pinyinInitials(of: text)
            if initials.contains(normalizedQuery) {
                let term = chineseSubstring(in: text, whoseInitialsContain: normalizedQuery)
                return FieldMatch(bonus: 6, highlightTerm: term)
            }
            // 4. 子序列模糊：查询字母按顺序出现在拼音中即可。
            if allowFuzzy, normalizedQuery.count >= 2,
               isSubsequence(normalizedQuery, of: pinyin) {
                return FieldMatch(bonus: 2, highlightTerm: nil)
            }
        } else if allowFuzzy, normalizedQuery.count >= 2,
                  isSubsequence(normalizedQuery, of: normalizedText) {
            // 中文查询的子序列模糊，例如“会纪”命中“会议纪要”。
            return FieldMatch(bonus: 2, highlightTerm: nil)
        }

        return nil
    }

    // MARK: - 文本规范化与拼音

    /// 规范化：全角转半角、转小写、去掉空白与常见标点，
    /// 让“Ｈｕｉ Ｙｉ”和“huiyi”能互相命中。
    static func normalize(_ text: String) -> String {
        let halfWidth = text.applyingTransform(.fullwidthToHalfwidth, reverse: false) ?? text
        let lowered = halfWidth.lowercased()
        return lowered.filter { !$0.isWhitespace && !$0.isPunctuation }
    }

    /// 把文本转成无声调、无空格的拼音串；非汉字字符原样保留（小写）。
    /// 例如“周会纪要” -> "zhouhuijiyao"。
    static func pinyinString(of text: String) -> String {
        let mutable = NSMutableString(string: text)
        CFStringTransform(mutable, nil, kCFStringTransformToLatin, false)
        CFStringTransform(mutable, nil, kCFStringTransformStripDiacritics, false)
        return normalize(mutable as String)
    }

    /// 拼音首字母串，例如“周会纪要” -> "zhjy"；英文单词取首字母。
    static func pinyinInitials(of text: String) -> String {
        var initials = ""
        for character in text {
            if character.isWhitespace || character.isPunctuation { continue }
            let pinyin = pinyinString(of: String(character))
            if let first = pinyin.first, first.isLetter {
                initials.append(first)
            }
        }
        return initials
    }

    /// 判断 `needle` 是否为 `haystack` 的子序列（字符按顺序出现，不要求连续）。
    static func isSubsequence(_ needle: String, of haystack: String) -> Bool {
        var iterator = haystack.makeIterator()
        for character in needle {
            var found = false
            while let next = iterator.next() {
                if next == character { found = true; break }
            }
            if !found { return false }
        }
        return true
    }

    // MARK: - 片段与高亮词

    /// 截取带上下文的片段：命中位置前后各保留一段文字，超出部分用省略号。
    static func snippet(from text: String, query: String, contextLength: Int = 26) -> String {
        let flattened = text
            .replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty,
              let range = flattened.range(of: query, options: [.caseInsensitive]) else {
            return String(flattened.prefix(contextLength * 2))
                + (flattened.count > contextLength * 2 ? "…" : "")
        }
        let start = flattened.index(
            range.lowerBound,
            offsetBy: -contextLength,
            limitedBy: flattened.startIndex
        ) ?? flattened.startIndex
        let end = flattened.index(
            range.upperBound,
            offsetBy: contextLength,
            limitedBy: flattened.endIndex
        ) ?? flattened.endIndex
        var result = String(flattened[start..<end])
        if start > flattened.startIndex { result = "…" + result }
        if end < flattened.endIndex { result += "…" }
        return result
    }

    /// 在原文中找到与规范化查询对应的真实子串（用于高亮）。
    private static func originalSubstring(in text: String, matchingNormalized query: String) -> String? {
        if let range = text.range(of: query, options: [.caseInsensitive]) {
            return String(text[range])
        }
        return nil
    }

    /// 找一段中文子串，使其拼音包含查询串，用于拼音命中时的高亮。
    /// 例如文本含“会议”，查询 huiyi 时返回“会议”。
    private static func chineseSubstring(in text: String, whosePinyinContains query: String) -> String? {
        let characters = Array(text)
        guard !characters.isEmpty else { return nil }
        let maxWindow = min(characters.count, 8)
        for windowSize in 1...maxWindow {
            for start in 0...(characters.count - windowSize) {
                let candidate = String(characters[start..<(start + windowSize)])
                if pinyinString(of: candidate).contains(query) {
                    return candidate
                }
            }
        }
        return nil
    }

    /// 找一段中文子串，使其拼音首字母包含查询串，用于首字母命中时的高亮。
    private static func chineseSubstring(in text: String, whoseInitialsContain query: String) -> String? {
        let characters = Array(text)
        guard !characters.isEmpty, query.count <= characters.count else { return nil }
        let windowSize = query.count
        for start in 0...(characters.count - windowSize) {
            let candidate = String(characters[start..<(start + windowSize)])
            if pinyinInitials(of: candidate).contains(query) {
                return candidate
            }
        }
        return nil
    }

    private static func defaultOrder(_ lhs: Note, _ rhs: Note) -> Bool {
        if lhs.isPinned != rhs.isPinned { return lhs.isPinned }
        return lhs.updatedAt > rhs.updatedAt
    }
}

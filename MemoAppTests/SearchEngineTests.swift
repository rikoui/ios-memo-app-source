import XCTest
@testable import MemoApp

/// SearchEngine 单元测试：拼音全拼、首字母、模糊子序列、片段截取与排序。
final class SearchEngineTests: XCTestCase {

    private func makeNotes() -> [Note] {
        [
            Note(title: "周会纪要：上线排期",
                 body: "会议决定周五灰度发布，搜索体验先行。",
                 tags: ["工作"], isPinned: true),
            Note(title: "报销：打车与餐费",
                 body: "本周报销合计 486 元。",
                 tags: ["报销"]),
            Note(title: "会议室预订截图",
                 body: "评审会已经订好会议室。",
                 tags: ["工作"],
                 ocrText: "会议室 A301 预订成功 周一 10:00")
        ]
    }

    // MARK: - 拼音

    func testPinyinString() {
        XCTAssertEqual(SearchEngine.pinyinString(of: "会议"), "huiyi")
        XCTAssertEqual(SearchEngine.pinyinString(of: "周会纪要"), "zhouhuijiyao")
    }

    func testPinyinInitials() {
        XCTAssertEqual(SearchEngine.pinyinInitials(of: "会议"), "hy")
        XCTAssertEqual(SearchEngine.pinyinInitials(of: "周会纪要"), "zhjy")
    }

    func testSearchByFullPinyin() {
        let results = SearchEngine.search(notes: makeNotes(), query: "huiyi")
        XCTAssertFalse(results.isEmpty)
        XCTAssertTrue(results.contains { $0.note.title.contains("会议室") })
        // 拼音命中时应给出中文高亮词。
        XCTAssertTrue(results.flatMap { $0.highlightTerms }.contains("会议"))
    }

    func testSearchByInitials() {
        let results = SearchEngine.search(notes: makeNotes(), query: "hy")
        XCTAssertFalse(results.isEmpty)
        XCTAssertTrue(results.contains { $0.note.title.contains("会议室") })
    }

    // MARK: - 原文与模糊

    func testSearchByChineseKeyword() {
        let results = SearchEngine.search(notes: makeNotes(), query: "报销")
        XCTAssertEqual(results.count, 1)
        XCTAssertEqual(results.first?.note.title, "报销：打车与餐费")
    }

    func testFuzzySubsequence() {
        XCTAssertTrue(SearchEngine.isSubsequence("周纪", of: "周会纪要"))
        XCTAssertTrue(SearchEngine.isSubsequence("hyjy", of: "huiyijiyao"))
        XCTAssertFalse(SearchEngine.isSubsequence("yx", of: "huiyi"))

        let results = SearchEngine.search(notes: makeNotes(), query: "周纪")
        XCTAssertTrue(results.contains { $0.note.title.contains("周会纪要") })
    }

    func testFuzzyCanBeDisabled() {
        let results = SearchEngine.search(
            notes: makeNotes(), query: "周纪", allowFuzzy: false
        )
        XCTAssertFalse(results.contains { $0.note.title.contains("周会纪要") })
    }

    // MARK: - OCR 与筛选

    func testSearchMatchesOCRText() {
        let results = SearchEngine.search(notes: makeNotes(), query: "A301")
        XCTAssertEqual(results.count, 1)
        XCTAssertEqual(results.first?.matchedInOCR, true)
    }

    func testFilterPinnedOnly() {
        let results = SearchEngine.search(
            notes: makeNotes(), query: "", filter: .pinned
        )
        XCTAssertEqual(results.count, 1)
        XCTAssertEqual(results.first?.note.isPinned, true)
    }

    func testTagFilter() {
        let results = SearchEngine.search(
            notes: makeNotes(), query: "", tag: "报销"
        )
        XCTAssertEqual(results.count, 1)
        XCTAssertEqual(results.first?.note.title, "报销：打车与餐费")
    }

    // MARK: - 片段与规范化

    func testSnippetContainsContext() {
        let text = "这是一段很长很长的前置文字用来测试片段截取，会议决定周五发布，后面还有很多很多的后续文字内容。"
        let snippet = SearchEngine.snippet(from: text, query: "会议", contextLength: 6)
        XCTAssertTrue(snippet.contains("会议"))
        XCTAssertTrue(snippet.hasPrefix("…"))
        XCTAssertTrue(snippet.hasSuffix("…"))
    }

    func testSnippetWithoutQuery() {
        let snippet = SearchEngine.snippet(from: "短文本", query: "")
        XCTAssertEqual(snippet, "短文本")
    }

    func testNormalizeFullWidthAndCase() {
        XCTAssertEqual(SearchEngine.normalize("Ｈｕｉ Ｙｉ"), "huiyi")
        XCTAssertEqual(SearchEngine.normalize("Hui-Yi"), "huiyi")
    }

    func testEmptyQueryReturnsPinnedFirst() {
        let results = SearchEngine.search(notes: makeNotes(), query: "")
        XCTAssertEqual(results.first?.note.isPinned, true)
    }
}

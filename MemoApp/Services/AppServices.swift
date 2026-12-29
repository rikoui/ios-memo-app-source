import Foundation
import SwiftData

/// 最近搜索词的本地存储（最多保留 10 条）。
enum RecentSearchStore {
    private static let key = "recentSearches"
    private static let limit = 10

    static func load() -> [String] {
        UserDefaults.standard.stringArray(forKey: key) ?? []
    }

    static func add(_ query: String) {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        var items = load().filter { $0 != trimmed }
        items.insert(trimmed, at: 0)
        UserDefaults.standard.set(Array(items.prefix(limit)), forKey: key)
    }

    static func remove(_ query: String) {
        let items = load().filter { $0 != query }
        UserDefaults.standard.set(items, forKey: key)
    }

    static func clear() {
        UserDefaults.standard.removeObject(forKey: key)
    }
}

/// 首次启动时插入的虚构示例笔记，帮助用户立刻体验搜索。
/// 只在从未种子化且库为空时插入一次；不预置任何账号密码。
enum SeedData {
    private static let seededKey = "hasSeededSampleNotes"

    @MainActor
    static func insertIfNeeded(context: ModelContext) {
        guard !UserDefaults.standard.bool(forKey: seededKey) else { return }
        let descriptor = FetchDescriptor<Note>()
        let existingCount = (try? context.fetchCount(descriptor)) ?? 0
        guard existingCount == 0 else {
            UserDefaults.standard.set(true, forKey: seededKey)
            return
        }

        let now = Date()
        let samples: [(title: String, body: String, tags: [String], pinned: Bool, ocr: String, hoursAgo: Double)] = [
            (
                "周会纪要：上线排期",
                "会议决定周五灰度发布，搜索体验先行，语义搜索排入下一版。负责人周三前补齐埋点清单。#工作 #上线",
                ["工作", "上线"], true, "", 2
            ),
            (
                "报销：打车与餐费",
                "本周报销合计 486 元，含 2 张票据截图，月底前提交财务系统。#报销",
                ["报销"], false, "", 26
            ),
            (
                "会议室预订截图",
                "下周一上午的评审会已经订好会议室，截图在相册里。#工作",
                ["工作"], false, "会议室 A301 预订成功 周一 10:00 评审会", 50
            ),
            (
                "给妈妈的生日礼物想法",
                "围巾、保温杯、按摩仪三选一，提前一周下单，记得写贺卡。#生活",
                ["生活"], false, "", 96
            ),
            (
                "灵感：打开就能找到",
                "备忘录的核心不是记，而是找。拼音、首字母、截图文字都要能搜到。#想法",
                ["想法"], false, "", 140
            )
        ]

        for sample in samples {
            let note = Note(
                title: sample.title,
                body: sample.body,
                tags: sample.tags,
                isPinned: sample.pinned,
                ocrText: sample.ocr
            )
            note.createdAt = now.addingTimeInterval(-sample.hoursAgo * 3600)
            note.updatedAt = note.createdAt
            context.insert(note)
        }
        try? context.save()
        UserDefaults.standard.set(true, forKey: seededKey)
    }
}

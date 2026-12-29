import SwiftUI
import UIKit

/// 全局配色：主色克莱因蓝 #022A99，点缀靓丽黄 #FBCD08
/// （来自配色文档《颜色搭配》第 1 组）。
enum Theme {
    static let primary = Color(hex: 0x022A99)
    static let accent = Color(hex: 0xFBCD08)
    static let primarySoft = Color(hex: 0x022A99).opacity(0.08)
}

extension Color {
    /// 用 0xRRGGBB 形式的十六进制整数创建颜色。
    init(hex: UInt32) {
        let red = Double((hex >> 16) & 0xFF) / 255.0
        let green = Double((hex >> 8) & 0xFF) / 255.0
        let blue = Double(hex & 0xFF) / 255.0
        self.init(red: red, green: green, blue: blue)
    }
}

/// 筛选用的胶囊按钮。
struct FilterChip: View {
    let title: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.subheadline)
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .background(isSelected ? Theme.primary : Color(.secondarySystemBackground))
                .foregroundStyle(isSelected ? Color.white : Color.primary)
                .clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

/// 笔记标签小徽标。
struct TagBadge: View {
    let tag: String

    var body: some View {
        Text("#\(tag)")
            .font(.caption)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Theme.primarySoft)
            .foregroundStyle(Theme.primary)
            .clipShape(Capsule())
    }
}

/// 带关键词高亮的文本：把 `terms` 在 `text` 中的出现位置标为克莱因蓝加粗，
/// 并带一点靓丽黄底色，方便在搜索结果里一眼认出命中位置。
struct HighlightedText: View {
    let text: String
    let terms: [String]
    var font: Font = .subheadline
    var lineLimit: Int? = 2

    var body: some View {
        Text(attributedText)
            .font(font)
            .lineLimit(lineLimit)
    }

    private var attributedText: AttributedString {
        var result = AttributedString(text)
        result.foregroundColor = .secondary
        for term in terms where !term.isEmpty {
            var searchRange = result.startIndex..<result.endIndex
            while let found = result[searchRange].range(
                of: term,
                options: [.caseInsensitive]
            ) {
                result[found].foregroundColor = Theme.primary
                result[found].backgroundColor = Theme.accent.opacity(0.45)
                result[found].font = font.bold()
                if found.upperBound >= result.endIndex { break }
                searchRange = found.upperBound..<result.endIndex
            }
        }
        return result
    }
}

/// 相对时间文案，例如“今天 10:24”“昨天”“周一”“6月26日”。
enum DateFormatting {
    static func relative(_ date: Date) -> String {
        let calendar = Calendar.current
        if calendar.isDateInToday(date) {
            return "今天 " + timeString(date)
        }
        if calendar.isDateInYesterday(date) {
            return "昨天 " + timeString(date)
        }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        if calendar.isDate(date, equalTo: Date(), toGranularity: .weekOfYear) {
            formatter.dateFormat = "EEEE"
        } else if calendar.isDate(date, equalTo: Date(), toGranularity: .year) {
            formatter.dateFormat = "M月d日"
        } else {
            formatter.dateFormat = "yyyy年M月d日"
        }
        return formatter.string(from: date)
    }

    static func timeString(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        return formatter.string(from: date)
    }
}

import AppKit
import SwiftUI

/// 橙黄主题。浅色 / 深色模式自动切换。
enum Theme {
    static func hex(_ v: UInt32, _ a: CGFloat = 1) -> NSColor {
        NSColor(srgbRed: CGFloat((v >> 16) & 0xff) / 255,
                green: CGFloat((v >> 8) & 0xff) / 255,
                blue: CGFloat(v & 0xff) / 255, alpha: a)
    }

    static func dyn(_ light: NSColor, _ dark: NSColor) -> NSColor {
        NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light
        }
    }

    static let nsAccent = hex(0xFFA91F)                                   // 主色：橙黄
    static let nsPaper  = dyn(hex(0xFFF8E7), hex(0x2B2419))               // 便利贴纸色
    static let nsInk    = dyn(hex(0x3B2A12), hex(0xF5EBDD))
    static let nsMuted  = dyn(hex(0x9A8668), hex(0x9C8E78))

    static let accent      = Color(nsColor: nsAccent)
    static let accentLight = Color(nsColor: hex(0xFFD166))
    static let deep    = Color(nsColor: dyn(hex(0xC26A00), hex(0xFFB84D))) // 深橙（文字）
    static let paper   = Color(nsColor: nsPaper)
    static let card    = Color(nsColor: dyn(hex(0xFFFFFF, 0.75), hex(0x352C1F)))
    static let field   = Color(nsColor: dyn(hex(0xFFFFFF, 0.9), hex(0x3A3122)))
    static let ink     = Color(nsColor: nsInk)
    static let muted   = Color(nsColor: nsMuted)
    static let overdue = Color(nsColor: dyn(hex(0xE5484D), hex(0xFF6B6B)))

    static let pop  = Animation.spring(response: 0.32, dampingFraction: 0.62)
    static let soft = Animation.spring(response: 0.35, dampingFraction: 0.85)
}

/// 日期格式
enum Fmt {
    private static let zh = Locale(identifier: "zh_CN")

    private static func f(_ pattern: String) -> DateFormatter {
        let df = DateFormatter()
        df.locale = zh
        df.dateFormat = pattern
        return df
    }

    static func today() -> String { f("M月d日 EEEE").string(from: Date()) }

    static func due(_ d: Date) -> String {
        let cal = Calendar.current
        let time = f("HH:mm").string(from: d)
        if cal.isDateInToday(d) { return "今天 " + time }
        if cal.isDateInTomorrow(d) { return "明天 " + time }
        if cal.isDateInYesterday(d) { return "昨天 " + time }
        if cal.isDate(d, equalTo: Date(), toGranularity: .year) {
            return f("M月d日 HH:mm").string(from: d)
        }
        return f("yyyy年M月d日 HH:mm").string(from: d)
    }

    /// 提醒快捷选项
    static func presets() -> [DuePreset] {
        let cal = Calendar.current
        let now = Date()
        func minute(_ d: Date) -> Date {
            cal.date(from: cal.dateComponents([.year, .month, .day, .hour, .minute], from: d)) ?? d
        }
        func at(days: Int, hour: Int) -> Date {
            let d = cal.date(byAdding: .day, value: days, to: now) ?? now
            return cal.date(bySettingHour: hour, minute: 0, second: 0, of: d) ?? d
        }
        var r = [
            DuePreset(title: "30分钟后", date: minute(now.addingTimeInterval(30 * 60))),
            DuePreset(title: "1小时后", date: minute(now.addingTimeInterval(60 * 60))),
        ]
        if cal.component(.hour, from: now) < 19 {
            r.append(DuePreset(title: "今晚8点", date: at(days: 0, hour: 20)))
        } else {
            r.append(DuePreset(title: "明晚8点", date: at(days: 1, hour: 20)))
        }
        r.append(DuePreset(title: "明早9点", date: at(days: 1, hour: 9)))
        return r
    }

    /// 默认提醒时间：下一个整点
    static func defaultDue() -> Date {
        let cal = Calendar.current
        let next = cal.date(byAdding: .hour, value: 1, to: Date()) ?? Date()
        let c = cal.dateComponents([.year, .month, .day, .hour], from: next)
        return cal.date(from: c) ?? next
    }
}

struct DuePreset: Identifiable {
    let title: String
    let date: Date
    var id: String { title }
}

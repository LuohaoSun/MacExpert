import Foundation

// 终端输出用的小工具：清理控制字符、显示宽度、相对时间、体积。

enum Fmt {
    /// 文件名和参数可能含控制字符/转义序列；打到终端前统一替换，避免终端注入。
    static func printable(_ s: String) -> String {
        var needsWork = false
        for u in s.unicodeScalars where isUnsafe(u) { needsWork = true; break }
        if !needsWork { return s }
        var out = String.UnicodeScalarView()
        for u in s.unicodeScalars { out.append(isUnsafe(u) ? "\u{FFFD}" : u) }
        return String(out)
    }

    static func isUnsafe(_ u: Unicode.Scalar) -> Bool {
        let v = u.value
        if v < 0x20 || v == 0x7F || (0x80...0x9F).contains(v) { return true }
        if (0x202A...0x202E).contains(v) || (0x2066...0x2069).contains(v) { return true }
        return v == 0x2028 || v == 0x2029 || v == 0x200E || v == 0x200F || v == 0x061C
    }

    // MARK: 显示宽度

    static func width(of scalar: Unicode.Scalar) -> Int {
        let v = scalar.value
        if v < 0x20 || (0x7F...0x9F).contains(v) { return 0 }
        switch scalar.properties.generalCategory {
        case .nonspacingMark, .enclosingMark, .format: return 0
        default: break
        }
        switch v {
        case 0x1100...0x115F, 0x2E80...0x303E, 0x3041...0x33FF, 0x3400...0x4DBF,
             0x4E00...0x9FFF, 0xA000...0xA4CF, 0xAC00...0xD7A3, 0xF900...0xFAFF,
             0xFE30...0xFE6F, 0xFF00...0xFF60, 0xFFE0...0xFFE6,
             0x1F300...0x1F64F, 0x1F900...0x1F9FF, 0x20000...0x3FFFD:
            return 2
        default:
            return 1
        }
    }

    static func width(of ch: Character) -> Int {
        var w = 0
        for u in ch.unicodeScalars { w = max(w, width(of: u)) }
        return w
    }

    static func width(of s: String) -> Int {
        var total = 0
        for ch in s { total += width(of: ch) }
        return total
    }

    /// 按显示宽度截断，超出时末尾补 …
    static func truncate(_ s: String, to maxWidth: Int) -> String {
        if maxWidth <= 0 { return "" }
        if width(of: s) <= maxWidth { return s }
        if maxWidth == 1 { return "…" }
        var out = ""
        var used = 0
        for ch in s {
            let w = width(of: ch)
            if used + w > maxWidth - 1 { break }
            out.append(ch)
            used += w
        }
        return out + "…"
    }

    static func pad(_ s: String, to w: Int) -> String {
        let cur = width(of: s)
        return cur >= w ? s : s + String(repeating: " ", count: w - cur)
    }

    // MARK: 相对时间与体积

    static func relativeTime(_ date: Date, now: Date) -> String {
        let delta = now.timeIntervalSince(date)
        if delta < 10 { return "刚刚" }
        if delta < 60 { return "\(Int(delta)) 秒前" }
        if delta < 3600 { return "\(Int(delta / 60)) 分钟前" }
        if delta < 86_400 { return "\(Int(delta / 3600)) 小时前" }
        if delta < 30 * 86_400 { return "\(Int(delta / 86_400)) 天前" }
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: date)
    }

    static func size(_ bytes: Int64) -> String {
        if bytes < 1000 { return "\(bytes) B" }
        let units = ["KB", "MB", "GB", "TB"]
        var value = Double(bytes) / 1000
        var idx = 0
        while value >= 1000, idx < units.count - 1 {
            value /= 1000
            idx += 1
        }
        let text = value < 10 ? String(format: "%.1f", value) : String(format: "%.0f", value)
        return "\(text) \(units[idx])"
    }

    static func displayPath(_ path: String, home: String) -> String {
        if !home.isEmpty, path == home { return "~" }
        if !home.isEmpty, path.hasPrefix(home + "/") { return "~" + path.dropFirst(home.count) }
        return path
    }
}

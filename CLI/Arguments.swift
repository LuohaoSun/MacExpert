import Foundation

// 命令行参数解析：纯函数，不碰剪贴板、文件系统或环境。
// 解析失败一律抛 CopyError.usage，调用方在动剪贴板之前就会退出（退出码 2）。

enum CopyError: Error, Equatable {
    /// 参数用法错误，退出码 2。
    case usage(String)
    /// 运行期失败（文件不存在、没有结果、用户取消……），退出码 1。
    case failure(String)

    var message: String {
        switch self {
        case .usage(let m), .failure(let m): return m
        }
    }
}

/// `-r` / `-i` 的范围：最近 N 个，或最近一段时间内的全部。
enum RecentRange: Equatable {
    case count(Int)
    case within(TimeInterval)

    static let maxCount = 1000
    static let maxSeconds: TimeInterval = 366 * 86_400

    private static let unitSeconds: [Character: Int] = ["s": 1, "m": 60, "h": 3600, "d": 86_400, "w": 604_800]

    private static func split(_ s: String) -> (digits: String, unit: Character?)? {
        let digits = s.prefix { $0.isASCII && $0.isNumber }
        guard !digits.isEmpty, digits.count <= 9 else { return nil }
        let rest = s.dropFirst(digits.count)
        if rest.isEmpty { return (String(digits), nil) }
        guard rest.count == 1, let unit = rest.first, unitSeconds[unit] != nil else { return nil }
        return (String(digits), unit)
    }

    /// 形如 `3`、`30s`、`5m`、`2h`、`1d`、`1w`；用来判断 `-r` 后面那个词是不是范围。
    static func looksLikeRange(_ s: String) -> Bool { split(s) != nil }

    static func parse(_ s: String) -> RecentRange? {
        guard let (digits, unit) = split(s), let n = Int(digits), n >= 1 else { return nil }
        if let unit = unit {
            let seconds = TimeInterval(n) * TimeInterval(unitSeconds[unit]!)
            return seconds <= maxSeconds ? .within(seconds) : nil
        }
        return n <= maxCount ? .count(n) : nil
    }
}

enum Command: Equatable {
    case help
    case version
    case clear
    case paste
    /// 从标准输入读文本；`hadArguments` 仅用于区分没带任何参数时的提示。
    case stdin(hadArguments: Bool)
    case files([String], asText: Bool)
    case recent(RecentRange?, asText: Bool)
    case interactive(RecentRange?, asText: Bool)
    case find(query: String, asText: Bool)
}

struct Invocation: Equatable {
    var command: Command
    /// `--folders` 的原始值（逗号分隔），未指定为 nil。
    var folders: String?
    var quiet: Bool
    var conceal: Bool
    var pasteAfterCopy: Bool
}

enum ArgumentParser {
    static let rangeHint = "-r 后面可以跟数量或时长，如 3、30s、5m、2h、1d；要复制名为 5 的文件请写 ./5 或 -- 5"

    static func parse(_ args: [String]) throws -> Invocation {
        var text = false, clear = false, paste = false
        var recent = false, interactive = false, find = false
        var quiet = false, conceal = false
        var help = false, version = false
        var range: RecentRange?
        var folders: String?
        var positional: [String] = []
        var literal = false

        func setRange(_ raw: String) throws {
            guard let r = RecentRange.parse(raw) else {
                throw CopyError.usage("无效的范围：\(Fmt.printable(raw))。\(rangeHint)")
            }
            if range != nil { throw CopyError.usage("-r 不能重复指定范围") }
            range = r
        }

        var i = 0
        while i < args.count {
            let a = args[i]
            i += 1
            if literal {
                positional.append(a == "-" ? "./-" : a)
                continue
            }
            if a == "--" { literal = true; continue }
            if a == "-" || !a.hasPrefix("-") { positional.append(a); continue }

            if a.hasPrefix("--") {
                let body = a.dropFirst(2)
                let name: String
                let value: String?
                if let eq = body.firstIndex(of: "=") {
                    name = String(body[body.startIndex..<eq])
                    value = String(body[body.index(after: eq)...])
                } else {
                    name = String(body)
                    value = nil
                }
                switch name {
                case "help" where value == nil: help = true
                case "version" where value == nil: version = true
                case "find":
                    find = true
                    if let value { positional.append(value) }
                case "interactive", "recent":
                    if name == "interactive" { interactive = true } else { recent = true }
                    if let v = value {
                        try setRange(v)
                    } else if i < args.count, RecentRange.looksLikeRange(args[i]) {
                        try setRange(args[i])
                        i += 1
                    }
                case "text", "clear", "paste", "quiet", "conceal":
                    if value != nil { throw CopyError.usage("--\(name) 不接受值") }
                    switch name {
                    case "text": text = true
                    case "clear": clear = true
                    case "paste": paste = true
                    case "quiet": quiet = true
                    default: conceal = true
                    }
                case "folders":
                    if folders != nil { throw CopyError.usage("--folders 不能重复指定") }
                    if let v = value {
                        folders = v
                    } else if i < args.count {
                        folders = args[i]
                        i += 1
                    } else {
                        throw CopyError.usage("--folders 需要一个值，例如 --folders downloads,desktop")
                    }
                default:
                    throw CopyError.usage("无效参数：\(Fmt.printable(a))")
                }
                continue
            }

            // 短选项，可合并：-ti、-ir 30m、-r5m
            let chars = Array(a.dropFirst())
            var k = 0
            while k < chars.count {
                let c = chars[k]
                k += 1
                switch c {
                case "t": text = true
                case "i":
                    interactive = true
                    if k == chars.count, i < args.count, RecentRange.looksLikeRange(args[i]) {
                        try setRange(args[i]); i += 1
                    }
                case "f": find = true
                case "q": quiet = true
                case "h": help = true
                case "V": version = true
                case "r":
                    recent = true
                    if k < chars.count {
                        var rest = String(chars[k...])
                        if rest.hasPrefix("=") { rest.removeFirst() }
                        try setRange(rest)
                        k = chars.count
                    } else if i < args.count, RecentRange.looksLikeRange(args[i]) {
                        try setRange(args[i])
                        i += 1
                    }
                default:
                    throw CopyError.usage("无效参数：-\(Fmt.printable(String(c)))")
                }
            }
        }

        func make(_ command: Command) -> Invocation {
            Invocation(command: command, folders: folders, quiet: quiet, conceal: conceal, pasteAfterCopy: paste)
        }

        if help { return make(.help) }
        if version { return make(.version) }

        if clear {
            if text || paste || recent || interactive || find || conceal || folders != nil || !positional.isEmpty {
                throw CopyError.usage("--clear 不能与其他操作同时使用")
            }
            return make(.clear)
        }
        if paste && text { throw CopyError.usage("--paste 只能用于文件引用") }
        if find {
            if recent || interactive { throw CopyError.usage("-f 不能与 -r、-i 同时使用") }
            let query = positional.joined(separator: " ").trimmingCharacters(in: .whitespacesAndNewlines)
            if query.isEmpty { throw CopyError.usage("-f 需要搜索关键词，例如 copy -f 报告") }
            return make(.find(query: query, asText: text))
        }
        if recent || interactive {
            if !positional.isEmpty {
                throw CopyError.usage("-r / -i 不接受文件参数。\(rangeHint)")
            }
            return make(interactive ? .interactive(range, asText: text) : .recent(range, asText: text))
        }
        if folders != nil { throw CopyError.usage("--folders 只能与 -r、-i 或 -f 一起使用") }

        if paste && positional.isEmpty { return make(.paste) }
        if paste && positional.contains("-") { throw CopyError.usage("--paste 不能和标准输入一起使用") }
        if positional.isEmpty { return make(.stdin(hadArguments: !args.isEmpty)) }
        if positional == ["-"] { return make(.stdin(hadArguments: true)) }
        if !text, positional.contains("-") {
            throw CopyError.usage("单独的 - 只能配合 -t 读取标准输入；复制名为 - 的文件请写 ./-")
        }
        return make(.files(positional, asText: text))
    }
}

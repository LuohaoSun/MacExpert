import Foundation

// 路径规整、可读性检查、默认文件夹解析。

enum PathProblem: Equatable {
    case notFound
    case brokenLink
    case denied
    case other(String)

    var text: String {
        switch self {
        case .notFound: return "不存在"
        case .brokenLink: return "是失效的符号链接"
        case .denied: return "没有读取权限"
        case .other(let m): return m
        }
    }
}

enum PathTools {
    /// 转成规整的绝对路径。不解析最后一级的符号链接（要复制的是链接本身）；
    /// 含 `..` 时按内核语义物理解析其父目录。
    static func absolute(_ path: String, cwd: String) -> String {
        let joined: String
        if path.hasPrefix("/") {
            joined = path
        } else if cwd.isEmpty || cwd == "/" {
            joined = "/" + path
        } else {
            joined = cwd + "/" + path
        }
        let comps = joined.split(separator: "/", omittingEmptySubsequences: true).map(String.init)
        if comps.contains("..") {
            if comps.last == ".." {
                if let real = realpathString(joined) { return real }
            } else if let last = comps.last, last != "." {
                let parent = "/" + comps.dropLast().joined(separator: "/")
                if let real = realpathString(parent) {
                    return real == "/" ? "/" + last : real + "/" + last
                }
            }
        }
        var out: [String] = []
        for c in comps {
            if c == "." { continue }
            if c == ".." {
                if !out.isEmpty { out.removeLast() }
                continue
            }
            out.append(c)
        }
        return "/" + out.joined(separator: "/")
    }

    static func realpathString(_ path: String) -> String? {
        guard let p = realpath(path, nil) else { return nil }
        defer { free(p) }
        return String(cString: p)
    }

    /// 返回 nil 表示可读。
    static func problem(for path: String) -> PathProblem? {
        if access(path, R_OK) == 0 { return nil }
        let err = errno
        switch err {
        case ENOENT, ENOTDIR:
            var st = stat()
            if lstat(path, &st) == 0, (st.st_mode & S_IFMT) == S_IFLNK { return .brokenLink }
            return .notFound
        case EACCES, EPERM:
            return .denied
        default:
            return .other(String(cString: strerror(err)))
        }
    }

    static func isDirectory(_ path: String) -> Bool {
        var st = stat()
        return stat(path, &st) == 0 && (st.st_mode & S_IFMT) == S_IFDIR
    }

    static func isRegularFile(_ path: String) -> Bool {
        var st = stat()
        return stat(path, &st) == 0 && (st.st_mode & S_IFMT) == S_IFREG
    }

    static func exists(atLstat path: String) -> Bool {
        var st = stat()
        return lstat(path, &st) == 0
    }
}

/// `--folders` 和 UserDefaults 里的文件夹名：关键字或路径。
struct FolderResolver {
    struct Resolved: Equatable {
        let path: String
        let isKeyword: Bool
    }

    static let defaultKeywords = ["downloads", "desktop", "documents"]
    private static let keywordDirs: [String: String] = [
        "downloads": "Downloads", "download": "Downloads",
        "desktop": "Desktop",
        "documents": "Documents", "document": "Documents", "docs": "Documents",
        "pictures": "Pictures", "movies": "Movies", "music": "Music",
        "home": "",
    ]

    let home: String
    let cwd: String

    /// 按逗号拆分、去空白、去空项。
    static func split(_ raw: String) -> [String] {
        raw.split(separator: ",", omittingEmptySubsequences: true)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }

    /// 无法识别返回 nil。`allowRelative` 控制 `./x`、`x/y` 这类相对路径是否可用（命令行可用，配置不可用）。
    func resolve(_ token: String, allowRelative: Bool) -> Resolved? {
        if let sub = Self.keywordDirs[token.lowercased()] {
            return Resolved(path: sub.isEmpty ? home : home + "/" + sub, isKeyword: true)
        }
        if token == "~" || token.hasPrefix("~/") {
            return Resolved(path: PathTools.absolute(home + token.dropFirst(), cwd: cwd), isKeyword: false)
        }
        if token.hasPrefix("/") {
            return Resolved(path: PathTools.absolute(token, cwd: cwd), isKeyword: false)
        }
        if allowRelative, token.hasPrefix(".") || token.contains("/") {
            return Resolved(path: PathTools.absolute(token, cwd: cwd), isKeyword: false)
        }
        return nil
    }
}

/// 默认范围配置的来源；生产实现读 UserDefaults，测试可以替换。
protocol SettingsProvider {
    func recentFolders() -> [String]?
}

struct UserDefaultsSettings: SettingsProvider {
    static let suiteName = "com.slh.macexpert"
    static let recentFoldersKey = "copy.recentFolders"

    var suite: String = UserDefaultsSettings.suiteName

    func recentFolders() -> [String]? {
        UserDefaults(suiteName: suite)?.stringArray(forKey: Self.recentFoldersKey)
    }
}

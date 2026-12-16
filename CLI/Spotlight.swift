import CoreServices
import Foundation

// Spotlight 搜索（-f）。直接用系统的 MDQuery API，不调用 mdfind 等外部命令。
// 查询只匹配文件名，默认范围是用户主目录。

protocol FileSearching {
    /// 返回原始候选路径；`scopes` 为 nil 表示主目录。过滤和排序由 SearchPostProcessor 统一处理。
    func search(query: String, scopes: [String]?) throws -> [String]
}

enum SpotlightQuery {
    static let maxTokens = 8
    static let maxTokenLength = 100

    static func tokens(_ text: String) -> [String] {
        text.split(whereSeparator: { $0.isWhitespace })
            .prefix(maxTokens)
            .map { String($0.prefix(maxTokenLength)) }
    }

    static func escape(_ token: String) -> String {
        var out = ""
        for ch in token {
            if ch == "\\" || ch == "\"" { out.append("\\") }
            out.append(ch)
        }
        return out
    }

    /// 每个关键词都必须出现在文件名里（不区分大小写、变音符号）。没有关键词返回 nil。
    static func build(_ text: String) -> String? {
        let parts = tokens(text).map { token -> String in
            let e = escape(token)
            return "(kMDItemFSName == \"*\(e)*\"cd || kMDItemDisplayName == \"*\(e)*\"cd)"
        }
        return parts.isEmpty ? nil : parts.joined(separator: " && ")
    }
}

struct SpotlightSearcher: FileSearching {
    static let maxFetch = 5000

    func search(query: String, scopes: [String]?) throws -> [String] {
        guard let expression = SpotlightQuery.build(query) else {
            throw CopyError.usage("-f 需要搜索关键词，例如 copy -f 报告")
        }
        guard let q = MDQueryCreate(kCFAllocatorDefault, expression as CFString, nil, nil) else {
            throw CopyError.failure("无法创建 Spotlight 查询")
        }
        let scopeList: [Any] = scopes ?? [kMDQueryScopeHome as Any]
        MDQuerySetSearchScope(q, scopeList as CFArray, 0)
        guard MDQueryExecute(q, CFOptionFlags(kMDQuerySynchronous.rawValue)) else {
            throw CopyError.failure("Spotlight 查询失败（索引可能被关闭）")
        }
        var paths: [String] = []
        let count = min(MDQueryGetResultCount(q), Self.maxFetch)
        for i in 0..<count {
            guard let raw = MDQueryGetResultAtIndex(q, i) else { continue }
            let item = Unmanaged<MDItem>.fromOpaque(raw).takeUnretainedValue()
            if let p = MDItemCopyAttribute(item, kMDItemPath) as? String { paths.append(p) }
        }
        return paths
    }
}

/// 把原始候选路径整理成可选列表：限定范围、剔除噪音、按时间排序。
enum SearchPostProcessor {
    static let maxResults = 50
    static let packageExtensions: Set<String> = ["app", "framework", "bundle", "plugin", "appex", "kext", "xpc"]

    static func isInside(_ path: String, scope: String) -> Bool {
        path == scope || path.hasPrefix(scope == "/" ? "/" : scope + "/")
    }

    /// 隐藏路径、~/Library、node_modules、应用包内部的文件不展示。
    static func isExcluded(_ path: String, home: String) -> Bool {
        var relative = path
        if path.hasPrefix(home + "/") {
            relative = String(path.dropFirst(home.count + 1))
            if relative == "Library" || relative.hasPrefix("Library/") { return true }
        }
        let comps = relative.split(separator: "/").map(String.init)
        for (idx, c) in comps.enumerated() {
            if c.hasPrefix(".") || c == "node_modules" { return true }
            if idx < comps.count - 1, packageExtensions.contains((c as NSString).pathExtension.lowercased()) { return true }
        }
        return false
    }

    static func process(paths: [String], home: String, scopes: [String]?, cwd: String) -> [FileEntry] {
        let scopeRoots = scopes ?? [home]
        var seen = Set<String>()
        var entries: [FileEntry] = []
        for raw in paths {
            guard raw.hasPrefix("/") else { continue }
            let path = PathTools.absolute(raw, cwd: cwd)
            guard seen.insert(path).inserted else { continue }
            guard scopeRoots.contains(where: { isInside(path, scope: $0) }) else { continue }
            if isExcluded(path, home: home) { continue }
            var st = stat()
            guard lstat(path, &st) == 0 else { continue }
            let isDir = (st.st_mode & S_IFMT) == S_IFDIR
            let date = Date(timeIntervalSince1970: TimeInterval(st.st_mtimespec.tv_sec) + TimeInterval(st.st_mtimespec.tv_nsec) / 1e9)
            entries.append(FileEntry(
                path: path,
                name: (path as NSString).lastPathComponent,
                date: date,
                isDirectory: isDir,
                size: isDir ? nil : Int64(st.st_size)
            ))
        }
        return Array(RecentScanner.sorted(entries).prefix(maxResults))
    }
}

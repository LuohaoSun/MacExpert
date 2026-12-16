import Foundation

// 最近文件：只扫描指定文件夹的第一层（不递归），按“最近添加或修改”排序。

struct FileEntry: Equatable {
    let path: String
    let name: String
    let date: Date
    let isDirectory: Bool
    let size: Int64?
}

struct ScanOutcome {
    var entries: [FileEntry] = []
    var warnings: [String] = []
}

enum RecentScanner {
    static let defaultInteractiveCount = 30
    static let maxResults = 200

    /// 浏览器没下完的临时文件；复制它们没有意义。
    static let partialExtensions: Set<String> = ["crdownload", "download", "part", "partial", "opdownload", "unconfirmed"]

    static func isIgnoredName(_ name: String) -> Bool {
        if name.hasPrefix(".") || name.hasPrefix("~$") { return true }
        let ext = (name as NSString).pathExtension.lowercased()
        return partialExtensions.contains(ext)
    }

    /// 最近“进入文件夹”或“被修改”的时刻，取较晚者。
    static func effectiveDate(added: Date?, created: Date?, modified: Date?) -> Date {
        max(added ?? created ?? .distantPast, modified ?? .distantPast)
    }

    static func scan(folders: [String], home: String, fm: FileManager = .default) -> ScanOutcome {
        var outcome = ScanOutcome()
        var seen = Set<String>()
        let keys: [URLResourceKey] = [
            .contentModificationDateKey, .creationDateKey, .addedToDirectoryDateKey,
            .isDirectoryKey, .isPackageKey, .isRegularFileKey, .fileSizeKey,
        ]
        for folder in folders {
            guard PathTools.isDirectory(folder) else { continue }
            let urls: [URL]
            do {
                urls = try fm.contentsOfDirectory(
                    at: URL(fileURLWithPath: folder, isDirectory: true),
                    includingPropertiesForKeys: keys,
                    options: [.skipsHiddenFiles]
                )
            } catch {
                let shown = Fmt.printable(Fmt.displayPath(folder, home: home))
                outcome.warnings.append("无法读取 \(shown)（权限不足？请在“系统设置 > 隐私与安全性 > 文件和文件夹”中允许终端访问）")
                continue
            }
            for url in urls {
                let name = url.lastPathComponent
                if isIgnoredName(name) { continue }
                guard let v = try? url.resourceValues(forKeys: Set(keys)) else { continue }
                let isPackage = v.isPackage ?? false
                let isDir = v.isDirectory ?? false
                // 普通文件和 .app 之类的包；纯文件夹的修改时间会被里面的变动刷新，不当作“最近文件”。
                guard (v.isRegularFile ?? false) || (isDir && isPackage) else { continue }
                let path = folder == "/" ? "/" + name : folder + "/" + name
                guard seen.insert(path).inserted else { continue }
                outcome.entries.append(FileEntry(
                    path: path,
                    name: name,
                    date: effectiveDate(added: v.addedToDirectoryDate, created: v.creationDate, modified: v.contentModificationDate),
                    isDirectory: isDir,
                    size: v.fileSize.map(Int64.init)
                ))
            }
        }
        return outcome
    }

    /// 新的在前；同一时刻按名称、路径稳定排序。
    static func sorted(_ entries: [FileEntry]) -> [FileEntry] {
        entries.sorted {
            if $0.date != $1.date { return $0.date > $1.date }
            if $0.name != $1.name { return $0.name < $1.name }
            return $0.path < $1.path
        }
    }

    static func select(_ entries: [FileEntry], range: RecentRange, now: Date) -> [FileEntry] {
        let ordered = sorted(entries)
        switch range {
        case .count(let n):
            return Array(ordered.prefix(n))
        case .within(let seconds):
            let cutoff = now.addingTimeInterval(-seconds)
            return Array(ordered.filter { $0.date >= cutoff }.prefix(maxResults))
        }
    }
}

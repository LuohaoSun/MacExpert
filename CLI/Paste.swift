import Foundation

// --paste：把剪贴板里的文件拷到目标目录，永不覆盖已有文件。
// 重名时按 Finder 习惯改名：name copy.ext、name copy 2.ext……

struct PasteOutcome {
    var copied: [(source: String, destination: String)] = []
    var failures: [String] = []
}

enum Paster {
    static let maxAttempts = 10_000

    static func candidateName(_ name: String, attempt: Int) -> String {
        if attempt <= 0 { return name }
        let ns = name as NSString
        let ext = ns.pathExtension
        let stem = ext.isEmpty ? name : ns.deletingPathExtension
        let suffix = attempt == 1 ? " copy" : " copy \(attempt)"
        return ext.isEmpty ? stem + suffix : stem + suffix + "." + ext
    }

    static func paste(sources: [String], into directory: String, fm: FileManager = .default) -> PasteOutcome {
        var outcome = PasteOutcome()
        for source in sources {
            let name = (source as NSString).lastPathComponent
            let shown = Fmt.printable(name)
            guard !name.isEmpty, name != "/", name != ".", name != ".." else {
                outcome.failures.append("\(shown)：无效的源路径")
                continue
            }
            guard PathTools.exists(atLstat: source) else {
                outcome.failures.append("\(shown)：原文件已不存在")
                continue
            }
            if PathTools.isDirectory(source), PathSafety.isInside(directory, folder: source) {
                outcome.failures.append("\(shown)：不能把文件夹拷进它自己里面")
                continue
            }
            var done = false
            for attempt in 0..<maxAttempts {
                let target = directory + "/" + candidateName(name, attempt: attempt)
                if PathTools.exists(atLstat: target) { continue }
                do {
                    try fm.copyItem(atPath: source, toPath: target)
                    outcome.copied.append((source, target))
                    done = true
                    break
                } catch let e as NSError where e.domain == NSCocoaErrorDomain && e.code == NSFileWriteFileExistsError {
                    continue  // 竞争条件下被别人抢先创建：换下一个名字，绝不覆盖
                } catch {
                    outcome.failures.append("\(shown)：\((error as NSError).localizedDescription)")
                    done = true
                    break
                }
            }
            if !done { outcome.failures.append("\(shown)：找不到可用的文件名") }
        }
        return outcome
    }
}

enum PathSafety {
    /// `path` 是否等于 `folder` 或位于其内部。
    static func isInside(_ path: String, folder: String) -> Bool {
        let a = PathTools.realpathString(path) ?? path
        let b = PathTools.realpathString(folder) ?? folder
        return a == b || a.hasPrefix(b == "/" ? "/" : b + "/")
    }
}

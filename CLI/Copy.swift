import AppKit

@main
struct CopyTool {
    static let help = """
    copy · MacExpert 终端文件拷贝

    copy 报告.pdf [图片.jpg ...]     拷贝文件引用，粘贴到访达或邮件
    copy -t 笔记.txt                 拷贝 UTF-8 文本内容（最多 32 MiB）
    pwd | copy                      拷贝标准输入中的文本
    copy -r [3|5m|1h]               最近添加或修改的文件，默认 1 个
    copy -i [数量或时长]             在终端多选最近文件，默认显示 30 个
    copy -f 关键词                   按文件名搜索主目录并选择（聚焦）
    copy 文件 --paste                同时将文件拷贝到当前目录
    copy --paste                    将剪贴板中的文件拷贝到当前目录
    copy --clear                    清空剪贴板

    --folders downloads,desktop     限定查找目录，支持 documents 或目录路径
    --text / --recent / --interactive / --find 对应 -t / -r / -i / -f
    -q, --quiet                     隐藏成功提示
    --conceal                       添加请勿记录标记，是否生效取决于剪贴板管理器
    -h, --help   -V, --version      帮助和版本

    方向键移动，空格多选，回车确认，Esc 取消。以短横线开头的文件名请放在 -- 后。
    """

    static func main() {
        do {
            let invocation = try ArgumentParser.parse(Array(CommandLine.arguments.dropFirst()))
            switch invocation.command {
            case .help: print(help); return
            case .version:
                let app = Bundle.main.executableURL?.resolvingSymlinksInPath()
                    .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
                let version = app.flatMap { Bundle(url: $0) }?.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
                print("MacExpert copy \(version ?? "1.5.0")")
                return
            default: break
            }
            #if COPY_TESTING
            guard let name = ProcessInfo.processInfo.environment["COPY_TEST_BOARD"], name.hasPrefix("MacExpert-Testing-") else { exit(3) }
            let board = NSPasteboard(name: .init(name))
            #else
            let board = NSPasteboard.general
            #endif
            try CopyTool(args: invocation, clipboard: Clipboard(pasteboard: board)).run()
        } catch let error as CopyError {
            FDOutput.write(fd: STDERR_FILENO, "copy: \(error.message)\n")
            if case .usage = error { exit(2) }
            exit(1)
        } catch {
            FDOutput.write(fd: STDERR_FILENO, "copy: \(error.localizedDescription)\n")
            exit(1)
        }
    }

    let args: Invocation
    let clipboard: Clipboard
    let cwd = FileManager.default.currentDirectoryPath
    let home = FileManager.default.homeDirectoryForCurrentUser.path

    func run() throws {
        switch args.command {
        case .version, .help: return
        case .clear: clipboard.clear()
        case .paste: try paste(clipboard.readFilePaths())
        case .stdin:
            if isatty(STDIN_FILENO) != 0 { print(Self.help); return }
            let text = try readInput()
            if text.isEmpty { clipboard.clear() }
            else { try clipboard.writeText(text, conceal: args.conceal) }
        case .files(let files, let text): try copy(files, asText: text)
        case .recent(let range, let text), .interactive(let range, let text):
            let interactive: Bool
            if case .interactive = args.command { interactive = true } else { interactive = false }
            let scan = RecentScanner.scan(folders: try folders(), home: home)
            for warning in scan.warnings { FDOutput.write(fd: STDERR_FILENO, warning + "\n") }
            let limit = range ?? .count(interactive ? RecentScanner.defaultInteractiveCount : 1)
            let entries = RecentScanner.select(scan.entries, range: limit, now: Date())
            let files = try interactive ? select(entries, title: "最近文件") : entries.map(\.path)
            try copy(files, asText: text)
        case .find(let query, let text):
            let scopes = try args.folders == nil ? nil : folders()
            let hits = try SpotlightSearcher().search(query: query, scopes: scopes)
            let entries = SearchPostProcessor.process(paths: hits, home: home, scopes: scopes, cwd: cwd)
            try copy(select(entries, title: "聚焦搜索"), asText: text)
        }
    }

    private func folders() throws -> [String] {
        let resolver = FolderResolver(home: home, cwd: cwd)
        let names = args.folders.map(FolderResolver.split) ?? UserDefaultsSettings().recentFolders() ?? FolderResolver.defaultKeywords
        guard !names.isEmpty else { throw CopyError.usage("请指定查找目录") }
        return try names.map { name in
            guard let dir = resolver.resolve(name, allowRelative: args.folders != nil),
                  dir.isKeyword || PathTools.isDirectory(dir.path) else {
                throw CopyError.usage("找不到目录 \(Fmt.printable(name))")
            }
            return dir.path
        }
    }

    private func select(_ entries: [FileEntry], title: String) throws -> [String] {
        guard !entries.isEmpty else { throw CopyError.failure("没有找到符合条件的文件") }
        let now = Date()
        let items = entries.map { entry in
            let path = Fmt.displayPath(entry.path, home: home)
            let age = Fmt.relativeTime(entry.date, now: now)
            return SelectionItem(title: Fmt.printable(path), detail: age + "  " + (entry.size.map(Fmt.size) ?? "文件夹"))
        }
        guard let indices = try TerminalSelector().select(items: items, title: title) else { throw CopyError.failure("已取消") }
        return indices.map { entries[$0].path }
    }

    private func readInput() throws -> String {
        guard isatty(STDIN_FILENO) == 0 else { throw CopyError.usage("请通过管道提供文本") }
        return try TextLoader.decode(TextLoader.readAll(fd: STDIN_FILENO), label: "标准输入")
    }

    private func copy(_ files: [String], asText: Bool) throws {
        guard !files.isEmpty else { throw CopyError.failure("没有找到符合条件的文件") }
        var text = ""
        var paths: [String] = []
        for file in files {
            guard !file.isEmpty else { throw CopyError.usage("文件名不能为空") }
            let path = PathTools.absolute(file, cwd: cwd)
            let label = Fmt.printable((file as NSString).lastPathComponent)
            if asText {
                let part = try file == "-" ? readInput() : TextLoader.readFile(path, label: label)
                if !text.isEmpty && !text.hasSuffix("\n") { text += "\n" }
                guard text.utf8.count + part.utf8.count <= TextLoader.maxBytes else { throw CopyError.failure("文本合计超过 32 MiB") }
                text += part
            } else {
                if let problem = PathTools.problem(for: path) { throw CopyError.failure("\(label) \(problem.text)") }
                paths.append(path)
            }
        }
        if asText { try clipboard.writeText(text, conceal: args.conceal) }
        else {
            try clipboard.writeFiles(paths: paths, conceal: args.conceal)
            if args.pasteAfterCopy { try paste(paths) }
        }
        if !args.quiet && isatty(STDERR_FILENO) != 0 {
            FDOutput.write(fd: STDERR_FILENO, asText ? "已拷贝文本\n" : "已拷贝 \(files.count) 项\n")
        }
    }

    private func paste(_ paths: [String]) throws {
        guard !paths.isEmpty else { throw CopyError.failure("剪贴板中没有文件") }
        let outcome = Paster.paste(sources: paths, into: cwd)
        if !outcome.failures.isEmpty { throw CopyError.failure(outcome.failures.joined(separator: "\n")) }
    }
}

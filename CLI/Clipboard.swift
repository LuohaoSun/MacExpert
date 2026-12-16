import AppKit
import Foundation

// 剪贴板读写。生产环境用通用剪贴板；测试构建（-D COPY_TESTING）只允许命名剪贴板。

final class Clipboard {
    /// nspasteboard.org 约定：剪贴板管理器看到它就不会记录这条内容。
    static let concealedType = NSPasteboard.PasteboardType("org.nspasteboard.ConcealedType")

    let pasteboard: NSPasteboard

    init(pasteboard: NSPasteboard) {
        #if COPY_TESTING
        precondition(pasteboard.name != .general, "测试构建禁止访问通用剪贴板")
        #endif
        self.pasteboard = pasteboard
    }

    /// 每个文件一个 NSPasteboardItem：fileURL（Finder 粘贴文件）+ 文件名 string（文本框粘贴文件名）。
    static func makeItem(path: String, conceal: Bool) -> NSPasteboardItem {
        let url = URL(fileURLWithPath: path)
        let item = NSPasteboardItem()
        item.setString(url.absoluteString, forType: .fileURL)
        item.setString(url.lastPathComponent, forType: .string)
        if conceal { item.setString("", forType: concealedType) }
        return item
    }

    func writeFiles(paths: [String], conceal: Bool = false) throws {
        let items = paths.map { Clipboard.makeItem(path: $0, conceal: conceal) }
        pasteboard.clearContents()
        guard pasteboard.writeObjects(items) else {
            throw CopyError.failure("写入剪贴板失败")
        }
    }

    func writeText(_ text: String, conceal: Bool = false) throws {
        let item = NSPasteboardItem()
        item.setString(text, forType: .string)
        if conceal { item.setString("", forType: Clipboard.concealedType) }
        pasteboard.clearContents()
        guard pasteboard.writeObjects([item]) else {
            throw CopyError.failure("写入剪贴板失败")
        }
    }

    func clear() {
        pasteboard.clearContents()
    }

    /// 剪贴板里的文件路径（只认 file URL）。
    func readFilePaths() -> [String] {
        let objects = pasteboard.readObjects(
            forClasses: [NSURL.self],
            options: [.urlReadingFileURLsOnly: true]
        ) as? [URL] ?? []
        var seen = Set<String>()
        var out: [String] = []
        for url in objects {
            let path = url.standardizedFileURL.path
            if !path.isEmpty, seen.insert(path).inserted { out.append(path) }
        }
        return out
    }
}

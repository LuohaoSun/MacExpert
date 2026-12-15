import AppKit
import FinderSync

final class FinderSync: FIFinderSync {
    private let controller = FIFinderSyncController.default()

    override init() {
        super.init()
        updateVolumes(nil)
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didMountNotification, NSWorkspace.didUnmountNotification,
                     NSWorkspace.didRenameVolumeNotification] {
            center.addObserver(self, selector: #selector(updateVolumes(_:)), name: name, object: nil)
        }
    }

    @objc private func updateVolumes(_ notification: Notification?) {
        // 只登记卷根目录。Finder 负责子目录匹配，无需枚举文件或订阅徽标更新。
        let volumes = FileManager.default.mountedVolumeURLs(
            includingResourceValuesForKeys: nil, options: .skipHiddenVolumes
        ) ?? []
        controller.directoryURLs = Set(volumes + [URL(fileURLWithPath: "/", isDirectory: true)])
    }

    override func menu(for menuKind: FIMenuKind) -> NSMenu? {
        guard directory(for: menuKind) != nil else { return nil }
        let action = menuKind == .contextualMenuForItems
            ? #selector(openSelectedFolder) : #selector(openCurrentFolder)
        let menu = NSMenu()
        let item = menu.addItem(withTitle: "在终端中打开此路径", action: action, keyEquivalent: "")
        item.target = self
        item.image = NSImage(systemSymbolName: "terminal", accessibilityDescription: nil)
        return menu
    }

    private func directory(for kind: FIMenuKind) -> URL? {
        TerminalDirectory.resolve(
            for: kind,
            selected: kind == .contextualMenuForItems ? controller.selectedItemURLs() : nil,
            target: kind == .contextualMenuForContainer ? controller.targetedURL() : nil
        )
    }

    @objc private func openSelectedFolder() { openTerminal(for: .contextualMenuForItems) }
    @objc private func openCurrentFolder() { openTerminal(for: .contextualMenuForContainer) }

    private func openTerminal(for kind: FIMenuKind) {
        // 沙盒外的目录可能只有元数据访问权，直接传给其他 App 会被系统拒绝。
        // 显式指定当前扩展的宿主，避免链接交给其他同名应用。
        let host = Bundle.main.bundleURL.deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        guard let folder = directory(for: kind),
              let extensionID = Bundle.main.bundleIdentifier,
              let request = TerminalDirectory.request(for: folder, extensionID: extensionID)
        else {
            NSSound.beep()
            return
        }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = false
        configuration.allowsRunningApplicationSubstitution = false
        configuration.addsToRecentItems = false
        NSWorkspace.shared.open([request], withApplicationAt: host, configuration: configuration) { _, error in
            if error != nil { DispatchQueue.main.async { NSSound.beep() } }
        }
    }
}

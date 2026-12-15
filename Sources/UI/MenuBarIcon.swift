import AppKit
import Combine

/// 独立于网速和 CPU/GPU 状态项。只在拉开菜单时查询当前编辑状态。
@MainActor
final class MenuBarIcon: NSObject, NSMenuItemValidation {
    private let app: AppState
    private let mapping: KeyMappingFeature
    private let translation: TranslationFeature
    private var item: NSStatusItem?
    private var visibility: AnyCancellable?

    init(app: AppState = .shared, mapping: KeyMappingFeature = .shared, translation: TranslationFeature = .shared) {
        self.app = app
        self.mapping = mapping
        self.translation = translation
        super.init()
    }

    func install() {
        guard !RuntimeFlags.isRenderingPreview else { return }
        visibility = app.$showMenuBarIcon.removeDuplicates().sink { [weak self] visible in
            self?.setVisible(visible)
        }
    }

    private func setVisible(_ visible: Bool) {
        guard visible else {
            if let item { NSStatusBar.system.removeStatusItem(item) }
            item = nil
            return
        }
        guard item == nil else { return }
        let icon = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        icon.button?.image = NSImage(systemSymbolName: "command", accessibilityDescription: "MacExpert")
        icon.button?.toolTip = "MacExpert"
        icon.menu = makeMenu()
        item = icon
    }

    func makeMenu() -> NSMenu {
        let menu = NSMenu()
        menu.addItem(withTitle: "打开面板", action: #selector(openPanel), keyEquivalent: "").target = self
        menu.addItem(withTitle: "保存", action: #selector(save), keyEquivalent: "").target = self
        return menu
    }

    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        menuItem.action != #selector(save) || canSave
    }

    var canSave: Bool {
        switch app.section {
        case .feature(.keyMapping): return mapping.editorContext?.model.canSave == true
        case .feature(.translate): return translation.hasUnsavedChanges
        default: return false
        }
    }

    @objc private func openPanel() {
        MainWindowController.shared.show()
    }

    @objc func save() {
        guard canSave, !RuntimeFlags.isRenderingPreview else { return }
        switch app.section {
        case .feature(.keyMapping):
            mapping.editorContext?.save()
        case .feature(.translate):
            if !translation.saveDraft() { openPanel() }
        default: break
        }
    }
}

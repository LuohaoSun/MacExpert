import AppKit
import Combine

/// AppKit 可能先结束菜单跟踪，再将同一次按下转发给状态栏按钮。
struct MenuClickState {
    enum Action { case open, close, ignore }
    private var tracking = false
    private var closedAt: TimeInterval?

    mutating func press(at timestamp: TimeInterval?) -> Action {
        if let timestamp, let closedAt, timestamp <= closedAt { return .ignore }
        if tracking { return .close }
        tracking = true
        return .open
    }

    mutating func didClose(at timestamp: TimeInterval) {
        tracking = false
        closedAt = timestamp
    }
}

/// 独立于网速和 CPU/GPU 状态项，复用主窗口的应用菜单操作。
@MainActor
final class MenuBarIcon: NSObject {
    private var item: NSStatusItem?
    private var menu: NSMenu?
    private var clicks = MenuClickState()
    private var visibility: AnyCancellable?

    func install(target: MenuBarActions) {
        guard !RuntimeFlags.isRenderingPreview else { return }
        visibility = AppState.shared.$showMenuBarIcon.removeDuplicates().sink { [weak self, weak target] visible in
            guard let target else { return }
            self?.setVisible(visible, target: target)
        }
    }

    private func setVisible(_ visible: Bool, target: MenuBarActions) {
        guard visible else {
            menu?.cancelTrackingWithoutAnimation()
            menu = nil
            if let item { NSStatusBar.system.removeStatusItem(item) }
            item = nil
            return
        }
        guard item == nil else { return }
        let icon = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        icon.button?.image = NSImage(systemSymbolName: "command", accessibilityDescription: "MacExpert")
        icon.button?.toolTip = "MacExpert"
        // 不同时设置 icon.menu，否则系统会在按钮动作之外自动弹出一次。
        menu = Self.makeMenu(target: target)
        icon.button?.target = self
        icon.button?.action = #selector(toggleMenu(_:))
        icon.button?.sendAction(on: [.leftMouseDown, .rightMouseDown])
        item = icon
    }

    @objc private func toggleMenu(_ button: NSStatusBarButton) {
        guard button === item?.button, let menu else { return }
        let event = NSApp.currentEvent
        let mouseDown = event?.type == .leftMouseDown || event?.type == .rightMouseDown
        switch clicks.press(at: mouseDown ? event?.timestamp : nil) {
        case .ignore: return
        case .close:
            menu.cancelTrackingWithoutAnimation()
        case .open:
            // 状态栏按钮会随壁纸改变明暗。每次展开时单独刷新菜单，保留按钮的自适应外观。
            menu.appearance = NSApp.effectiveAppearance
            button.highlight(true)
            // popUp 在菜单项被选中、Esc 或点击外部结束跟踪后返回。
            defer {
                clicks.didClose(at: ProcessInfo.processInfo.systemUptime)
                button.highlight(false)
            }
            let bottom = button.isFlipped ? button.bounds.maxY : button.bounds.minY
            menu.popUp(positioning: nil, at: NSPoint(x: button.bounds.minX, y: bottom), in: button)
        }
    }

    static func makeMenu(target: MenuBarActions) -> NSMenu {
        let menu = NSMenu(title: "MacExpert")
        func add(_ title: String, _ symbol: String, _ action: Selector, key: String = "") {
            let entry = menu.addItem(withTitle: title, action: action, keyEquivalent: key)
            entry.target = target
            entry.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
        }
        add("打开 MacExpert", "macwindow", #selector(MenuBarActions.showMainWindow(_:)), key: "0")
        add("设置…", "gearshape", #selector(MenuBarActions.openSettings(_:)), key: ",")
        menu.addItem(.separator())
        add("检查更新…", "arrow.triangle.2.circlepath", #selector(MenuBarActions.checkForUpdates(_:)))
        menu.addItem(.separator())
        add("退出 MacExpert", "power", #selector(MenuBarActions.quitApp(_:)), key: "q")
        return menu
    }
}

@objc protocol MenuBarActions: AnyObject {
    func showMainWindow(_ sender: Any?)
    func openSettings(_ sender: Any?)
    func checkForUpdates(_ sender: Any?)
    func quitApp(_ sender: Any?)
}

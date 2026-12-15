import AppKit
import Carbon
import SwiftUI

enum MainWindowLaunch {
    /// 普通启动时展示主窗口。登录项、服务、隐藏启动和 URL 请求保持后台运行。
    static func shouldPresent(isDefault: Bool, isHidden: Bool, event: NSAppleEventDescriptor?) -> Bool {
        guard isDefault, !isHidden else { return false }
        guard let event else { return true }
        guard event.eventID == kAEOpenApplication else { return false }
        let source = event.paramDescriptor(forKeyword: AEKeyword(keyAEPropData))?.enumCodeValue
        return source != keyAELaunchedAsLogInItem && source != keyAELaunchedAsServiceItem
            && event.paramDescriptor(forKeyword: AEKeyword(keyAELaunchedAsLogInItem)) == nil
            && event.paramDescriptor(forKeyword: AEKeyword(keyAELaunchedAsServiceItem)) == nil
    }
}

/// 主窗口入口。窗口本体是 SwiftUI Window scene（窗口 chrome 全交给系统），
/// 这里只负责拿到 `openWindow` 动作并把窗口叫出来。
@MainActor
final class MainWindowController {

    static let shared = MainWindowController()

    private var openWindowAction: OpenWindowAction?
    private var pendingScenePresentation = false
    private var pendingActivate = true

    func register(_ action: OpenWindowAction) {
        openWindowAction = action
        guard pendingScenePresentation else { return }
        pendingScenePresentation = false
        let activate = pendingActivate
        DispatchQueue.main.async { [weak self] in
            self?.show(activate: activate)
        }
    }

    func show() {
        show(activate: true)
    }

    func show(activate: Bool) {
        guard let openWindowAction else {
            pendingScenePresentation = true
            pendingActivate = activate
            return
        }
        if !RuntimeFlags.suppressWindowActivation {
            WindowActivation.prepare(activate: activate)
        }
        DispatchQueue.main.async {
            openWindowAction(id: "main")
        }
    }
}

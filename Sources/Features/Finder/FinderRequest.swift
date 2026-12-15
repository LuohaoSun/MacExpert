import AppKit
import Carbon

enum FinderRequest {
    /// URL scheme 也能从浏览器调用。只接受当前应用内嵌扩展发来的单个请求。
    static func directory(for urls: [URL], event: NSAppleEventDescriptor?, host: Bundle = .main) -> URL? {
        guard urls.count == 1, let appID = host.bundleIdentifier,
              let plugins = host.builtInPlugInsURL,
              let tokenData = event?.attributeDescriptor(forKeyword: AEKeyword(keySenderAuditTokenAttr))?.data,
              tokenData.count == MemoryLayout<audit_token_t>.size else { return nil }

        var token = tokenData.withUnsafeBytes { $0.loadUnaligned(as: audit_token_t.self) }
        var buffer = [CChar](repeating: 0, count: Int(MAXPATHLEN) * 4)
        guard proc_pidpath_audittoken(&token, &buffer, UInt32(buffer.count)) > 0 else { return nil }
        let expected = plugins.appendingPathComponent("MacExpertFinder.appex/Contents/MacOS/MacExpertFinder")
        guard String(cString: buffer) == expected.resolvingSymlinksInPath().path else { return nil }
        return TerminalDirectory.fromRequest(urls[0], extensionID: appID + ".finder")
    }

    static func open(_ urls: [URL]) {
        guard !RuntimeFlags.isRenderingPreview,
              let folder = directory(for: urls, event: NSAppleEventManager.shared().currentAppleEvent) else { return }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.addsToRecentItems = false
        configuration.allowsRunningApplicationSubstitution = false
        let terminal = URL(fileURLWithPath: "/System/Applications/Utilities/Terminal.app", isDirectory: true)
        NSWorkspace.shared.open([folder], withApplicationAt: terminal, configuration: configuration) { _, error in
            if error != nil { DispatchQueue.main.async { NSSound.beep() } }
        }
    }
}

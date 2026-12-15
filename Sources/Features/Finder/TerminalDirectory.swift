import FinderSync

/// 扩展与宿主共用目录校验，路径始终作为数据传递。
enum TerminalDirectory {
    // Finder 在空白处右键时可能仍有选中项，此时只使用窗口对应的目录。
    static func resolve(for kind: FIMenuKind, selected: [URL]?, target: URL?) -> URL? {
        let url: URL
        switch kind {
        case .contextualMenuForItems:
            guard let selected, selected.count == 1 else { return nil }
            url = selected[0]
        case .contextualMenuForContainer:
            guard let target else { return nil }
            url = target
        default:
            return nil
        }

        guard url.isFileURL, url.host == nil || url.host == "" || url.host == "localhost" else { return nil }
        return validated(path: url.path)
    }

    // 终端也能打开可执行文件。每次用新 URL 查目录属性，避免复用菜单创建时的缓存。
    private static func validated(path: String) -> URL? {
        guard path.hasPrefix("/"), !path.utf8.contains(0) else { return nil }
        let directory = URL(fileURLWithPath: path, isDirectory: true)
        guard let values = try? directory.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey]),
              values.isDirectory == true, values.isPackage == false else { return nil }
        return directory
    }

    static func request(for directory: URL, extensionID: String) -> URL? {
        var components = URLComponents()
        components.scheme = extensionID
        components.host = "terminal"
        components.queryItems = [URLQueryItem(name: "folder", value: directory.path)]
        return components.url
    }

    static func fromRequest(_ url: URL, extensionID: String) -> URL? {
        guard let parts = URLComponents(url: url, resolvingAgainstBaseURL: false),
              parts.scheme == extensionID, parts.host == "terminal", parts.path.isEmpty,
              parts.user == nil, parts.password == nil, parts.port == nil, parts.fragment == nil,
              let fields = parts.queryItems, fields.count == 1, fields[0].name == "folder",
              let path = fields[0].value else { return nil }
        return validated(path: path)
    }
}

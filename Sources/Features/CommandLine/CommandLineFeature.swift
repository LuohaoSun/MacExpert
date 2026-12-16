import Combine
import Darwin
import Foundation

/// 只管理指向本应用的链接，不接管用户已有的文件或其他工具。
struct CopyInstallation {
    enum State: String {
        case available = "未安装"
        case installed = "已安装"
        case occupied = "同名冲突"
        case unavailable = "不可用"
    }

    let executable: URL
    let link: URL
    private let fm = FileManager.default

    init(app: URL = Bundle.main.bundleURL, home: URL = FileManager.default.homeDirectoryForCurrentUser) {
        executable = app.appendingPathComponent("Contents/Helpers/copy")
        link = home.appendingPathComponent(".local/bin/copy")
    }

    var state: State {
        if let destination = try? fm.destinationOfSymbolicLink(atPath: link.path) {
            guard destination == executable.path else { return .occupied }
            return fm.isExecutableFile(atPath: executable.path) ? .installed : .unavailable
        }
        if fm.fileExists(atPath: link.path) { return .occupied }
        return fm.isExecutableFile(atPath: executable.path) ? .available : .unavailable
    }

    func setInstalled(_ installed: Bool) throws {
        guard !RuntimeFlags.isRenderingPreview else { return }
        if installed {
            if state == .installed { return }
            guard state == .available else { throw CocoaError(.fileWriteFileExists) }
            try fm.createDirectory(at: link.deletingLastPathComponent(), withIntermediateDirectories: true)
            try fm.createSymbolicLink(atPath: link.path, withDestinationPath: executable.path)
        } else {
            guard try fm.destinationOfSymbolicLink(atPath: link.path) == executable.path else {
                throw CocoaError(.fileWriteNoPermission)
            }
            // 仅移除链接，避免目录被递归删除。
            guard unlink(link.path) == 0 else {
                throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
            }
        }
    }
}

final class CommandLineFeature: ObservableObject, FeatureModule {
    static let shared = CommandLineFeature()
    let feature: Feature = .commandLine
    static let folderKey = "copy.recentFolders"
    static let folders = ["downloads", "desktop", "documents"]
    private let defaults: UserDefaults
    private let installation: CopyInstallation
    @Published private(set) var state: CopyInstallation.State = .available
    @Published private(set) var folders: Set<String>
    @Published private(set) var error: String?
    @Published var showSetup = false
    @Published var confirmRemoval = false

    init(defaults: UserDefaults = .standard, installation: CopyInstallation = CopyInstallation()) {
        self.defaults = defaults
        self.installation = installation
        let stored = Set(defaults.stringArray(forKey: Self.folderKey) ?? []).intersection(Self.folders)
        folders = stored.isEmpty ? Set(Self.folders) : stored
    }

    func install() {} // 仅在用户点击安装时创建链接。
    func onOpened() { refresh() }
    func onActivated() { refresh() }

    func refresh() {
        guard !RuntimeFlags.isRenderingPreview else { return }
        state = installation.state
    }

    func setInstalled(_ install: Bool) {
        guard !RuntimeFlags.isRenderingPreview else { return }
        error = nil
        defer { refresh() }
        if install && (Bundle.main.bundleURL.path.hasPrefix("/Volumes/") || Bundle.main.bundleURL.path.contains("/AppTranslocation/")) {
            error = "请先将 MacExpert 移到「应用程序」，再打开应用安装命令。"
            return
        }
        do { try installation.setInstalled(install) }
        catch { self.error = error.localizedDescription }
    }

    func select(_ folder: String, _ selected: Bool) {
        guard !RuntimeFlags.isRenderingPreview, Self.folders.contains(folder) else { return }
        if selected { folders.insert(folder) }
        else if folders.count > 1 { folders.remove(folder) }
        defaults.set(Self.folders.filter(folders.contains), forKey: Self.folderKey)
    }
}

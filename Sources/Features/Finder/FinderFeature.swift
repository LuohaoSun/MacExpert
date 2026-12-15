import Combine
import FinderSync

/// 扩展开关由系统管理。只在打开本页或从系统设置返回时查询。
final class FinderFeature: ObservableObject, FeatureModule {
    static let shared = FinderFeature()
    let feature: Feature = .finder
    @Published private(set) var enabled = false

    private init() {}

    func install() {}
    func onOpened() { refresh() }
    func onActivated() { refresh() }

    func refresh() {
        guard !RuntimeFlags.isRenderingPreview else { return }
        enabled = FIFinderSyncController.isExtensionEnabled
    }

    func openExtensionSettings() {
        guard !RuntimeFlags.isRenderingPreview else { return }
        FIFinderSyncController.showExtensionManagementInterface()
    }
}

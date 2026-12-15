import SwiftUI

struct FinderView: View {
    @ObservedObject private var finder = FinderFeature.shared

    var body: some View {
        PageScaffold {
            extensionCard
            CardSurface {
                VStack(alignment: .leading, spacing: 14) {
                    Label("在终端中打开此路径", systemImage: "terminal")
                        .font(.headline)
                    location("folder", "右键单个文件夹", "终端会进入你选中的文件夹。")
                    Divider()
                    location("macwindow", "右键窗口空白处", "终端会进入当前 Finder 窗口显示的目录。")
                    Divider()
                    Text("右键文件、应用包或多个项目时，菜单会隐藏。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            CardSurface {
                VStack(alignment: .leading, spacing: 8) {
                    Label("权限与隐私", systemImage: "hand.raised").font(.headline)
                    Text("点击菜单项后，MacExpert 会将目录交给系统终端打开。此功能无需辅助功能权限，MacExpert 不保存路径。")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private var extensionCard: some View {
        CardSurface {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 8) {
                    Text("访达扩展").font(.headline)
                    Badge(text: finder.enabled ? "已启用" : "未启用",
                          color: finder.enabled ? Theme.green : .orange)
                    Spacer()
                    Button("重新检查", action: finder.refresh)
                }
                if finder.enabled {
                    Text("在 Finder 中右键单击，选择「在终端中打开此路径」。")
                    Button("管理扩展…", action: finder.openExtensionSettings)
                } else {
                    Text("打开系统设置，在「通用」→「登录项与扩展」中找到 MacExpert，开启访达扩展。")
                        .fixedSize(horizontal: false, vertical: true)
                    Button("打开系统设置…", action: finder.openExtensionSettings)
                        .buttonStyle(.borderedProminent)
                }
            }
        }
    }

    private func location(_ icon: String, _ title: String, _ detail: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.title2)
                .foregroundStyle(Theme.accent)
                .frame(width: 28)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                Text(detail).font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}

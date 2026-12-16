import SwiftUI

struct CommandLineView: View {
    @ObservedObject private var tools = CommandLineFeature.shared

    var body: some View {
        PageScaffold {
            installCard
            examples
            CardSurface {
                VStack(alignment: .leading, spacing: 12) {
                    Label("最近文件", systemImage: "clock").font(.headline)
                    Text("选择 copy -r 和 copy -i 查找文件的位置。至少保留一个文件夹。")
                        .font(.callout).foregroundStyle(.secondary)
                    HStack(spacing: 24) {
                        folder("downloads", "下载")
                        folder("desktop", "桌面")
                        folder("documents", "文稿")
                    }
                    Text("仅在执行命令时访问文件。首次使用时，macOS 可能会请求终端的文件访问权限。")
                        .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .onAppear { tools.refresh() }
        .alert("卸载 copy 命令？", isPresented: $tools.confirmRemoval) {
            Button("取消", role: .cancel) {}
            Button("卸载", role: .destructive) { tools.setInstalled(false) }
        } message: { Text("只移除 ~/.local/bin/copy 链接，保留应用和搜索范围设置。") }
    }

    private func folder(_ id: String, _ name: String) -> some View {
        Toggle(name, isOn: Binding(get: { tools.folders.contains(id) }, set: { tools.select(id, $0) }))
            .toggleStyle(.checkbox)
            .disabled(tools.folders == [id])
    }

    private var installCard: some View {
        CardSurface {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 10) {
                    Image(systemName: "terminal.fill").font(.title2).foregroundStyle(Theme.accent)
                    Text("copy").font(.system(.title3, design: .monospaced).weight(.semibold))
                    Badge(text: tools.state.rawValue, color: tools.state == .installed ? Theme.green : .orange)
                    Spacer()
                    switch tools.state {
                    case .installed: Button("卸载…") { tools.confirmRemoval = true }
                    case .available: Button("安装命令") { tools.setInstalled(true) }.buttonStyle(.borderedProminent)
                    case .occupied, .unavailable: Button("重新检查", action: tools.refresh)
                    }
                }
                Text("在终端拷贝文件，直接粘贴到访达、邮件或聊天窗口。退出 MacExpert 后仍可使用。")
                    .font(.callout).fixedSize(horizontal: false, vertical: true)
                Text("~/.local/bin/copy   ·   v\(AppState.shared.version)")
                    .font(.system(.caption, design: .monospaced)).foregroundStyle(.secondary).textSelection(.enabled)
                if tools.state == .occupied {
                    Text("安装位置已有其他文件或链接。请先检查同名命令，MacExpert 不会覆盖它。")
                        .font(.callout).foregroundStyle(.orange)
                } else if tools.state == .unavailable {
                    Text("应用内缺少可执行的 copy 工具，请重新安装 MacExpert。")
                        .font(.callout).foregroundStyle(.orange)
                }
                if let error = tools.error { Text(error).foregroundStyle(.red).font(.callout) }
                DisclosureGroup("终端设置与补全", isExpanded: $tools.showSetup) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("安装后新开终端，运行 type -a copy 检查是否有同名函数或别名。若找不到命令，可在 ~/.zshrc 中加入下行。")
                        Text("export PATH=\"$HOME/.local/bin:$PATH\"").monospaced().textSelection(.enabled)
                        Text("使用 zsh 时，在 compinit 之前加入下行即可启用参数补全。")
                        Text("fpath=(\"/Applications/MacExpert.app/Contents/Resources/zsh\" $fpath)").monospaced().textSelection(.enabled)
                    }.font(.callout).fixedSize(horizontal: false, vertical: true).padding(.top, 6)
                }.font(.callout)
            }
        }
    }

    private var examples: some View {
        CardSurface {
            VStack(alignment: .leading, spacing: 12) {
                Label("常用命令", systemImage: "chevron.left.forwardslash.chevron.right").font(.headline)
                Grid(alignment: .leading, horizontalSpacing: 28, verticalSpacing: 10) {
                    example("copy 报告.pdf", "拷贝文件，粘贴为附件")
                    example("copy *.jpg", "一次拷贝多张图片")
                    example("copy -t 笔记.txt", "只拷贝文件中的文字")
                    example("copy -r 3", "拷贝最近修改的三个文件")
                    example("copy -i", "从最近文件中选择")
                    example("copy -f 发票", "用聚焦搜索并选择文件")
                }
                Divider()
                Text("运行 copy --help 查看完整用法。每次拷贝都会替换系统剪贴板的内容。")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private func example(_ command: String, _ detail: String) -> some View {
        GridRow {
            Text(command).font(.system(.callout, design: .monospaced)).textSelection(.enabled)
            Text(detail).font(.callout).foregroundStyle(.secondary)
        }
    }
}

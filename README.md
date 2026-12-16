# MacExpert

一组 macOS 效率工具。关掉主窗口后继续在后台运行，不占 Dock。

当前版本 **1.5.0** · [下载](https://github.com/LuohaoSun/MacExpert/releases/latest) · [发布说明](Docs/RELEASE_NOTES-1.5.0.md)

## 剪贴板敲入

复制，切到目标窗口，按 `⌃⌘V`。文字逐字落下，像真的在键盘上敲。远程桌面、虚拟机，以及禁用粘贴的地方同样可用。

<img src="Docs/images/clipboard-typing.png" width="860" alt="剪贴板敲入">

`⌃⌘↩` 在结尾补一个回车，再按一次即可中断。速度、输入法和结尾回车都可调。

## 鼠标按键映射

侧键和中键，可以变成任意快捷键。原来的行为被拦下，只留下你设定的那一个。

<img src="Docs/images/mouse-mapping.png" width="860" alt="鼠标按键映射">

点一下鼠标键区域，再按一下侧键就能捕获；快捷键直接录制。松开后发送，间隔可调。

## 平滑滚动

滚轮有了触控板一样的惯性，也能反向、加速。

<img src="Docs/images/smooth-scroll.png" width="860" alt="平滑滚动">

平滑时长、倍率、垂直与水平反向分别可调。触控板、Magic Mouse 和 `⌘`+滚轮保持原生。

## 热键翻译

`⌥Space` 呼出。短文本查词典，长文本翻译。

<img src="Docs/images/translation-panel.png" width="720" alt="热键翻译">

词典含音标、词性、释义和例句；译文保留段落、Markdown、代码块与数字。支持流式输出，兼容 OpenAI Chat Completions。API Key 只留在本机。

## 系统监控

菜单栏里两个双行图标：网速，CPU / GPU。

<img src="Docs/images/system-monitor.png" width="860" alt="系统监控">

点开可见 60 次采样曲线与占用最高的进程。80% 变黄，100% 变红；采样间隔 1、2、5 秒。只读系统计数器，不需要额外权限。

## Finder 增强

在 Finder 中右键单个文件夹，选择「在终端中打开此路径」，系统终端就会进入该文件夹。右键窗口空白处可打开当前目录。右键普通文件、应用包或多个项目时不显示这个菜单项。

<img src="Docs/images/finder.png" width="860" alt="Finder 增强的启用方式与右键菜单说明">

首次使用时，打开 MacExpert 的「Finder 增强」页，点「打开系统设置」，在「通用」→「登录项与扩展」中开启 MacExpert 的访达扩展。返回后可点「重新检查」确认状态。

## 命令行工具

在「命令行工具」页点「安装命令」，新开终端后就可以用 `copy`。命令随应用更新，退出 MacExpert 后仍能使用，不依赖 Homebrew。应用会在 `~/.local/bin/copy` 创建链接，遇到同名文件会提示冲突。

| 命令 | 用途 |
| --- | --- |
| `copy "项目 报告.pdf"` | 拷贝文件，粘贴到邮件中作为附件 |
| `copy *.jpg` | 一次拷贝多个文件 |
| `copy -t notes.txt` | 拷贝文件中的文字 |
| `pwd \| copy` | 拷贝终端输出 |
| `copy -r 3` | 拷贝最近修改的三个文件 |
| `copy -r 5m` | 拷贝过去五分钟内修改的文件 |
| `copy -i` | 交互选择最近文件 |
| `copy -f 发票` | 用聚焦搜索并选择文件 |
| `copy --paste` | 将剪贴板中的文件拷贝到当前目录，重名时自动改名 |
| `copy --clear` | 清空系统剪贴板 |

`copy -r` 和 `copy -i` 的查找范围可在页面中调整。首次访问下载、桌面或文稿时，macOS 可能会询问是否允许终端访问。用 `copy --help` 查看完整用法。

若命令无法使用，请用 `type -a copy` 检查同名函数与别名，并确认 `~/.local/bin` 在 `PATH` 中。「终端设置与补全」提供 zsh 配置示例。删除应用前可先在此页卸载命令。

## 安装

macOS 15 或更高版本，Apple 芯片。

从 [Releases](https://github.com/LuohaoSun/MacExpert/releases/latest) 下载 DMG，把 `MacExpert.app` 拖进「应用程序」。升级前请先退出旧版。首次打开时，若系统拦截，请确认下载来源，再到「系统设置 → 隐私与安全性」点「仍要打开」。剪贴板敲入、鼠标按键映射和平滑滚动需要在「辅助功能」中允许 MacExpert。

从「应用程序」或聚焦搜索打开 MacExpert 即可进入主窗口。各项开关在对应的功能页中。要完全退出，请在主窗口按 `⌘Q`。

## 菜单栏图标

点击菜单栏的 ⌘ 图标展开菜单，再点一次即可收起。菜单里可以打开 MacExpert 主窗口、进入设置、检查更新或退出应用。鼠标映射和翻译服务配置在各自的编辑页保存。

在「设置 → 通用」中可关闭「显示菜单栏图标」。这个选项默认开启，重启后保留，不影响网速和 CPU/GPU 监控项。

## 说明

- 映射系统保留的 `⌃←` / `⌃→` 时可能偶发失效；可改用 `⌃1` / `⌃2`。
- 平滑滚动只接管鼠标滚轮；同时运行其他滚轮增强工具会双重平滑。
- 翻译会把文本发往你配置的服务商。

[MIT License](LICENSE)

import Foundation

// 交互多选（-i / -f）。按键解码、选择模型、渲染都是纯逻辑，可单测；
// TerminalSession 负责原始模式和信号恢复，保证任何退出路径都把终端还原。

struct SelectionItem: Equatable {
    var title: String
    var detail: String
}

protocol Selecting {
    var isAvailable: Bool { get }
    /// 返回被选中的下标（升序）；用户取消返回 nil。
    func select(items: [SelectionItem], title: String) throws -> [Int]?
}

// MARK: - 按键

enum Key: Equatable {
    case up, down, pageUp, pageDown, home, end
    case space, enter, escape, interrupt
    case char(Character)
}

struct KeyDecoder {
    private var buffer: [UInt8] = []

    var hasPending: Bool { !buffer.isEmpty }

    mutating func feed(_ bytes: [UInt8]) -> [Key] {
        buffer.append(contentsOf: bytes)
        var keys: [Key] = []
        while let b = buffer.first {
            if b == 0x1B {
                if buffer.count == 1 { break }  // 可能是单独的 Esc，也可能是序列开头
                let second = buffer[1]
                if second == UInt8(ascii: "[") {
                    // CSI：参数 0x30–0x3F，中间字节 0x20–0x2F，终止字节 0x40–0x7E
                    var end = 2
                    while end < buffer.count, !(0x40...0x7E).contains(buffer[end]) { end += 1 }
                    if end >= buffer.count { break }
                    let params = String(decoding: buffer[2..<end], as: UTF8.self)
                    if let key = Self.csiKey(params: params, final: buffer[end]) { keys.append(key) }
                    buffer.removeFirst(end + 1)
                } else if second == UInt8(ascii: "O") {
                    if buffer.count < 3 { break }
                    if let key = Self.csiKey(params: "", final: buffer[2]) { keys.append(key) }
                    buffer.removeFirst(3)
                } else {
                    buffer.removeFirst(2)  // Alt+键之类：吞掉，不当作取消
                }
                continue
            }
            buffer.removeFirst()
            switch b {
            case 0x03, 0x04: keys.append(.interrupt)
            case 0x0D, 0x0A: keys.append(.enter)
            case 0x20: keys.append(.space)
            case 0x21...0x7E: keys.append(.char(Character(UnicodeScalar(b))))
            default: break  // 其他控制字符与多字节输入忽略
            }
        }
        return keys
    }

    /// 等待后续字节超时：单独的 Esc 就是取消。
    mutating func flushPending() -> [Key] {
        defer { buffer.removeAll() }
        return buffer == [0x1B] ? [.escape] : []
    }

    private static func csiKey(params: String, final: UInt8) -> Key? {
        switch final {
        case UInt8(ascii: "A"): return .up
        case UInt8(ascii: "B"): return .down
        case UInt8(ascii: "H"): return .home
        case UInt8(ascii: "F"): return .end
        case UInt8(ascii: "~"):
            switch params {
            case "5": return .pageUp
            case "6": return .pageDown
            case "1", "7": return .home
            case "4", "8": return .end
            default: return nil
            }
        default: return nil
        }
    }
}

// MARK: - 选择模型

struct SelectionModel {
    enum Outcome: Equatable {
        case confirm([Int])
        case cancel
    }

    let count: Int
    var cursor = 0
    var selected: Set<Int> = []
    var top = 0
    var pageSize = 10

    init(count: Int, pageSize: Int = 10) {
        self.count = count
        self.pageSize = max(1, pageSize)
    }

    mutating func setPageSize(_ n: Int) {
        pageSize = max(1, n)
        clampViewport()
    }

    mutating func clampViewport() {
        if cursor < top { top = cursor }
        if cursor >= top + pageSize { top = cursor - pageSize + 1 }
        top = max(0, min(top, max(0, count - pageSize)))
    }

    mutating func handle(_ key: Key) -> Outcome? {
        guard count > 0 else { return .cancel }
        switch key {
        case .up, .char("k"): cursor = max(0, cursor - 1)
        case .down, .char("j"): cursor = min(count - 1, cursor + 1)
        case .pageUp: cursor = max(0, cursor - pageSize)
        case .pageDown: cursor = min(count - 1, cursor + pageSize)
        case .home, .char("g"): cursor = 0
        case .end, .char("G"): cursor = count - 1
        case .space:
            if selected.contains(cursor) { selected.remove(cursor) } else { selected.insert(cursor) }
        case .char("a"):
            selected = selected.count == count ? [] : Set(0..<count)
        case .enter:
            return .confirm(selected.isEmpty ? [cursor] : selected.sorted())
        case .escape, .interrupt, .char("q"):
            return .cancel
        default:
            break
        }
        clampViewport()
        return nil
    }
}

// MARK: - 渲染

enum SelectionRenderer {
    static let hint = "j/k 或方向键移动  空格 选中  a 全选/取消  回车 确认  q/Esc 取消"
    static let chrome = 3  // 标题、提示、状态行

    static func pageSize(forHeight height: Int) -> Int { max(1, height - chrome) }

    static func frame(title: String, items: [SelectionItem], model: SelectionModel, width: Int, color: Bool) -> String {
        let width = max(20, width)
        var lines: [String] = []
        lines.append(Fmt.truncate(Fmt.printable(title), to: width))
        lines.append(color ? "\u{1B}[2m" + Fmt.truncate(hint, to: width) + "\u{1B}[0m" : Fmt.truncate(hint, to: width))

        let end = min(items.count, model.top + model.pageSize)
        let prefixWidth = 6
        for idx in model.top..<max(model.top, end) {
            let item = items[idx]
            let isCursor = idx == model.cursor
            let mark = (isCursor ? "> " : "  ") + (model.selected.contains(idx) ? "[x] " : "[ ] ")
            let room = max(4, width - prefixWidth)
            let title = Fmt.printable(item.title)
            let detail = Fmt.printable(item.detail)
            var body: String
            let detailWidth = Fmt.width(of: detail)
            if !detail.isEmpty, detailWidth + 2 + 12 <= room {
                let titleRoom = room - detailWidth - 2
                body = Fmt.pad(Fmt.truncate(title, to: titleRoom), to: titleRoom) + "  " + detail
            } else {
                body = Fmt.truncate(title, to: room)
            }
            var line = mark + body
            if isCursor, color { line = "\u{1B}[7m" + Fmt.pad(line, to: width) + "\u{1B}[0m" }
            lines.append(line)
        }
        let status = "已选 \(model.selected.count) / \(items.count)    当前 \(min(items.count, model.cursor + 1)) / \(items.count)"
        // 固定把状态行放在最后一行，列表不足一页时留白
        while lines.count < 2 + model.pageSize { lines.append("") }
        lines.append(Fmt.truncate(status, to: width))
        return "\u{1B}[H" + lines.joined(separator: "\u{1B}[K\r\n") + "\u{1B}[K\u{1B}[J"
    }
}

// MARK: - 终端会话与信号

private var gOutputFD: Int32 = -1
private var gInputFD: Int32 = -1
private var gOriginalTermios = termios()
private var gTerminalActive: Int32 = 0
private var gResized: Int32 = 0

private func terminalSignalHandler(_ sig: Int32) {
    if gTerminalActive != 0 {
        var t = gOriginalTermios
        tcsetattr(gInputFD, TCSAFLUSH, &t)
        let seq: StaticString = "\u{1B}[?25h\u{1B}[?1049l"
        seq.withUTF8Buffer { _ = write(gOutputFD, $0.baseAddress, $0.count) }
    }
    signal(sig, SIG_DFL)
    raise(sig)
}

private func resizeHandler(_ sig: Int32) {
    gResized = 1
}

final class TerminalSession {
    enum ReadResult {
        case bytes([UInt8])
        case timeout
        case interrupted
        case eof
    }

    let inputFD: Int32
    let outputFD: Int32
    private var ownedFDs: [Int32]
    private var originalTermios = termios()
    private var rawEnabled = false
    private var oldActions: [Int32: sigaction] = [:]
    private static let fatalSignals: [Int32] = [SIGINT, SIGTERM, SIGHUP, SIGQUIT]

    private init(input: Int32, output: Int32, owned: [Int32]) {
        inputFD = input
        outputFD = output
        ownedFDs = owned
    }

    static var termAllowsInteraction: Bool {
        let term = ProcessInfo.processInfo.environment["TERM"] ?? ""
        return !term.isEmpty && term != "dumb"
    }

    /// 输入优先用 stdin（是 TTY 时），否则回落 /dev/tty；输出优先 stderr，其次 stdout，最后 /dev/tty。
    static func open() -> TerminalSession? {
        guard termAllowsInteraction else { return nil }
        var owned: [Int32] = []
        var input: Int32 = -1
        var output: Int32 = -1
        if isatty(STDIN_FILENO) != 0 { input = STDIN_FILENO }
        if isatty(STDERR_FILENO) != 0 { output = STDERR_FILENO } else if isatty(STDOUT_FILENO) != 0 { output = STDOUT_FILENO }
        if input < 0 || output < 0 {
            let fd = Foundation.open("/dev/tty", O_RDWR | O_NOCTTY)
            if fd < 0 { return nil }
            owned.append(fd)
            if input < 0 { input = fd }
            if output < 0 { output = fd }
        }
        return TerminalSession(input: input, output: output, owned: owned)
    }

    static var isAvailable: Bool {
        guard termAllowsInteraction else { return false }
        if isatty(STDIN_FILENO) != 0, isatty(STDERR_FILENO) != 0 || isatty(STDOUT_FILENO) != 0 { return true }
        let fd = Foundation.open("/dev/tty", O_RDWR | O_NOCTTY)
        if fd < 0 { return false }
        Darwin.close(fd)
        return true
    }

    func enterRaw() throws {
        guard tcgetattr(inputFD, &originalTermios) == 0 else {
            throw CopyError.failure("无法读取终端设置")
        }
        gOriginalTermios = originalTermios
        gInputFD = inputFD
        gOutputFD = outputFD
        var raw = originalTermios
        raw.c_iflag &= ~tcflag_t(ICRNL | INLCR | IXON | IXOFF)
        raw.c_lflag &= ~tcflag_t(ICANON | ECHO | ISIG | IEXTEN)
        withUnsafeMutablePointer(to: &raw.c_cc) { ptr in
            ptr.withMemoryRebound(to: cc_t.self, capacity: Int(NCCS)) { cc in
                cc[Int(VMIN)] = 1
                cc[Int(VTIME)] = 0
            }
        }
        guard tcsetattr(inputFD, TCSAFLUSH, &raw) == 0 else {
            throw CopyError.failure("无法切换终端到交互模式")
        }
        rawEnabled = true
        gTerminalActive = 1
        installSignalHandlers()
        write("\u{1B}[?1049h\u{1B}[?25l")
    }

    func restore() {
        guard rawEnabled else { return }
        rawEnabled = false
        write("\u{1B}[?25h\u{1B}[?1049l")
        var t = originalTermios
        tcsetattr(inputFD, TCSAFLUSH, &t)
        gTerminalActive = 0
        removeSignalHandlers()
    }

    func close() {
        restore()
        for fd in ownedFDs { Foundation.close(fd) }
        ownedFDs = []
    }

    private func installSignalHandlers() {
        for sig in Self.fatalSignals {
            var action = sigaction()
            action.__sigaction_u.__sa_handler = terminalSignalHandler
            sigemptyset(&action.sa_mask)
            action.sa_flags = 0
            var old = sigaction()
            sigaction(sig, &action, &old)
            oldActions[sig] = old
        }
        var winch = sigaction()
        winch.__sigaction_u.__sa_handler = resizeHandler
        sigemptyset(&winch.sa_mask)
        winch.sa_flags = 0  // 不带 SA_RESTART：窗口变化时让 read 返回 EINTR，触发重绘
        var old = sigaction()
        sigaction(SIGWINCH, &winch, &old)
        oldActions[SIGWINCH] = old
    }

    private func removeSignalHandlers() {
        for (sig, var old) in oldActions { sigaction(sig, &old, nil) }
        oldActions = [:]
    }

    func size() -> (columns: Int, rows: Int) {
        var ws = winsize()
        if ioctl(outputFD, TIOCGWINSZ, &ws) == 0, ws.ws_col > 0, ws.ws_row > 0 {
            return (Int(ws.ws_col), Int(ws.ws_row))
        }
        return (80, 24)
    }

    func write(_ s: String) {
        FDOutput.write(fd: outputFD, s)
    }

    var consumeResize: Bool {
        if gResized != 0 { gResized = 0; return true }
        return false
    }

    func read(timeoutMs: Int32?) -> ReadResult {
        if let timeoutMs = timeoutMs {
            var pfd = pollfd(fd: inputFD, events: Int16(POLLIN), revents: 0)
            let r = poll(&pfd, 1, timeoutMs)
            if r < 0 { return errno == EINTR ? .interrupted : .eof }
            if r == 0 { return .timeout }
        }
        var buf = [UInt8](repeating: 0, count: 64)
        let n = Foundation.read(inputFD, &buf, buf.count)
        if n < 0 { return errno == EINTR ? .interrupted : .eof }
        if n == 0 { return .eof }
        return .bytes(Array(buf[0..<n]))
    }
}

/// 向文件描述符写字符串：处理部分写入与 EINTR，忽略 EPIPE 之类的错误。
enum FDOutput {
    static func write(fd: Int32, _ s: String) {
        var bytes = Array(s.utf8)[...]
        while !bytes.isEmpty {
            let n = bytes.withUnsafeBytes { Foundation.write(fd, $0.baseAddress, $0.count) }
            if n < 0 {
                if errno == EINTR { continue }
                return
            }
            bytes = bytes.dropFirst(n)
        }
    }
}

struct TerminalSelector: Selecting {
    var isAvailable: Bool { TerminalSession.isAvailable }

    func select(items: [SelectionItem], title: String) throws -> [Int]? {
        guard let term = TerminalSession.open() else {
            throw CopyError.failure("需要在交互式终端中运行（没有可用的 TTY）")
        }
        defer { term.close() }
        try term.enterRaw()

        let color = ProcessInfo.processInfo.environment["NO_COLOR"] == nil
        var model = SelectionModel(count: items.count)
        var decoder = KeyDecoder()

        func draw() {
            let size = term.size()
            model.setPageSize(SelectionRenderer.pageSize(forHeight: size.rows))
            term.write(SelectionRenderer.frame(title: title, items: items, model: model, width: size.columns, color: color))
        }

        func apply(_ keys: [Key]) -> SelectionModel.Outcome? {
            for key in keys {
                if let outcome = model.handle(key) { return outcome }
            }
            return nil
        }

        draw()
        while true {
            switch term.read(timeoutMs: decoder.hasPending ? 50 : nil) {
            case .bytes(let bytes):
                if let outcome = apply(decoder.feed(bytes)) { return Self.result(outcome) }
            case .timeout:
                if let outcome = apply(decoder.flushPending()) { return Self.result(outcome) }
            case .interrupted:
                _ = term.consumeResize
            case .eof:
                return nil
            }
            draw()
        }
    }

    private static func result(_ outcome: SelectionModel.Outcome) -> [Int]? {
        if case .confirm(let indices) = outcome { return indices }
        return nil
    }
}

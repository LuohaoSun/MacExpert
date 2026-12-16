import AppKit

@main
struct Readback {
    static func main() {
        let name = ProcessInfo.processInfo.environment["COPY_TEST_BOARD"]!
        precondition(name.hasPrefix("MacExpert-Testing-"))
        let board = NSPasteboard(name: .init(name))
        let args = CommandLine.arguments
        let items = board.pasteboardItems ?? []
        switch args[1] {
        case "files":
            precondition(items.count == args.count - 2)
            for (i, item) in items.enumerated() {
                let url = URL(fileURLWithPath: args[i + 2])
                precondition(item.string(forType: .string) == url.lastPathComponent)
                precondition(URL(string: item.string(forType: .fileURL) ?? "")?.standardizedFileURL == url.standardizedFileURL)
            }
        case "count": precondition(items.count == Int(args[2]))
        case "text":
            precondition(board.string(forType: .string) == args[2] && !(board.types ?? []).contains(.fileURL))
        case "release": board.releaseGlobally()
        default: exit(2)
        }
    }
}

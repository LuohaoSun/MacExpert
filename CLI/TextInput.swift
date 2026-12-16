import Foundation

// 文本来源：文本文件、标准输入。只做读取与校验，内容绝不写日志、不回显。

enum TextLoader {
    static let maxBytes = 32 * 1024 * 1024

    static func decode(_ data: Data, label: String) throws -> String {
        var bytes = data
        if bytes.starts(with: [0xEF, 0xBB, 0xBF]) { bytes = bytes.dropFirst(3) }  // UTF-8 BOM 粘贴出来是不可见乱码
        if bytes.contains(0) {
            throw CopyError.failure("\(label) 看起来是二进制文件，不能作为文本复制（去掉 -t 可复制文件本身）")
        }
        guard let text = String(data: bytes, encoding: .utf8) else {
            throw CopyError.failure("\(label) 不是有效的 UTF-8 文本")
        }
        return text
    }

    static func readFile(_ path: String, label: String) throws -> String {
        var st = stat()
        guard stat(path, &st) == 0 else {
            throw CopyError.failure("\(label) \(PathTools.problem(for: path)?.text ?? "无法读取")")
        }
        if (st.st_mode & S_IFMT) == S_IFDIR { throw CopyError.failure("\(label) 是文件夹，不能作为文本复制") }
        guard (st.st_mode & S_IFMT) == S_IFREG else { throw CopyError.failure("\(label) 不是普通文件") }
        if st.st_size > maxBytes { throw CopyError.failure("\(label) 超过 \(maxBytes / 1024 / 1024) MiB，太大了") }
        guard let handle = FileHandle(forReadingAtPath: path) else {
            throw CopyError.failure("\(label) \(PathTools.problem(for: path)?.text ?? "无法读取")")
        }
        defer { try? handle.close() }
        let data = try handle.read(upToCount: maxBytes + 1) ?? Data()
        if data.count > maxBytes { throw CopyError.failure("\(label) 超过 \(maxBytes / 1024 / 1024) MiB，太大了") }
        return try decode(data, label: label)
    }

    /// 读到 EOF；超过上限就报错而不是继续吃内存。
    static func readAll(fd: Int32, limit: Int = maxBytes) throws -> Data {
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 64 * 1024)
        while true {
            let n = read(fd, &buffer, buffer.count)
            if n < 0 {
                if errno == EINTR { continue }
                throw CopyError.failure("读取标准输入失败：\(String(cString: strerror(errno)))")
            }
            if n == 0 { break }
            data.append(buffer, count: n)
            if data.count > limit { throw CopyError.failure("输入超过 \(limit / 1024 / 1024) MiB，太大了") }
        }
        return data
    }
}

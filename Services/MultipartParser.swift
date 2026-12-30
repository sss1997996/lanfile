import Foundation

/// 流式 multipart/form-data 解析器：一边收一边写盘，避免大文件占满内存。
final class MultipartParser {

    private enum State { case preamble, headers, body }

    private let boundaryData: Data
    private let destination: URL
    private var buffer = Data()
    private var state: State = .preamble
    private var handle: FileHandle?
    private var currentURL: URL?

    private(set) var savedNames: [String] = []
    private(set) var finished = false
    private(set) var errorText: String?

    private let crlf = Data([13, 10])

    private var bodyDelimiter: Data { crlf + boundaryData }

    init(boundary: String, destination: URL) {
        self.boundaryData = Data(("--" + boundary).utf8)
        self.destination = destination
    }

    func feed(_ data: Data) {
        guard !finished, errorText == nil else { return }
        buffer.append(data)
        drain()
    }

    func close() {
        closeCurrentFile()
    }

    // MARK: - 解析主循环

    private func drain() {
        var progressed = true
        while progressed && !finished && errorText == nil {
            progressed = false

            switch state {
            case .preamble:
                guard let range = buffer.range(of: boundaryData) else { return }
                let afterBoundary = range.upperBound
                // boundary 后面还需要 2 字节判断是分隔符还是结束标记
                guard buffer.count >= afterBoundary + 2 else { return }
                let tail = buffer.subdata(in: afterBoundary..<afterBoundary + 2)
                if tail == Data([45, 45]) {           // "--" 结束
                    finished = true
                    closeCurrentFile()
                    buffer.removeAll()
                    return
                }
                buffer.removeSubrange(0..<afterBoundary + 2)
                state = .headers
                progressed = true

            case .headers:
                let marker = Data([13, 10, 13, 10])
                guard let range = buffer.range(of: marker) else { return }
                let headerData = buffer.subdata(in: 0..<range.lowerBound)
                buffer.removeSubrange(0..<range.upperBound)

                guard let name = MultipartParser.filename(from: headerData) else {
                    errorText = "上传内容缺少文件名"
                    return
                }
                guard let url = AppPaths.uniqueURL(named: name, in: destination) else {
                    errorText = "无法创建文件"
                    return
                }
                FileManager.default.createFile(atPath: url.path, contents: nil)
                guard let fileHandle = try? FileHandle(forWritingTo: url) else {
                    errorText = "无法写入 \(name)"
                    return
                }
                handle = fileHandle
                currentURL = url
                state = .body
                progressed = true

            case .body:
                if let range = buffer.range(of: bodyDelimiter) {
                    let end = range.lowerBound
                    if end > 0 { write(buffer.subdata(in: 0..<end)) }
                    buffer.removeSubrange(0..<range.upperBound)
                    closeCurrentFile()

                    guard buffer.count >= 2 else { return }
                    let tail = buffer.subdata(in: 0..<2)
                    buffer.removeSubrange(0..<2)
                    if tail == Data([45, 45]) {
                        finished = true
                        return
                    }
                    state = .headers
                    progressed = true
                } else {
                    // 保留末尾可能与分隔符重叠的字节
                    let keep = bodyDelimiter.count - 1
                    if buffer.count > keep {
                        let safe = buffer.count - keep
                        write(buffer.subdata(in: 0..<safe))
                        buffer.removeSubrange(0..<safe)
                    }
                }
            }
        }
    }

    // MARK: - 工具

    private func write(_ data: Data) {
        guard let handle, !data.isEmpty else { return }
        do {
            try handle.write(contentsOf: data)
        } catch {
            errorText = error.localizedDescription
        }
    }

    private func closeCurrentFile() {
        guard let handle else { return }
        try? handle.close()
        self.handle = nil
        if let url = currentURL {
            savedNames.append(url.lastPathComponent)
        }
        currentURL = nil
    }

    /// 从单个 part 的头部里取文件名，兼容 filename 与 filename*。
    static func filename(from headerData: Data) -> String? {
        guard let text = String(data: headerData, encoding: .utf8) else { return nil }
        var name: String?

        for line in text.components(separatedBy: "\r\n") {
            guard line.lowercased().hasPrefix("content-disposition:") else { continue }

            if let range = line.range(of: "filename*=") {
                var value = String(line[range.upperBound...])
                if let first = value.firstIndex(of: "'") {
                    var rest = value[value.index(after: first)...]
                    if let second = rest.firstIndex(of: "'") {
                        rest = rest[rest.index(after: second)...]
                    }
                    value = String(rest)
                }
                name = value.removingPercentEncoding ?? value
            } else if let range = line.range(of: "filename=") {
                var value = String(line[range.upperBound...]).trimmingCharacters(in: .whitespaces)
                if value.hasPrefix("\"") { value.removeFirst() }
                if value.hasSuffix("\"") { value.removeLast() }
                name = value.removingPercentEncoding ?? value
            }
        }

        guard var result = name else { return nil }
        result = result.components(separatedBy: "/").last ?? result
        result = result.components(separatedBy: "\\").last ?? result
        result = result.replacingOccurrences(of: ":", with: "_")
        result = result.trimmingCharacters(in: .whitespacesAndNewlines)
        return result.isEmpty ? nil : result
    }
}

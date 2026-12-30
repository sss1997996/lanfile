import Foundation

/// App 沙盒内 Documents 目录的统一入口，文件管理器与 HTTP 服务共用同一套路径规则。
enum AppPaths {

    static let root: URL = {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: docs, withIntermediateDirectories: true)
        return docs
    }()

    /// 把相对路径解析成绝对路径，并保证不会越出沙盒根目录。
    static func url(for relativePath: String) -> URL {
        let cleaned = relativePath.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        if cleaned.isEmpty { return root }
        let candidate = root.appendingPathComponent(cleaned).standardizedFileURL
        let base = root.standardizedFileURL.path
        guard candidate.path == base || candidate.path.hasPrefix(base + "/") else { return root }
        return candidate
    }

    static func relativePath(of url: URL) -> String {
        let base = root.standardizedFileURL.path
        let path = url.standardizedFileURL.path
        guard path.hasPrefix(base) else { return url.lastPathComponent }
        var rel = String(path.dropFirst(base.count))
        while rel.hasPrefix("/") { rel.removeFirst() }
        return rel
    }

    /// 同名文件自动加 “ 1”“ 2” 后缀，避免覆盖。
    static func uniqueURL(named name: String, in directory: URL) -> URL? {
        let ns = name as NSString
        let base = ns.deletingPathExtension
        let ext = ns.pathExtension
        var candidate = directory.appendingPathComponent(name)
        var index = 1
        while FileManager.default.fileExists(atPath: candidate.path) {
            let next = ext.isEmpty ? "\(base) \(index)" : "\(base) \(index).\(ext)"
            candidate = directory.appendingPathComponent(next)
            index += 1
            if index > 999 { return nil }
        }
        return candidate
    }

    static func sanitizedName(_ raw: String) -> String {
        var name = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        for bad in ["/", "\\", ":", "\0"] {
            name = name.replacingOccurrences(of: bad, with: "_")
        }
        if name == "." || name == ".." { name = "" }
        if name.count > 120 { name = String(name.prefix(120)) }
        return name
    }

    static func freeSpace() -> Int64 {
        let attrs = try? FileManager.default.attributesOfFileSystem(forPath: root.path)
        return (attrs?[.systemFreeSize] as? NSNumber)?.int64Value ?? 0
    }

    static func sizeText(_ bytes: Int64) -> String {
        let formatter = ByteCountFormatter()
        formatter.countStyle = .file
        formatter.allowedUnits = [.useKB, .useMB, .useGB]
        return formatter.string(fromByteCount: max(bytes, 0))
    }
}

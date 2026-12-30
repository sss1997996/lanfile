import Foundation
import SwiftUI

struct FileEntry: Identifiable, Hashable {
    let url: URL
    let isDirectory: Bool
    let size: Int64
    let modified: Date

    var id: String { url.path }
    var name: String { url.lastPathComponent }
    var relativePath: String { AppPaths.relativePath(of: url) }
    var ext: String { url.pathExtension.lowercased() }

    var subtitle: String {
        if isDirectory { return "文件夹" }
        let date = Self.dateFormatter.string(from: modified)
        return "\(AppPaths.sizeText(size)) · \(date)"
    }

    var iconName: String { FileIcon.name(ext: ext, isDirectory: isDirectory) }

    var iconColor: Color { FileIcon.color(ext: ext, isDirectory: isDirectory) }

    static let dateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd HH:mm"
        return f
    }()

    static func load(in directory: URL) -> [FileEntry] {
        let keys: [URLResourceKey] = [.isDirectoryKey, .fileSizeKey, .contentModificationDateKey]
        guard let urls = try? FileManager.default.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: keys,
            options: [.skipsHiddenFiles]
        ) else { return [] }

        let entries: [FileEntry] = urls.compactMap { url in
            guard let values = try? url.resourceValues(forKeys: Set(keys)) else { return nil }
            return FileEntry(
                url: url,
                isDirectory: values.isDirectory ?? false,
                size: Int64(values.fileSize ?? 0),
                modified: values.contentModificationDate ?? Date()
            )
        }

        return entries.sorted { a, b in
            if a.isDirectory != b.isDirectory { return a.isDirectory }
            return a.name.localizedStandardCompare(b.name) == .orderedAscending
        }
    }
}

struct PreviewTarget: Identifiable {
    let url: URL
    var id: String { url.path }
}

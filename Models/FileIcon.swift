import SwiftUI

/// 按扩展名给文件配图标和颜色，本地文件与远端文件共用一套。
enum FileIcon {

    static func name(ext: String, isDirectory: Bool) -> String {
        if isDirectory { return "folder.fill" }
        switch ext {
        case "jpg", "jpeg", "png", "heic", "heif", "gif", "webp", "bmp", "tiff":
            return "photo.fill"
        case "mp4", "mov", "m4v", "avi", "mkv", "webm":
            return "play.rectangle.fill"
        case "mp3", "m4a", "wav", "aac", "flac", "aiff":
            return "waveform"
        case "pdf":
            return "doc.richtext.fill"
        case "zip", "rar", "7z", "tar", "gz", "ipa", "apk":
            return "archivebox.fill"
        case "doc", "docx", "pages", "rtf":
            return "doc.text.fill"
        case "xls", "xlsx", "csv", "numbers":
            return "tablecells.fill"
        case "ppt", "pptx", "key":
            return "rectangle.on.rectangle.fill"
        case "txt", "md", "json", "xml", "log", "swift", "py", "js", "html", "css":
            return "text.alignleft"
        case "replay", "fdr", "gpx", "kml":
            return "airplane"
        default:
            return "doc.fill"
        }
    }

    static func color(ext: String, isDirectory: Bool) -> Color {
        if isDirectory { return .blue }
        switch ext {
        case "jpg", "jpeg", "png", "heic", "heif", "gif", "webp", "bmp", "tiff":
            return .green
        case "mp4", "mov", "m4v", "avi", "mkv", "webm":
            return .purple
        case "mp3", "m4a", "wav", "aac", "flac", "aiff":
            return .pink
        case "pdf":
            return .red
        case "zip", "rar", "7z", "tar", "gz", "ipa", "apk":
            return .orange
        default:
            return .secondary
        }
    }
}

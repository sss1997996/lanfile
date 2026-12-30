import Foundation
import SwiftUI
import AMSMB2

/// 远端（电脑共享里）的一个条目。
struct RemoteItem: Identifiable, Hashable {
    let name: String
    let path: String
    let isDirectory: Bool
    let size: Int64
    let modified: Date

    var id: String { path }
    var ext: String { (name as NSString).pathExtension.lowercased() }

    var subtitle: String {
        if isDirectory { return "文件夹" }
        let date = FileEntry.dateFormatter.string(from: modified)
        return "\(AppPaths.sizeText(size)) · \(date)"
    }

    var iconName: String { FileIcon.name(ext: ext, isDirectory: isDirectory) }
    var iconColor: Color { FileIcon.color(ext: ext, isDirectory: isDirectory) }
}

struct SMBFailure: LocalizedError {
    let message: String
    var errorDescription: String? { message }

    /// 把 libsmb2 的底层错误翻译成用户能看懂的中文。
    static func describe(_ error: Error) -> String {
        if let failure = error as? SMBFailure { return failure.message }
        let ns = error as NSError
        let text = ns.localizedDescription
        switch ns.code {
        case 1: return "账号或密码不正确（Windows 默认禁止空密码 / 访客登录）"
        case 2: return "找不到共享文件夹，请检查共享名是否写对"
        case 13: return "没有权限访问该路径"
        case 60: return "连接超时，请确认电脑与手机在同一 Wi-Fi、共享已开启"
        case 61: return "电脑拒绝连接，请检查 445 端口与防火墙设置"
        default: return text.isEmpty ? "操作失败（错误码 \(ns.code)）" : text
        }
    }
}

/// 一个共享会话：负责连接、浏览和收发文件。
final class SMBService: @unchecked Sendable {
    private var manager: SMB2Manager?
    private(set) var connection: SMBConnection?

    /// 建立会话（此时还没进入具体共享）。
    func prepare(_ connection: SMBConnection, password: String) async throws {
        close()

        var components = URLComponents()
        components.scheme = "smb"
        components.host = connection.host.trimmingCharacters(in: .whitespaces)
        if connection.port > 0 && connection.port != 445 {
            components.port = connection.port
        }
        guard let url = components.url, !(components.host ?? "").isEmpty else {
            throw SMBFailure(message: "电脑地址格式不正确，示例：192.168.1.10")
        }

        let user = connection.username.trimmingCharacters(in: .whitespaces)
        let credential = URLCredential(
            user: user.isEmpty ? "guest" : user,
            password: password,
            persistence: .forSession
        )
        guard let manager = SMB2Manager(
            url: url,
            domain: connection.domain.trimmingCharacters(in: .whitespaces),
            credential: credential
        ) else {
            throw SMBFailure(message: "无法创建 SMB 会话")
        }
        self.manager = manager
        self.connection = connection
    }

    /// 列出电脑上开放的共享名。
    func listShares() async throws -> [(name: String, comment: String)] {
        guard let manager else { throw SMBFailure(message: "尚未连接电脑") }
        do {
            let shares = try await manager.listShares()
            return shares.filter { !$0.name.hasSuffix("$") }
        } catch {
            throw SMBFailure(message: SMBFailure.describe(error))
        }
    }

    /// 进入指定共享。
    func openShare(_ name: String) async throws {
        guard let manager else { throw SMBFailure(message: "尚未连接电脑") }
        do {
            try await manager.connectShare(name: name)
            connection?.share = name
        } catch {
            throw SMBFailure(message: SMBFailure.describe(error))
        }
    }

    /// 列目录。path 形如 "/" 或 "/照片/2024"。
    func list(_ path: String) async throws -> [RemoteItem] {
        guard let manager else { throw SMBFailure(message: "尚未进入共享") }
        do {
            let raw = try await manager.contentsOfDirectory(atPath: path == "" ? "/" : path)
            let items: [RemoteItem] = raw.compactMap { entry in
                guard let name = entry[.nameKey] as? String, !name.isEmpty else { return nil }
                let itemPath = (entry[.pathKey] as? String) ?? SMBPath.join(path, name)
                let isDirectory = (entry[.isDirectoryKey] as? NSNumber)?.boolValue ?? false
                let size = (entry[.fileSizeKey] as? NSNumber)?.int64Value ?? 0
                let modified = (entry[.contentModificationDateKey] as? Date) ?? .distantPast
                return RemoteItem(
                    name: name,
                    path: itemPath,
                    isDirectory: isDirectory,
                    size: size,
                    modified: modified
                )
            }
            return items.sorted { a, b in
                if a.isDirectory != b.isDirectory { return a.isDirectory }
                return a.name.localizedStandardCompare(b.name) == .orderedAscending
            }
        } catch {
            throw SMBFailure(message: SMBFailure.describe(error))
        }
    }

    /// 下载到本地文件，progress 返回 false 可中断。
    func download(
        path: String,
        to url: URL,
        progress: (@Sendable (Int64, Int64) -> Bool)? = nil
    ) async throws {
        guard let manager else { throw SMBFailure(message: "尚未进入共享") }
        do {
            try await manager.downloadItem(atPath: path, to: url, progress: progress)
        } catch {
            throw SMBFailure(message: SMBFailure.describe(error))
        }
    }

    /// 从本地文件上传。
    func upload(
        from url: URL,
        toPath path: String,
        progress: (@Sendable (Int64) -> Bool)? = nil
    ) async throws {
        guard let manager else { throw SMBFailure(message: "尚未进入共享") }
        do {
            try await manager.uploadItem(at: url, toPath: path, progress: progress)
        } catch {
            throw SMBFailure(message: SMBFailure.describe(error))
        }
    }

    func createDirectory(at path: String) async throws {
        guard let manager else { throw SMBFailure(message: "尚未进入共享") }
        do {
            try await manager.createDirectory(atPath: path)
        } catch {
            throw SMBFailure(message: SMBFailure.describe(error))
        }
    }

    func remove(at path: String, isDirectory: Bool) async throws {
        guard let manager else { throw SMBFailure(message: "尚未进入共享") }
        do {
            if isDirectory {
                try await manager.removeDirectory(atPath: path, recursive: true)
            } else {
                try await manager.removeItem(atPath: path)
            }
        } catch {
            throw SMBFailure(message: SMBFailure.describe(error))
        }
    }

    func close() {
        guard let manager else { return }
        self.manager = nil
        Task { try? await manager.disconnectShare(gracefully: false) }
    }
}

enum SMBPath {
    /// 拼接 SMB 路径：join("/", "a") -> "/a"；join("/a", "b") -> "/a/b"
    static func join(_ base: String, _ name: String) -> String {
        let trimmed = base.hasSuffix("/") ? String(base.dropLast()) : base
        if trimmed.isEmpty { return "/" + name }
        return trimmed + "/" + name
    }

    static func parent(_ path: String) -> String {
        let ns = path as NSString
        let parent = ns.deletingLastPathComponent
        return parent.isEmpty ? "/" : parent
    }

    static func lastComponent(_ path: String) -> String {
        let name = (path as NSString).lastPathComponent
        return name.isEmpty ? "共享" : name
    }
}

import Foundation
import Darwin

/// 扫描同一网段里开着 445 端口（SMB）的设备，帮用户找到电脑 IP。
enum LANScanner {

    /// 探测单个地址的端口是否能连上。
    static func probe(_ ip: String, port: UInt16 = 445, timeout: TimeInterval = 0.45) -> Bool {
        let fd = socket(AF_INET, SOCK_STREAM, 0)
        guard fd >= 0 else { return false }
        defer { close(fd) }

        var addr = sockaddr_in()
        addr.sin_family = sa_family_t(AF_INET)
        addr.sin_port = port.bigEndian
        guard inet_pton(AF_INET, ip, &addr.sin_addr) == 1 else { return false }

        let flags = fcntl(fd, F_GETFL, 0)
        _ = fcntl(fd, F_SETFL, flags | O_NONBLOCK)

        let result = withUnsafePointer(to: &addr) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { sa in
                connect(fd, sa, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        if result == 0 { return true }
        guard errno == EINPROGRESS else { return false }

        var pollDescriptor = pollfd(fd: fd, events: Int16(POLLOUT), revents: 0)
        let milliseconds = Int32(timeout * 1000)
        let ready = poll(&pollDescriptor, 1, milliseconds)
        guard ready > 0 else { return false }

        var socketError: Int32 = 0
        var length = socklen_t(MemoryLayout<Int32>.size)
        getsockopt(fd, SOL_SOCKET, SO_ERROR, &socketError, &length)
        return socketError == 0
    }

    /// 扫描手机当前所在网段的 1...254。
    static func scanLocalNetwork(timeout: TimeInterval = 0.45) async -> [String] {
        guard let ip = NetInfo.wifiAddress else { return [] }
        let parts = ip.split(separator: ".")
        guard parts.count == 4 else { return [] }
        let prefix = parts.dropLast().joined(separator: ".")

        return await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                var found: [String] = []
                let lock = NSLock()
                DispatchQueue.concurrentPerform(iterations: 254) { index in
                    let host = "\(prefix).\(index + 1)"
                    if probe(host, timeout: timeout) {
                        lock.lock()
                        found.append(host)
                        lock.unlock()
                    }
                }
                let sorted = found.sorted { a, b in
                    a.localizedStandardCompare(b) == .orderedAscending
                }
                continuation.resume(returning: sorted)
            }
        }
    }
}

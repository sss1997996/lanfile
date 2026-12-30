import Foundation
import UIKit
import Darwin

/// 取本机 Wi-Fi 地址与设备名，用于在界面上显示可访问的 URL。
enum NetInfo {

    static var deviceName: String {
        let name = UIDevice.current.name.trimmingCharacters(in: .whitespacesAndNewlines)
        if name.isEmpty { return "iPhone" }
        // Bonjour 服务名不支持部分特殊字符
        let cleaned = name.replacingOccurrences(of: ".", with: "-")
        return cleaned.isEmpty ? "iPhone" : cleaned
    }

    /// 优先返回 en0（Wi-Fi）的 IPv4 地址。
    static var wifiAddress: String? {
        var head: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&head) == 0, head != nil else { return nil }
        defer { freeifaddrs(head) }

        var fallback: String?
        var pointer = head
        while let current = pointer {
            let flags = Int32(current.pointee.ifa_flags)
            if let addr = current.pointee.ifa_addr {
                let family = addr.pointee.sa_family
                let up = (flags & IFF_UP) != 0
                let loopback = (flags & IFF_LOOPBACK) != 0
                if Int32(family) == AF_INET && up && !loopback {
                    var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                    let result = getnameinfo(
                        addr,
                        socklen_t(addr.pointee.sa_len),
                        &host,
                        socklen_t(host.count),
                        nil,
                        0,
                        NI_NUMERICHOST
                    )
                    if result == 0 {
                        let ip = String(cString: host)
                        if ip.hasPrefix("169.254") { /* 自分配地址，忽略 */ }
                        else if String(cString: current.pointee.ifa_name) == "en0" { return ip }
                        else if fallback == nil { fallback = ip }
                    }
                }
            }
            pointer = current.pointee.ifa_next
        }
        return fallback
    }

    static func urlString(port: UInt16) -> String {
        "http://\(wifiAddress ?? "未连接 Wi-Fi"):\(port)"
    }
}

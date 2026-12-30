import Foundation

/// 极简 HTTP/1.1 请求头解析：只覆盖本 App 需要的部分。
struct HTTPRequest {
    let method: String
    let path: String
    let query: [String: String]
    let headers: [String: String]

    init?(headerData: Data) {
        guard let text = String(data: headerData, encoding: .utf8) else { return nil }
        let lines = text.components(separatedBy: "\r\n")
        guard let requestLine = lines.first, !requestLine.isEmpty else { return nil }

        let parts = requestLine.components(separatedBy: " ")
        guard parts.count >= 2 else { return nil }

        method = parts[0].uppercased()
        let target = parts[1]
        if let mark = target.firstIndex(of: "?") {
            path = String(target[target.startIndex..<mark])
            query = HTTPRequest.parseQuery(String(target[target.index(after: mark)...]))
        } else {
            path = target
            query = [:]
        }

        var parsed: [String: String] = [:]
        for line in lines.dropFirst() {
            guard let colon = line.firstIndex(of: ":") else { continue }
            let key = line[line.startIndex..<colon].trimmingCharacters(in: .whitespaces).lowercased()
            let value = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
            if !key.isEmpty { parsed[key] = value }
        }
        headers = parsed
    }

    static func parseQuery(_ raw: String) -> [String: String] {
        var result: [String: String] = [:]
        for pair in raw.components(separatedBy: "&") where !pair.isEmpty {
            let kv = pair.components(separatedBy: "=")
            let key = kv[0].replacingOccurrences(of: "+", with: " ").removingPercentEncoding ?? kv[0]
            let value = kv.count > 1
                ? (kv[1].replacingOccurrences(of: "+", with: " ").removingPercentEncoding ?? kv[1])
                : ""
            result[key] = value
        }
        return result
    }

    var boundary: String? {
        guard let contentType = headers["content-type"],
              let range = contentType.range(of: "boundary=") else { return nil }
        var value = String(contentType[range.upperBound...])
        if value.hasPrefix("\"") {
            value.removeFirst()
            if let end = value.firstIndex(of: "\"") { value = String(value[value.startIndex..<end]) }
        }
        return value.isEmpty ? nil : value
    }
}

enum HTTPStatus {
    static func text(_ code: Int) -> String {
        switch code {
        case 200: return "OK"
        case 204: return "No Content"
        case 400: return "Bad Request"
        case 404: return "Not Found"
        case 405: return "Method Not Allowed"
        case 431: return "Request Header Fields Too Large"
        case 500: return "Internal Server Error"
        default: return "OK"
        }
    }
}

enum ServerEvent {
    case finished(UUID)
    case uploaded([String])
    case downloaded(String)
}

struct TransferRecord: Identifiable {
    enum Kind { case upload, download }
    let id = UUID()
    let kind: Kind
    let names: [String]
    let date: Date
}

import Foundation
import Network

/// 电脑浏览器访问的轻量 HTTP 服务：列表、下载、上传都走这里。
@MainActor
final class HTTPServer: ObservableObject {
    @Published private(set) var isRunning = false
    @Published private(set) var port: UInt16
    @Published private(set) var records: [TransferRecord] = []
    @Published private(set) var connectedClients = 0

    let root: URL
    private var listener: NWListener?
    private var sessions: [UUID: HTTPSession] = [:]

    init(root: URL, port: UInt16 = 8080) {
        self.root = root
        self.port = port
    }

    var address: String { NetInfo.urlString(port: port) }

    func start() {
        guard listener == nil else { return }
        guard let nwPort = NWEndpoint.Port(rawValue: port) else { return }
        do {
            let parameters = NWParameters.tcp
            parameters.allowLocalEndpointReuse = true
            let listener = try NWListener(using: parameters, on: nwPort)
            listener.service = NWListener.Service(name: NetInfo.deviceName, type: "_lanfile._tcp")
            listener.newConnectionHandler = { [weak self] connection in
                Task { @MainActor in self?.accept(connection) }
            }
            listener.stateUpdateHandler = { [weak self] state in
                Task { @MainActor in
                    guard let self else { return }
                    switch state {
                    case .ready:
                        self.isRunning = true
                    case .failed, .cancelled:
                        self.isRunning = false
                        self.listener = nil
                    default:
                        break
                    }
                }
            }
            listener.start(queue: .main)
            self.listener = listener
        } catch {
            isRunning = false
        }
    }

    func stop() {
        listener?.cancel()
        listener = nil
        for session in sessions.values { session.close() }
        sessions.removeAll()
        connectedClients = 0
        isRunning = false
    }

    func clearRecords() {
        records.removeAll()
    }

    func changePort(_ newValue: UInt16) {
        guard newValue != port, newValue > 0 else { return }
        let wasRunning = isRunning
        stop()
        port = newValue
        if wasRunning { start() }
    }

    private func accept(_ connection: NWConnection) {
        let id = UUID()
        let session = HTTPSession(id: id, connection: connection, root: root) { [weak self] event in
            Task { @MainActor in self?.handle(event) }
        }
        sessions[id] = session
        connectedClients = sessions.count
        session.start()
    }

    private func handle(_ event: ServerEvent) {
        switch event {
        case .uploaded(let names):
            guard !names.isEmpty else { return }
            records.insert(TransferRecord(kind: .upload, names: names, date: Date()), at: 0)
        case .downloaded(let name):
            records.insert(TransferRecord(kind: .download, names: [name], date: Date()), at: 0)
        case .finished(let id):
            sessions.removeValue(forKey: id)
            connectedClients = sessions.count
        }
        if records.count > 60 { records.removeLast(records.count - 60) }
    }
}

/// 单条连接：解析请求、回响应，够用就行。
final class HTTPSession {
    private let id: UUID
    private let connection: NWConnection
    private let root: URL
    private let onEvent: (ServerEvent) -> Void
    private let queue = DispatchQueue(label: "lanfile.http.session")
    private var headerBuffer = Data()
    private var finished = false

    init(id: UUID, connection: NWConnection, root: URL, onEvent: @escaping (ServerEvent) -> Void) {
        self.id = id
        self.connection = connection
        self.root = root
        self.onEvent = onEvent
    }

    func start() {
        connection.stateUpdateHandler = { [weak self] state in
            switch state {
            case .failed, .cancelled:
                self?.close()
            default:
                break
            }
        }
        connection.start(queue: queue)
        receiveHeader()
    }

    func close() {
        guard !finished else { return }
        finished = true
        connection.cancel()
        onEvent(.finished(id))
    }

    // MARK: - 请求

    private func receiveHeader() {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 64 * 1024) { [weak self] data, _, isComplete, error in
            guard let self else { return }
            if let data, !data.isEmpty {
                self.headerBuffer.append(data)
                if let range = self.headerBuffer.range(of: Data("\r\n\r\n".utf8)) {
                    let headerData = self.headerBuffer.subdata(in: 0..<range.lowerBound)
                    let rest = self.headerBuffer.count > range.upperBound
                        ? self.headerBuffer.subdata(in: range.upperBound..<self.headerBuffer.count)
                        : Data()
                    guard let request = HTTPRequest(headerData: headerData) else {
                        self.respond(400, "请求格式不正确")
                        return
                    }
                    self.handle(request, rest: rest)
                    return
                }
                if self.headerBuffer.count > 96 * 1024 {
                    self.respond(431, "请求头过大")
                    return
                }
            }
            if isComplete || error != nil {
                self.close()
                return
            }
            self.receiveHeader()
        }
    }

    private func handle(_ request: HTTPRequest, rest: Data) {
        switch (request.method, request.path) {
                case ("GET", "/"), ("GET", "/index.html"):
            respond(200, WebPage.index(deviceName: NetInfo.deviceName), contentType: "text/html; charset=utf-8")
        case ("GET", "/api/list"):
            respondJSON(listPayload(request.query["path"] ?? ""))
        case ("GET", "/download"):
            download(request.query["path"] ?? "")
        case ("POST", "/upload"):
            upload(request, rest: rest)
        case ("POST", "/api/mkdir"):
            makeDirectory(request, rest: rest)
        case ("GET", "/favicon.ico"):
            respond(204, "")
        default:
            respond(404, "没有这个页面")
        }
    }

    // MARK: - 路由实现

    private func listPayload(_ relative: String) -> Data {
        let directory = AppPaths.url(for: relative)
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: directory.path, isDirectory: &isDirectory),
              isDirectory.boolValue
        else {
            return Data("{\"error\":\"路径不存在\"}".utf8)
        }

        let entries = FileEntry.load(in: directory)
        let items: [[String: Any]] = entries.map { entry in
            [
                "name": entry.name,
                "path": entry.relativePath,
                "dir": entry.isDirectory,
                "size": entry.size,
                "sizeText": AppPaths.sizeText(entry.size),
                "date": FileEntry.dateFormatter.string(from: entry.modified),
            ]
        }
        let payload: [String: Any] = [
            "path": AppPaths.relativePath(of: directory),
            "parent": AppPaths.relativePath(of: directory.deletingLastPathComponent()),
            "items": items,
        ]
        return (try? JSONSerialization.data(withJSONObject: payload)) ?? Data("{}".utf8)
    }

    private func download(_ relative: String) {
        let url = AppPaths.url(for: relative)
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory),
              !isDirectory.boolValue,
              let handle = try? FileHandle(forReadingFrom: url)
        else {
            respond(404, "文件不存在")
            return
        }
        onEvent(.downloaded(url.lastPathComponent))

        let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        let escaped = url.lastPathComponent.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? "file"
        var head = "HTTP/1.1 200 OK\r\n"
        head += "Content-Type: application/octet-stream\r\n"
        head += "Content-Length: \(size)\r\n"
        head += "Content-Disposition: attachment; filename*=UTF-8''\(escaped)\r\n"
        head += "Connection: close\r\n\r\n"

        connection.send(
            content: Data(head.utf8),
            isComplete: false,
            completion: .contentProcessed { [weak self] error in
                guard error == nil else {
                    try? handle.close()
                    self?.close()
                    return
                }
                self?.sendChunk(handle)
            }
        )
    }

    private func sendChunk(_ handle: FileHandle) {
        let read: Data? = (try? handle.read(upToCount: 256 * 1024)) ?? nil
        guard let read, !read.isEmpty else {
            try? handle.close()
            connection.send(content: nil, isComplete: true, completion: .contentProcessed { [weak self] _ in
                self?.close()
            })
            return
        }
        connection.send(
            content: read,
            isComplete: false,
            completion: .contentProcessed { [weak self] error in
                if error != nil {
                    try? handle.close()
                    self?.close()
                } else {
                    self?.sendChunk(handle)
                }
            }
        )
    }

    private func upload(_ request: HTTPRequest, rest: Data) {
        guard let boundary = request.boundary else {
            respond(400, "缺少 multipart 边界")
            return
        }
        let folder = AppPaths.url(for: request.query["path"] ?? "")
        let parser = MultipartParser(boundary: boundary, destination: folder)
        parser.feed(rest)

        drainBody(shouldStop: { parser.finished || parser.errorText != nil }) { data in
            parser.feed(data)
        } completion: { [weak self] in
            guard let self else { return }
            parser.close()
            if let errorText = parser.errorText {
                self.respond(500, errorText)
            } else if parser.finished {
                self.onEvent(.uploaded(parser.savedNames))
                self.respondPage(title: "上传完成", message: "已收到 \(parser.savedNames.count) 个文件")
            } else {
                self.respond(400, "上传中断")
            }
        }
    }

    private func makeDirectory(_ request: HTTPRequest, rest: Data) {
        guard let name = request.query["name"], !name.isEmpty else {
            respond(400, "缺少文件夹名")
            return
        }
        let parent = AppPaths.url(for: request.query["path"] ?? "")
        let target = parent.appendingPathComponent(AppPaths.sanitizedName(name))
        do {
            try FileManager.default.createDirectory(at: target, withIntermediateDirectories: true)
            respond(200, "ok")
        } catch {
            respond(500, error.localizedDescription)
        }
    }

    // MARK: - 收包与回包

    private func drainBody(
        shouldStop: @escaping () -> Bool,
        onData: @escaping (Data) -> Void,
        completion: @escaping () -> Void
    ) {
        if shouldStop() {
            completion()
            return
        }
        connection.receive(minimumIncompleteLength: 1, maximumLength: 512 * 1024) { [weak self] data, _, isComplete, error in
            guard let self else { return }
            if let data, !data.isEmpty { onData(data) }
            if shouldStop() || isComplete || error != nil {
                completion()
            } else {
                self.drainBody(shouldStop: shouldStop, onData: onData, completion: completion)
            }
        }
    }

    private func respond(_ code: Int, _ text: String, contentType: String = "text/plain; charset=utf-8") {
        respond(code, Data(text.utf8), contentType: contentType)
    }

    private func respondJSON(_ body: Data) {
        respond(200, body, contentType: "application/json; charset=utf-8")
    }

    private func respond(_ code: Int, _ body: Data, contentType: String) {
        var head = "HTTP/1.1 \(code) \(HTTPStatus.text(code))\r\n"
        head += "Content-Type: \(contentType)\r\n"
        head += "Content-Length: \(body.count)\r\n"
        head += "Cache-Control: no-store\r\n"
        head += "Connection: close\r\n\r\n"

        var payload = Data(head.utf8)
        payload.append(body)
        connection.send(content: payload, isComplete: true, completion: .contentProcessed { [weak self] _ in
            self?.close()
        })
    }

    private func respondPage(title: String, message: String) {
        let html = WebPage.message(title: title, message: message)
        respond(200, Data(html.utf8), contentType: "text/html; charset=utf-8")
    }
}

import Foundation

/// 已保存的电脑列表。密码存 Keychain，按 connection.id 作为 account。
@MainActor
final class ConnectionStore: ObservableObject {
    @Published private(set) var items: [SMBConnection] = []

    private let defaultsKey = "lanfile.connections"

    init() {
        load()
    }

    func password(for connection: SMBConnection) -> String {
        Keychain.get(connection.id.uuidString) ?? ""
    }

    @discardableResult
    func upsert(_ connection: SMBConnection, password: String?) -> SMBConnection {
        var conn = connection
        if let index = items.firstIndex(where: { $0.id == conn.id }) {
            items[index] = conn
        } else {
            conn.id = UUID()
            items.append(conn)
        }
        if let password {
            Keychain.set(password, for: conn.id.uuidString)
        }
        save()
        return conn
    }

    func remove(_ connection: SMBConnection) {
        items.removeAll { $0.id == connection.id }
        Keychain.delete(connection.id.uuidString)
        save()
    }

    func move(from: IndexSet, to: Int) {
        items.move(fromOffsets: from, toOffset: to)
        save()
    }

    private func load() {
        guard let data = UserDefaults.standard.data(forKey: defaultsKey),
              let decoded = try? JSONDecoder().decode([SMBConnection].self, from: data)
        else { return }
        items = decoded
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(items) else { return }
        UserDefaults.standard.set(data, forKey: defaultsKey)
    }
}

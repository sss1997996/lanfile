import SwiftUI

struct ShareItem: Identifiable {
    let name: String
    let comment: String
    var id: String { name }
}

@MainActor
final class AddConnectionModel: ObservableObject {
    @Published var shares: [ShareItem] = []
    @Published var busy = false
    @Published var error: String?

    private let service = SMBService()

    /// 只连到电脑（不进共享），把共享名全列出来。
    func loadShares(connection: SMBConnection, password: String) async {
        busy = true
        error = nil
        defer { busy = false }
        do {
            try await service.prepare(connection, password: password)
            let list = try await service.listShares()
            shares = list.map { ShareItem(name: $0.name, comment: $0.comment) }
            if shares.isEmpty {
                error = "这台电脑没有列出任何共享，请直接在「共享名」里填写名称"
            }
        } catch {
            self.error = SMBFailure.describe(error)
        }
    }

    /// 用指定共享名试连，成功后回调。
    func open(connection: SMBConnection, password: String, share: String) async -> Bool {
        busy = true
        error = nil
        defer { busy = false }
        do {
            try await service.prepare(connection, password: password)
            try await service.openShare(share)
            service.close()
            return true
        } catch {
            self.error = SMBFailure.describe(error)
            return false
        }
    }
}

@MainActor
struct AddConnectionView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var store: ConnectionStore

    let initial: SMBConnection?
    let onConnected: (SMBConnection, String, String) -> Void

    @StateObject private var model = AddConnectionModel()
    @State private var name = ""
    @State private var host = ""
    @State private var share = ""
    @State private var username = ""
    @State private var password = ""
    @State private var domain = "WORKGROUP"
    @State private var loaded = false

    init(initial: SMBConnection?, onConnected: @escaping (SMBConnection, String, String) -> Void) {
        self.initial = initial
        self.onConnected = onConnected
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("名称（可选）", text: $name)
                    TextField("地址，如 192.168.1.10", text: $host)
                        .keyboardType(.numbersAndPunctuation)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                } header: {
                    Text("电脑")
                } footer: {
                    Text("在电脑上按 Win+R 输入 cmd，执行 ipconfig，看「IPv4 地址」。")
                }

                Section {
                    TextField("用户名", text: $username)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    SecureField("密码", text: $password)
                    TextField("域", text: $domain)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                } header: {
                    Text("登录账户")
                } footer: {
                    Text("必须是电脑上设置了密码的账户。Windows 10/11 默认禁止访客免密登录。")
                }

                Section {
                    TextField("共享名（留空可自动列出）", text: $share)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    Button {
                        Task {
                            let conn = makeConnection(share: "")
                            await model.loadShares(connection: conn, password: password)
                        }
                    } label: {
                        Label("列出电脑上的共享", systemImage: "list.bullet.rectangle")
                    }
                    .disabled(busy || host.trimmingCharacters(in: .whitespaces).isEmpty)
                } header: {
                    Text("共享文件夹")
                }

                if !model.shares.isEmpty {
                    Section("点击选择一个共享") {
                        ForEach(model.shares) { item in
                            Button {
                                Task { await connect(share: item.name) }
                            } label: {
                                HStack {
                                    Image(systemName: "externaldrive.connected.to.line.below")
                                        .foregroundStyle(.blue)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(item.name).foregroundStyle(.primary)
                                        if !item.comment.isEmpty {
                                            Text(item.comment)
                                                .font(.caption)
                                                .foregroundStyle(.secondary)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                if let error = model.error {
                    Section {
                        Text(error)
                            .font(.callout)
                            .foregroundStyle(.red)
                    }
                }

                Section {
                    Text("先在 Windows 上：设置 → 网络和共享中心 → 高级共享设置 → 打开「文件和打印机共享」；右键要共享的文件夹 → 属性 → 共享 → 高级共享 → 勾选「共享此文件夹」。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle(initial == nil ? "添加电脑" : "编辑电脑")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("连接") {
                        Task { await connect(share: share.trimmingCharacters(in: .whitespaces)) }
                    }
                    .disabled(busy || host.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .overlay {
                if busy {
                    ProgressView("连接中…")
                        .padding(24)
                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
                }
            }
            .onAppear(perform: prefill)
        }
    }

    private var busy: Bool { model.busy }

    private func prefill() {
        guard !loaded else { return }
        loaded = true
        guard let initial else { return }
        name = initial.name
        host = initial.host
        share = initial.share
        username = initial.username
        domain = initial.domain
        password = store.password(for: initial)
    }

    private func makeConnection(share value: String) -> SMBConnection {
        var conn = initial ?? SMBConnection()
        conn.name = name.trimmingCharacters(in: .whitespaces)
        conn.host = host.trimmingCharacters(in: .whitespaces)
        conn.share = value
        conn.username = username.trimmingCharacters(in: .whitespaces)
        conn.domain = domain.trimmingCharacters(in: .whitespaces).isEmpty
            ? "WORKGROUP"
            : domain.trimmingCharacters(in: .whitespaces)
        return conn
    }

    private func connect(share value: String) async {
        guard !value.isEmpty else {
            model.error = "请填写共享名，或点「列出电脑上的共享」选一个"
            return
        }
        var conn = makeConnection(share: value)
        let ok = await model.open(connection: conn, password: password, share: value)
        guard ok else { return }
        conn = store.upsert(conn, password: password)
        onConnected(conn, password, value)
        dismiss()
    }
}

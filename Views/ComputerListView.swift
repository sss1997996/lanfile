import SwiftUI

/// 添加/编辑电脑用的草稿包装，让同一个 sheet 复用。
struct ConnectionDraft: Identifiable {
    let initial: SMBConnection?
    var id: String { initial?.id.uuidString ?? "new-\(UUID().uuidString)" }
}

@MainActor
struct ComputerListView: View {
    @EnvironmentObject private var store: ConnectionStore

    @State private var browse: ActiveSession?
    @State private var pendingSession: ActiveSession?
    @State private var draft: ConnectionDraft?
    @State private var scanning = false
    @State private var found: [String] = []
    @State private var scanError: String?
    @State private var pendingHost: String?

    var body: some View {
        NavigationStack {
            List {
                if store.items.isEmpty {
                    Section {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("还没有添加电脑")
                                .font(.headline)
                            Text("电脑和手机连同一个 Wi-Fi，先在电脑上开启「文件和打印机共享」，再在这里填电脑的 IP，就能直接浏览、下载、上传文件。")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 6)
                    }
                } else {
                    Section("已保存的电脑") {
                        ForEach(store.items) { connection in
                            Button {
                                open(connection)
                            } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: "desktopcomputer")
                                        .font(.system(size: 20))
                                        .foregroundStyle(.blue)
                                        .frame(width: 26)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(connection.displayName)
                                            .foregroundStyle(.primary)
                                        Text(connection.subtitle)
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    Image(systemName: "chevron.right")
                                        .font(.caption)
                                        .foregroundStyle(.tertiary)
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .contextMenu {
                                Button {
                                    draft = ConnectionDraft(initial: connection)
                                } label: {
                                    Label("编辑", systemImage: "pencil")
                                }
                                Button(role: .destructive) {
                                    store.remove(connection)
                                } label: {
                                    Label("删除", systemImage: "trash")
                                }
                            }
                        }
                    }
                }

                if scanning || !found.isEmpty {
                    Section {
                        if scanning {
                            HStack(spacing: 10) {
                                ProgressView()
                                Text("正在搜索同一 Wi-Fi 下的电脑…")
                                    .foregroundStyle(.secondary)
                            }
                        }
                        ForEach(found, id: \.self) { host in
                            Button {
                                pendingHost = host
                                draft = ConnectionDraft(initial: hostDraft(host))
                            } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: "wifi.router")
                                        .foregroundStyle(.green)
                                        .frame(width: 26)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(host).foregroundStyle(.primary)
                                        Text("发现可用的文件共享端口")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    Image(systemName: "plus.circle")
                                        .foregroundStyle(.blue)
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    } header: {
                        Text("局域网设备")
                    } footer: {
                        if let scanError {
                            Text(scanError).foregroundStyle(.orange)
                        }
                    }
                }
            }
            .navigationTitle("电脑文件")
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button {
                        Task { await scan() }
                    } label: {
                        Image(systemName: "dot.radiowaves.left.and.right")
                    }
                    .disabled(scanning)
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        pendingHost = nil
                        draft = ConnectionDraft(initial: nil)
                    } label: {
                        Image(systemName: "plus")
                    }
                }
            }
            .sheet(item: $draft, onDismiss: presentPending) { item in
                AddConnectionView(initial: item.initial) { connection, password, share in
                    pendingSession = ActiveSession(
                        connection: connection, password: password, share: share
                    )
                }
            }
            .fullScreenCover(item: $browse) { active in
                NavigationStack {
                    RemoteBrowserView(session: active)
                }
            }
        }
    }

    private func hostDraft(_ host: String) -> SMBConnection {
        var conn = SMBConnection()
        conn.host = host
        return conn
    }

    private func presentPending() {
        guard let pending = pendingSession else { return }
        pendingSession = nil
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
            browse = pending
        }
    }

    private func open(_ connection: SMBConnection) {
        guard !connection.share.isEmpty else {
            draft = ConnectionDraft(initial: connection)
            return
        }
        browse = ActiveSession(
            connection: connection,
            password: store.password(for: connection),
            share: connection.share
        )
    }

    private func scan() async {
        scanning = true
        found = []
        scanError = nil
        let hosts = await LANScanner.scanLocalNetwork()
        found = hosts
        scanning = false
        if hosts.isEmpty {
            scanError = NetInfo.wifiAddress == nil
                ? "手机没有连上 Wi-Fi"
                : "当前网段内没有发现开放文件共享的电脑，可手动填写 IP"
        }
    }
}

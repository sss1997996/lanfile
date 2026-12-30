import SwiftUI

@MainActor
struct SettingsView: View {
    @EnvironmentObject private var server: HTTPServer
    @State private var portText = ""
    @State private var toast: String?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack {
                        Text("端口")
                        Spacer()
                        TextField("8080", text: $portText)
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.trailing)
                            .frame(width: 90)
                    }
                    Button("应用端口") { applyPort() }
                    Text("如果 8080 被别的应用占用，可以换成 8081、9000 之类。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } header: {
                    Text("电脑访问服务")
                }

                Section("存储") {
                    InfoRow(title: "文件位置", value: "「文件」App → 我的 iPhone → 局域文件")
                    InfoRow(title: "可用空间", value: AppPaths.sizeText(AppPaths.freeSpace()))
                    InfoRow(title: "文件数量", value: "\(fileCount()) 个")
                }

                Section("维护") {
                    Button("清空预览缓存") { clearPreviewCache() }
                }

                Section {
                    InfoRow(title: "版本", value: "1.0")
                    Text("连电脑走 SMB 共享（和 Windows 资源管理器同一套协议），电脑上不用装任何软件；电脑访问手机走内置的 HTTP 服务。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } header: {
                    Text("关于")
                }
            }
            .navigationTitle("设置")
            .onAppear {
                if portText.isEmpty { portText = String(server.port) }
            }
            .alert("提示", isPresented: Binding(
                get: { toast != nil },
                set: { if !$0 { toast = nil } }
            )) {
                Button("好") { toast = nil }
            } message: {
                Text(toast ?? "")
            }
        }
    }

    private func applyPort() {
        guard let value = UInt16(portText.trimmingCharacters(in: .whitespaces)), value > 1024 else {
            toast = "端口要在 1025 到 65535 之间"
            return
        }
        server.changePort(value)
        toast = "已切换到 \(value) 端口"
    }

    private func fileCount() -> Int {
        var count = 0
        let enumerator = FileManager.default.enumerator(
            at: AppPaths.root,
            includingPropertiesForKeys: [.isRegularFileKey]
        )
        while let url = enumerator?.nextObject() as? URL {
            if (try? url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true {
                count += 1
            }
        }
        return count
    }

    private func clearPreviewCache() {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("SMBPreview")
        try? FileManager.default.removeItem(at: directory)
        toast = "预览缓存已清空"
    }
}

struct InfoRow: View {
    let title: String
    let value: String

    var body: some View {
        HStack {
            Text(title)
            Spacer()
            Text(value)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.trailing)
        }
    }
}

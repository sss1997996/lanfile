import SwiftUI

@MainActor
struct TransferView: View {
    @EnvironmentObject private var server: HTTPServer
    @State private var copied = false

    private var running: Binding<Bool> {
        Binding(
            get: { server.isRunning },
            set: { value in
                if value { server.start() } else { server.stop() }
            }
        )
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Toggle(isOn: running) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("允许电脑访问本机文件")
                            Text(server.isRunning ? "服务已开启" : "服务已关闭")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                } footer: {
                    Text("开启后，同一 Wi-Fi 下的电脑用浏览器就能上传、下载手机里的文件。App 退到后台服务会暂停。")
                }

                if server.isRunning {
                    Section("在电脑浏览器打开") {
                        HStack {
                            Text(server.address)
                                .font(.system(.body, design: .monospaced))
                                .textSelection(.enabled)
                            Spacer()
                            Button {
                                UIPasteboard.general.string = server.address
                                copied = true
                                DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) { copied = false }
                            } label: {
                                Label(copied ? "已复制" : "复制", systemImage: copied ? "checkmark" : "doc.on.doc")
                                    .labelStyle(.titleAndIcon)
                                    .font(.caption)
                            }
                            .buttonStyle(.borderless)
                        }
                        if server.connectedClients > 0 {
                            Label("当前有 \(server.connectedClients) 个连接", systemImage: "dot.radiowaves.left.and.right")
                                .font(.footnote)
                                .foregroundStyle(.green)
                        }
                    }
                }

                Section("电脑上怎么操作") {
                    StepRow(index: 1, text: "确认电脑和手机连的是同一个 Wi-Fi")
                    StepRow(index: 2, text: "在电脑浏览器地址栏输入上面的地址")
                    StepRow(index: 3, text: "页面里可以下载文件到电脑，也可以把电脑文件拖进去传到手机")
                }

                Section {
                    if server.records.isEmpty {
                        Text("还没有传输记录")
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(server.records) { record in
                            HStack(spacing: 10) {
                                Image(systemName: record.kind == .upload ? "arrow.down.circle.fill" : "arrow.up.circle.fill")
                                    .foregroundStyle(record.kind == .upload ? Color.green : Color.blue)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(record.names.joined(separator: "、"))
                                        .lineLimit(2)
                                    Text("\(record.kind == .upload ? "电脑发来" : "电脑取走") · \(Self.timeText(record.date))")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                } header: {
                    HStack {
                        Text("最近传输")
                        Spacer()
                        if !server.records.isEmpty {
                            Button("清空") { server.clearRecords() }
                                .font(.caption)
                        }
                    }
                }
            }
            .navigationTitle("电脑访问")
        }
    }

    static func timeText(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "MM-dd HH:mm"
        return formatter.string(from: date)
    }
}

struct StepRow: View {
    let index: Int
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Text("\(index)")
                .font(.caption.bold())
                .foregroundStyle(.white)
                .frame(width: 20, height: 20)
                .background(Circle().fill(Color.accentColor))
            Text(text)
                .font(.subheadline)
        }
        .padding(.vertical, 2)
    }
}

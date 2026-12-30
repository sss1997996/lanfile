import SwiftUI

@MainActor
struct FileBrowserView: View {
    @State private var stack: [URL] = [AppPaths.root]
    @State private var entries: [FileEntry] = []
    @State private var preview: PreviewTarget?
    @State private var sharing: PreviewTarget?
    @State private var renaming: FileEntry?
    @State private var renameText = ""
    @State private var pendingDelete: FileEntry?

    private var current: URL { stack.last ?? AppPaths.root }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(entries) { entry in
                        Button {
                            open(entry)
                        } label: {
                            row(entry)
                        }
                        .buttonStyle(.plain)
                        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                            Button(role: .destructive) {
                                pendingDelete = entry
                            } label: {
                                Label("删除", systemImage: "trash")
                            }
                            Button {
                                sharing = PreviewTarget(url: entry.url)
                            } label: {
                                Label("分享", systemImage: "square.and.arrow.up")
                            }
                            .tint(.blue)
                        }
                        .contextMenu {
                            if !entry.isDirectory {
                                Button {
                                    preview = PreviewTarget(url: entry.url)
                                } label: {
                                    Label("预览", systemImage: "eye")
                                }
                                Button {
                                    sharing = PreviewTarget(url: entry.url)
                                } label: {
                                    Label("分享 / 发送", systemImage: "square.and.arrow.up")
                                }
                            }
                            Button {
                                renameText = entry.name
                                renaming = entry
                            } label: {
                                Label("重命名", systemImage: "pencil")
                            }
                            Button(role: .destructive) {
                                pendingDelete = entry
                            } label: {
                                Label("删除", systemImage: "trash")
                            }
                        }
                    }
                } footer: {
                    if entries.isEmpty {
                        Text("这里还没有文件。可以在「电脑文件」里下载，或让电脑浏览器上传。")
                    } else {
                        Text("可用空间 \(AppPaths.sizeText(AppPaths.freeSpace()))")
                    }
                }
            }
            .listStyle(.plain)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    if stack.count > 1 {
                        Button {
                            stack.removeLast()
                            reload()
                        } label: {
                            Label("上一级", systemImage: "chevron.left")
                        }
                    }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        reload()
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                }
            }
            .sheet(item: $preview) { target in
                NavigationStack {
                    PreviewView(url: target.url)
                        .navigationTitle(target.url.lastPathComponent)
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar {
                            ToolbarItem(placement: .confirmationAction) {
                                Button("完成") { preview = nil }
                            }
                        }
                }
            }
            .sheet(item: $sharing) { target in
                ShareSheet(items: [target.url])
            }
            .alert("重命名", isPresented: Binding(
                get: { renaming != nil },
                set: { if !$0 { renaming = nil } }
            )) {
                TextField("新名称", text: $renameText)
                Button("取消", role: .cancel) { renaming = nil }
                Button("确定") { commitRename() }
            }
            .alert("删除「\(pendingDelete?.name ?? "")」？", isPresented: Binding(
                get: { pendingDelete != nil },
                set: { if !$0 { pendingDelete = nil } }
            )) {
                Button("取消", role: .cancel) { pendingDelete = nil }
                Button("删除", role: .destructive) { commitDelete() }
            } message: {
                Text("删除后无法恢复。")
            }
            .onAppear(perform: reload)
        }
    }

    private var title: String {
        current.lastPathComponent.isEmpty ? "本机文件" : current.lastPathComponent
    }

    private func open(_ entry: FileEntry) {
        if entry.isDirectory {
            stack.append(entry.url)
            reload()
        } else {
            preview = PreviewTarget(url: entry.url)
        }
    }

    private func reload() {
        entries = FileEntry.load(in: current)
    }

    private func commitRename() {
        guard let entry = renaming else { return }
        let name = AppPaths.sanitizedName(renameText)
        renaming = nil
        guard !name.isEmpty, name != entry.name else { return }
        let target = entry.url.deletingLastPathComponent().appendingPathComponent(name)
        try? FileManager.default.moveItem(at: entry.url, to: target)
        reload()
    }

    private func commitDelete() {
        guard let entry = pendingDelete else { return }
        pendingDelete = nil
        try? FileManager.default.removeItem(at: entry.url)
        reload()
    }

    private func row(_ entry: FileEntry) -> some View {
        HStack(spacing: 12) {
            Image(systemName: entry.iconName)
                .font(.system(size: 20))
                .foregroundStyle(entry.iconColor)
                .frame(width: 26)
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.name)
                    .lineLimit(1)
                    .foregroundStyle(.primary)
                Text(entry.subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if entry.isDirectory {
                Image(systemName: "chevron.right")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
        }
        .contentShape(Rectangle())
    }
}

/// 系统分享面板，用来把文件发到微信、邮件、AirDrop 等。
struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

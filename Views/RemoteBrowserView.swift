import SwiftUI
import UniformTypeIdentifiers

struct TransferProgress {
    var title: String
    var sent: Int64
    var total: Int64

    var fraction: Double {
        guard total > 0 else { return 0 }
        return min(1, Double(sent) / Double(total))
    }

    var detail: String {
        if total > 0 {
            return "\(AppPaths.sizeText(sent)) / \(AppPaths.sizeText(total))"
        }
        return AppPaths.sizeText(sent)
    }
}

@MainActor
final class RemoteBrowserModel: ObservableObject {
    @Published var stack: [String] = ["/"]
    @Published var items: [RemoteItem] = []
    @Published var loading = false
    @Published var error: String?
    @Published var progress: TransferProgress?
    @Published var previewTarget: PreviewTarget?
    @Published var toast: String?

    let session: ActiveSession
    private let service = SMBService()
    private var connected = false

    init(session: ActiveSession) {
        self.session = session
    }

    var path: String { stack.last ?? "/" }
    var canGoBack: Bool { stack.count > 1 }

    func start() async {
        guard !connected else { return }
        loading = true
        error = nil
        do {
            try await service.prepare(session.connection, password: session.password)
            try await service.openShare(session.share)
            connected = true
            loading = false
            await load()
        } catch {
            loading = false
            self.error = SMBFailure.describe(error)
        }
    }

    func stop() {
        connected = false
        service.close()
    }

    func load() async {
        loading = true
        defer { loading = false }
        do {
            items = try await service.list(path)
            error = nil
        } catch {
            items = []
            self.error = SMBFailure.describe(error)
        }
    }

    func enter(_ item: RemoteItem) async {
        guard item.isDirectory else { return }
        stack.append(item.path)
        await load()
    }

    func goBack() async {
        guard canGoBack else { return }
        stack.removeLast()
        await load()
    }

    func open(_ item: RemoteItem) async {
        guard !item.isDirectory else { return }
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("SMBPreview", isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let destination = directory.appendingPathComponent(item.name)
        try? FileManager.default.removeItem(at: destination)

        progress = TransferProgress(title: "正在打开 \(item.name)", sent: 0, total: item.size)
        do {
            try await service.download(path: item.path, to: destination) { [weak self] sent, total -> Bool in
                Task { @MainActor in
                    self?.progress = TransferProgress(title: "正在打开 \(item.name)", sent: sent, total: total)
                }
                return true
            }
            progress = nil
            previewTarget = PreviewTarget(url: destination)
        } catch {
            progress = nil
            self.error = SMBFailure.describe(error)
        }
    }

    func saveToPhone(_ item: RemoteItem) async {
        guard let destination = AppPaths.uniqueURL(named: item.name, in: AppPaths.root) else {
            error = "保存失败：文件名冲突过多"
            return
        }
        progress = TransferProgress(title: "正在保存 \(item.name)", sent: 0, total: item.size)
        do {
            try await service.download(path: item.path, to: destination) { [weak self] sent, total -> Bool in
                Task { @MainActor in
                    self?.progress = TransferProgress(title: "正在保存 \(item.name)", sent: sent, total: total)
                }
                return true
            }
            progress = nil
            toast = "已保存到「本机文件」：\(destination.lastPathComponent)"
        } catch {
            progress = nil
            self.error = SMBFailure.describe(error)
        }
    }

    func upload(_ urls: [URL], to folder: String) async {
        for url in urls {
            let accessed = url.startAccessingSecurityScopedResource()
            defer { if accessed { url.stopAccessingSecurityScopedResource() } }

            let name = AppPaths.sanitizedName(url.lastPathComponent)
            guard !name.isEmpty else { continue }
            let remotePath = SMBPath.join(folder, name)
            let localSize = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0

            progress = TransferProgress(title: "正在上传 \(name)", sent: 0, total: Int64(localSize))
            do {
                try await service.upload(from: url, toPath: remotePath) { [weak self] sent -> Bool in
                    Task { @MainActor in
                        self?.progress = TransferProgress(
                            title: "正在上传 \(name)", sent: sent, total: Int64(localSize)
                        )
                    }
                    return true
                }
            } catch {
                progress = nil
                self.error = SMBFailure.describe(error)
                return
            }
        }
        progress = nil
        toast = "上传完成"
        await load()
    }

    func makeFolder(named rawName: String) async {
        let name = AppPaths.sanitizedName(rawName)
        guard !name.isEmpty else { return }
        do {
            try await service.createDirectory(at: SMBPath.join(path, name))
            await load()
        } catch {
            self.error = SMBFailure.describe(error)
        }
    }

    func delete(_ item: RemoteItem) async {
        do {
            try await service.remove(at: item.path, isDirectory: item.isDirectory)
            await load()
            toast = "已删除 \(item.name)"
        } catch {
            self.error = SMBFailure.describe(error)
        }
    }
}

@MainActor
struct RemoteBrowserView: View {
    @Environment(\.dismiss) private var dismiss
    @StateObject private var model: RemoteBrowserModel

    @State private var showImporter = false
    @State private var showNewFolder = false
    @State private var newFolderName = ""
    @State private var pendingDelete: RemoteItem?

    init(session: ActiveSession) {
        _model = StateObject(wrappedValue: RemoteBrowserModel(session: session))
    }

    var body: some View {
        List {
            if let error = model.error {
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        Label("连接出问题", systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.orange)
                        Text(error).font(.callout)
                        Button("重试") { Task { await model.start() } }
                        Button("返回") { dismiss() }
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 4)
                }
            }

            Section {
                ForEach(model.items) { item in
                    Button {
                        if item.isDirectory {
                            Task { await model.enter(item) }
                        } else {
                            Task { await model.open(item) }
                        }
                    } label: {
                        row(item)
                    }
                    .buttonStyle(.plain)
                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                        Button(role: .destructive) {
                            pendingDelete = item
                        } label: {
                            Label("删除", systemImage: "trash")
                        }
                        if !item.isDirectory {
                            Button {
                                Task { await model.saveToPhone(item) }
                            } label: {
                                Label("保存", systemImage: "arrow.down.circle")
                            }
                            .tint(.blue)
                        }
                    }
                }
            } footer: {
                if model.items.isEmpty && !model.loading && model.error == nil {
                    Text("这个文件夹是空的")
                }
            }
        }
        .listStyle(.plain)
        .navigationTitle(SMBPath.lastComponent(model.path))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarLeading) {
                if model.canGoBack {
                    Button {
                        Task { await model.goBack() }
                    } label: {
                        Label("上一级", systemImage: "chevron.left")
                    }
                } else {
                    Button("关闭") { dismiss() }
                }
            }
            ToolbarItemGroup(placement: .navigationBarTrailing) {
                Button {
                    showImporter = true
                } label: {
                    Image(systemName: "square.and.arrow.up.on.square")
                }
                Menu {
                    Button {
                        newFolderName = ""
                        showNewFolder = true
                    } label: {
                        Label("新建文件夹", systemImage: "folder.badge.plus")
                    }
                    Button {
                        Task { await model.load() }
                    } label: {
                        Label("刷新", systemImage: "arrow.clockwise")
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
            }
        }
        .overlay(alignment: .bottom) {
            if let progress = model.progress {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(progress.title).font(.subheadline).lineLimit(1)
                        Spacer()
                        Text(progress.detail).font(.caption).foregroundStyle(.secondary)
                    }
                    ProgressView(value: progress.fraction)
                }
                .padding(14)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14))
                .padding()
            }
        }
        .overlay {
            if model.loading && model.items.isEmpty {
                ProgressView("读取中…")
            }
        }
        .task { await model.start() }
        .onDisappear { model.stop() }
        .sheet(item: $model.previewTarget) { target in
            NavigationStack {
                PreviewView(url: target.url)
                    .navigationTitle(target.url.lastPathComponent)
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("完成") { model.previewTarget = nil }
                        }
                    }
            }
        }
        .fileImporter(
            isPresented: $showImporter,
            allowedContentTypes: [.item],
            allowsMultipleSelection: true
        ) { result in
            if case .success(let urls) = result {
                let folder = model.path
                Task { await model.upload(urls, to: folder) }
            }
        }
        .alert("新建文件夹", isPresented: $showNewFolder) {
            TextField("文件夹名称", text: $newFolderName)
            Button("取消", role: .cancel) {}
            Button("创建") {
                let name = newFolderName
                Task { await model.makeFolder(named: name) }
            }
        }
        .alert("删除「\(pendingDelete?.name ?? "")」？", isPresented: Binding(
            get: { pendingDelete != nil },
            set: { if !$0 { pendingDelete = nil } }
        )) {
            Button("取消", role: .cancel) { pendingDelete = nil }
            Button("删除", role: .destructive) {
                if let item = pendingDelete {
                    Task { await model.delete(item) }
                }
                pendingDelete = nil
            }
        } message: {
            Text("删除后无法恢复。")
        }
        .alert("提示", isPresented: Binding(
            get: { model.toast != nil },
            set: { if !$0 { model.toast = nil } }
        )) {
            Button("好") { model.toast = nil }
        } message: {
            Text(model.toast ?? "")
        }
    }

    private func row(_ item: RemoteItem) -> some View {
        HStack(spacing: 12) {
            Image(systemName: item.iconName)
                .font(.system(size: 20))
                .foregroundStyle(item.iconColor)
                .frame(width: 26)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.name)
                    .lineLimit(1)
                    .foregroundStyle(.primary)
                Text(item.subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if item.isDirectory {
                Image(systemName: "chevron.right")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
        }
        .contentShape(Rectangle())
    }
}

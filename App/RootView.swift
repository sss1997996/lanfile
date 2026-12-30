import SwiftUI

@MainActor
struct RootView: View {
    @EnvironmentObject private var server: HTTPServer
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        TabView {
            ComputerListView()
                .tabItem { Label("电脑文件", systemImage: "desktopcomputer") }

            FileBrowserView()
                .tabItem { Label("本机", systemImage: "folder") }

            TransferView()
                .tabItem { Label("电脑访问", systemImage: "wifi") }

            SettingsView()
                .tabItem { Label("设置", systemImage: "gearshape") }
        }
        .onChange(of: scenePhase) { phase in
            // App 进入后台后进程会被挂起，HTTP 服务随之失效。
            if phase == .background {
                server.stop()
            }
        }
    }
}

#Preview {
    RootView()
        .environmentObject(HTTPServer(root: AppPaths.root))
        .environmentObject(ConnectionStore())
}

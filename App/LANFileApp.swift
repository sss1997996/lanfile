import SwiftUI

@main
struct LANFileApp: App {
    @StateObject private var server = HTTPServer(root: AppPaths.root)
    @StateObject private var connections = ConnectionStore()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(server)
                .environmentObject(connections)
        }
    }
}

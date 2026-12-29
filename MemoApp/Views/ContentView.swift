import SwiftUI
import SwiftData

/// 根视图：四个 Tab —— 记录、智能文件夹、保险库、我的。
/// 搜索页从首页搜索框进入，编辑页由列表点开或新建进入。
struct ContentView: View {
    @Environment(\.modelContext) private var modelContext

    var body: some View {
        TabView {
            HomeView()
                .tabItem { Label("记录", systemImage: "note.text") }

            SmartFoldersView()
                .tabItem { Label("智能文件夹", systemImage: "folder") }

            VaultView()
                .tabItem { Label("保险库", systemImage: "lock.shield") }

            ProfileView()
                .tabItem { Label("我的", systemImage: "person.crop.circle") }
        }
        .tint(Theme.primary)
        .task {
            SeedData.insertIfNeeded(context: modelContext)
        }
    }
}

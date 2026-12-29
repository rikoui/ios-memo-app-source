import SwiftUI
import SwiftData

/// App 入口。
///
/// 第一版使用本地 SwiftData 存储，尚未启用 CloudKit 同步；
/// 启用方法见 README 的“已知限制”一节。
@main
struct MemoApp: App {
    /// 全局数据容器：普通笔记、保存的搜索与保险库条目共用一个本地库，
    /// 但保险库中的用户名与密码只以 AES-GCM 密文形式落库（见 VaultCrypto）。
    private let modelContainer: ModelContainer = {
        let schema = Schema([
            Note.self,
            SavedSearch.self,
            Credential.self
        ])
        let configuration = ModelConfiguration(
            schema: schema,
            isStoredInMemoryOnly: false
        )
        do {
            return try ModelContainer(for: schema, configurations: [configuration])
        } catch {
            fatalError("无法创建数据容器：\(error)")
        }
    }()

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
        .modelContainer(modelContainer)
    }
}

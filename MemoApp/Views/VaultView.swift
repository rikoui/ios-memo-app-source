import SwiftUI
import SwiftData
import LocalAuthentication
import UIKit

/// 账号密码保险库。
///
/// 安全约定：
/// - 进入先锁定，用 Face ID / Touch ID / 设备密码解锁（LocalAuthentication）；
/// - 列表只按服务名、网址、标签搜索，密码与用户名不参与搜索；
/// - 用户名与密码默认掩码，点“查看”才解密显示；
/// - 复制密码时给剪贴板设置 30 秒过期；
/// - 手动锁定或切到后台立即重新锁定，并清空已解密的缓存。
struct VaultView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.scenePhase) private var scenePhase
    @Query(sort: \Credential.service) private var credentials: [Credential]

    @State private var isUnlocked = false
    @State private var isAuthenticating = false
    @State private var authError: String?
    @State private var searchText = ""
    /// 已解密并正在显示的条目 id -> (用户名, 密码)，锁定即清空。
    @State private var revealed: [UUID: (username: String, password: String)] = [:]
    @State private var editingCredential: Credential?
    @State private var isAddingCredential = false
    @State private var toastMessage: String?

    private var visibleCredentials: [Credential] {
        let query = searchText.trimmingCharacters(in: .whitespaces).lowercased()
        guard !query.isEmpty else { return credentials }
        return credentials.filter { credential in
            credential.service.lowercased().contains(query)
                || credential.url.lowercased().contains(query)
                || credential.tags.contains { $0.lowercased().contains(query) }
        }
    }

    var body: some View {
        NavigationStack {
            Group {
                if isUnlocked {
                    unlockedContent
                } else {
                    lockedContent
                }
            }
            .navigationTitle("保险库")
            .toolbar {
                if isUnlocked {
                    ToolbarItem(placement: .topBarLeading) {
                        Button {
                            lock()
                        } label: {
                            Label("锁定", systemImage: "lock")
                        }
                    }
                    ToolbarItem(placement: .topBarTrailing) {
                        Button {
                            isAddingCredential = true
                        } label: {
                            Image(systemName: "plus")
                        }
                        .accessibilityLabel("新增账号")
                    }
                }
            }
            .sheet(isPresented: $isAddingCredential) {
                NavigationStack {
                    CredentialEditorView(credential: nil)
                }
            }
            .sheet(item: $editingCredential) { credential in
                NavigationStack {
                    CredentialEditorView(credential: credential)
                }
            }
            .overlay(alignment: .bottom) {
                if let toastMessage {
                    Text(toastMessage)
                        .font(.subheadline)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(Color.black.opacity(0.8))
                        .foregroundStyle(.white)
                        .clipShape(Capsule())
                        .padding(.bottom, 24)
                        .transition(.opacity)
                }
            }
            .onChange(of: scenePhase) { _, newPhase in
                if newPhase != .active {
                    lock()
                }
            }
        }
    }

    // MARK: - 锁定页

    private var lockedContent: some View {
        VStack(spacing: 20) {
            Spacer()
            ZStack {
                Circle()
                    .fill(Theme.primary)
                    .frame(width: 96, height: 96)
                Image(systemName: "lock.shield.fill")
                    .font(.system(size: 44))
                    .foregroundStyle(Theme.accent)
            }
            Text("账号密码保险库")
                .font(.title2.bold())
            Text("密码加密存储，只按服务名、网址和标签搜索，\n密码本身不会进入任何搜索索引。")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            if let authError {
                Text(authError)
                    .font(.subheadline)
                    .foregroundStyle(.red)
                    .multilineTextAlignment(.center)
            }
            Button {
                Task { await authenticate() }
            } label: {
                Label(isAuthenticating ? "正在验证…" : "用 Face ID 解锁",
                      systemImage: "faceid")
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
            }
            .buttonStyle(.borderedProminent)
            .tint(Theme.primary)
            .disabled(isAuthenticating)
            .padding(.horizontal, 40)
            Spacer()
        }
        .padding()
    }

    // MARK: - 解锁后列表

    private var unlockedContent: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                TextField("按服务名、网址或标签搜索", text: $searchText)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(Color(.secondarySystemBackground))
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .padding(.horizontal)
            .padding(.top, 8)

            if visibleCredentials.isEmpty {
                ContentUnavailableView(
                    credentials.isEmpty ? "还没有账号" : "没有匹配的账号",
                    systemImage: "key",
                    description: Text(credentials.isEmpty
                        ? "点右上角 + 添加第一个账号。"
                        : "换个服务名或标签试试。")
                )
            } else {
                List {
                    ForEach(visibleCredentials) { credential in
                        credentialRow(credential)
                            .swipeActions(edge: .trailing) {
                                Button(role: .destructive) {
                                    modelContext.delete(credential)
                                    revealed[credential.id] = nil
                                    try? modelContext.save()
                                } label: {
                                    Label("删除", systemImage: "trash")
                                }
                                Button {
                                    editingCredential = credential
                                } label: {
                                    Label("编辑", systemImage: "pencil")
                                }
                                .tint(Theme.primary)
                            }
                    }
                }
                .listStyle(.plain)
            }
        }
    }

    private func credentialRow(_ credential: Credential) -> some View {
        let secret = revealed[credential.id]
        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(credential.service)
                    .font(.headline)
                Spacer()
                ForEach(credential.tags.prefix(2), id: \.self) { tag in
                    TagBadge(tag: tag)
                }
            }
            if !credential.url.isEmpty {
                Text(credential.url)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("用户名：\(secret?.username ?? "••••••••")")
                        .font(.subheadline)
                    Text("密码：\(secret?.password ?? "••••••••")")
                        .font(.subheadline)
                        .monospaced()
                }
                Spacer()
                Button {
                    toggleReveal(credential)
                } label: {
                    Image(systemName: secret == nil ? "eye" : "eye.slash")
                }
                .buttonStyle(.borderless)
                .accessibilityLabel(secret == nil ? "查看密码" : "隐藏密码")
                Button {
                    copyPassword(credential)
                } label: {
                    Image(systemName: "doc.on.doc")
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("复制密码")
            }
        }
        .padding(.vertical, 4)
    }

    // MARK: - 解锁 / 锁定

    private func authenticate() async {
        isAuthenticating = true
        authError = nil
        let context = LAContext()
        context.localizedFallbackTitle = "使用设备密码"
        var error: NSError?
        let policy: LAPolicy = .deviceOwnerAuthentication
        guard context.canEvaluatePolicy(policy, error: &error) else {
            isAuthenticating = false
            authError = "此设备无法使用生物识别或设备密码验证，请先在系统设置中设置锁屏密码。"
            return
        }
        do {
            let success = try await context.evaluatePolicy(
                policy,
                localizedReason: "解锁账号密码保险库"
            )
            isUnlocked = success
            if !success {
                authError = "验证未通过，请重试。"
            }
        } catch {
            authError = "验证已取消或失败，请重试。"
        }
        isAuthenticating = false
    }

    private func lock() {
        isUnlocked = false
        revealed.removeAll()
        searchText = ""
    }

    // MARK: - 查看与复制

    private func toggleReveal(_ credential: Credential) {
        if revealed[credential.id] != nil {
            revealed[credential.id] = nil
            return
        }
        do {
            let username = try VaultCrypto.decrypt(credential.usernameData)
            let password = try VaultCrypto.decrypt(credential.passwordData)
            revealed[credential.id] = (username, password)
        } catch {
            showToast("解密失败，请重试")
        }
    }

    private func copyPassword(_ credential: Credential) {
        do {
            let password = try VaultCrypto.decrypt(credential.passwordData)
            // 剪贴板 30 秒后自动过期，避免密码长期留在剪贴板里。
            UIPasteboard.general.setItems(
                [[UIPasteboard.typeAutomatic: password]],
                options: [.expirationDate: Date().addingTimeInterval(30)]
            )
            showToast("已复制，30 秒后自动清除剪贴板")
        } catch {
            showToast("解密失败，请重试")
        }
    }

    private func showToast(_ message: String) {
        withAnimation { toastMessage = message }
        Task {
            try? await Task.sleep(for: .seconds(2.5))
            withAnimation { toastMessage = nil }
        }
    }
}

// MARK: - 新增 / 编辑账号

/// 账号编辑表单。保存时用户名与密码经 VaultCrypto 加密后才落库。
struct CredentialEditorView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    /// 为 nil 表示新增。
    let credential: Credential?

    @State private var service = ""
    @State private var url = ""
    @State private var username = ""
    @State private var password = ""
    @State private var tagsText = ""
    @State private var isPasswordVisible = false
    @State private var errorMessage: String?

    private var canSave: Bool {
        !service.trimmingCharacters(in: .whitespaces).isEmpty
            && !password.isEmpty
    }

    var body: some View {
        Form {
            Section("账号信息") {
                TextField("服务 / 应用名称", text: $service)
                TextField("网址（可选）", text: $url)
                    .textInputAutocapitalization(.never)
                    .keyboardType(.URL)
                TextField("用户名", text: $username)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                HStack {
                    if isPasswordVisible {
                        TextField("密码", text: $password)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                    } else {
                        SecureField("密码", text: $password)
                    }
                    Button {
                        isPasswordVisible.toggle()
                    } label: {
                        Image(systemName: isPasswordVisible ? "eye.slash" : "eye")
                    }
                    .buttonStyle(.borderless)
                }
                Button {
                    password = PasswordGenerator.generate()
                    isPasswordVisible = true
                } label: {
                    Label("生成强密码", systemImage: "wand.and.stars")
                }
                TextField("标签，用逗号分隔（可选）", text: $tagsText)
            }

            if let errorMessage {
                Section {
                    Text(errorMessage)
                        .foregroundStyle(.red)
                }
            }

            if credential != nil {
                Section {
                    Button(role: .destructive) {
                        if let credential {
                            modelContext.delete(credential)
                            try? modelContext.save()
                        }
                        dismiss()
                    } label: {
                        Label("删除此账号", systemImage: "trash")
                    }
                }
            }
        }
        .navigationTitle(credential == nil ? "新增账号" : "编辑账号")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("取消") { dismiss() }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("保存") { save() }
                    .disabled(!canSave)
            }
        }
        .onAppear { loadExisting() }
    }

    private func loadExisting() {
        guard let credential else { return }
        service = credential.service
        url = credential.url
        tagsText = credential.tags.joined(separator: ",")
        // 编辑页只在保险库解锁后打开，此时解密回填表单。
        username = (try? VaultCrypto.decrypt(credential.usernameData)) ?? ""
        password = (try? VaultCrypto.decrypt(credential.passwordData)) ?? ""
    }

    private func save() {
        let tags = tagsText
            .split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        do {
            let usernameData = try VaultCrypto.encrypt(username)
            let passwordData = try VaultCrypto.encrypt(password)
            if let credential {
                credential.service = service.trimmingCharacters(in: .whitespaces)
                credential.url = url.trimmingCharacters(in: .whitespaces)
                credential.tags = tags
                credential.usernameData = usernameData
                credential.passwordData = passwordData
                credential.updatedAt = Date()
            } else {
                let newCredential = Credential(
                    service: service.trimmingCharacters(in: .whitespaces),
                    url: url.trimmingCharacters(in: .whitespaces),
                    tags: tags,
                    usernameData: usernameData,
                    passwordData: passwordData
                )
                modelContext.insert(newCredential)
            }
            try modelContext.save()
            dismiss()
        } catch {
            errorMessage = "保存失败：\(error.localizedDescription)"
        }
    }
}

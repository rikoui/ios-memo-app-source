# 备忘录（iOS 第一版）

一款“打开就能瞬间找到任何记录”的 iOS 备忘录 App。
核心解决的问题是：记录越积越多之后不好找——记不清准确用词、拼音搜不到、
截图里的文字搜不到、搜索结果没有上下文无法判断。

- 平台：iOS 17.0+
- 技术：SwiftUI + SwiftData，Vision（OCR），CryptoKit + Keychain（保险库），LocalAuthentication（Face ID / Touch ID / 设备密码）
- 主色：克莱因蓝 `#022A99`，点缀：靓丽黄 `#FBCD08`
- Bundle ID（占位）：`com.ri.memoapp`，可在 Xcode 中改成自己的

## 工程结构

```
MemoApp.xcodeproj          Xcode 工程（App + 单元测试两个 target）
MemoApp/
  MemoApp.swift            App 入口，SwiftData 容器
  Models/
    Models.swift           Note / SavedSearch / Credential 数据模型
  Views/
    ContentView.swift      四个 Tab：记录 / 智能文件夹 / 保险库 / 我的
    HomeView.swift         首页：搜索入口、筛选 chips、笔记列表
    SearchView.swift       搜索页：即时过滤、高亮片段、最近搜索、保存搜索
    NoteEditorView.swift   编辑页：自动保存、#标签解析、加图片 OCR
    SmartFoldersView.swift 智能文件夹：标签条数、保存的搜索
    VaultView.swift        保险库：解锁、掩码、复制过期、账号编辑
    ProfileView.swift      我的：设置、回收站、关于
  Services/
    SearchEngine.swift     搜索引擎：规范化 / 拼音 / 首字母 / 模糊 / 排序 / 片段
    VaultCrypto.swift      AES-GCM 加解密、Keychain 主密钥、强密码生成
    OCRService.swift       Vision 中英文图片文字识别
    AppServices.swift      最近搜索存储、首次启动示例数据
  Utilities/
    Theme.swift            配色、筛选胶囊、标签徽标、高亮文本、日期格式
MemoAppTests/
  SearchEngineTests.swift  搜索引擎单元测试
.github/workflows/
  ios-build.yml            GitHub Actions macOS 编译验证（Windows 用户用）
```

## 已实现功能

### 记录与找寻
- 首页大标题、搜索入口、筛选 chips（全部 / 置顶 / 有图片 / 有标签 / 各标签）
- 笔记列表：置顶、滑动置顶与删除（进回收站）、新建记录
- 搜索即时过滤，支持：
  - 中文关键词、数字与字母片段
  - 拼音全拼（如 `huiyi` 命中“会议”）
  - 拼音首字母（如 `hy` 命中“会议”）
  - 子序列模糊匹配（如“会纪”命中“会议纪要”）
  - 全角 / 大小写 / 空格标点不敏感
- 搜索结果带关键词高亮与上下文片段；图片 OCR 命中标注“来自图片”
- 最近搜索（可单条删除、可在“我的”中清空）
- 无结果时提供“清除筛选 / 放宽匹配”出路
- 搜索可保存为智能文件夹；标签页显示各标签条数，点击进入结果列表

### 编辑
- 标题 + 正文，边写边自动保存并显示“已自动保存 · 时间”
- 正文或标题里写 `#工作` 自动解析为标签，也可手动添加标签
- 从相册加图片，Vision 离线识别中英文文字并写入搜索索引

### 账号密码保险库（独立加密模块）
- Face ID / Touch ID / 设备密码解锁；手动锁定；切到后台自动锁定
- 用户名与密码用 CryptoKit AES-GCM 加密后落库，主密钥只存 iOS Keychain
  （`kSecAttrAccessibleWhenUnlockedThisDeviceOnly`）
- 列表只按服务名、网址、标签搜索；**密码不进入任何搜索索引、日志或普通笔记**
- 用户名与密码默认掩码，点眼睛才解密显示
- 复制密码时剪贴板 30 秒后自动过期
- 新增 / 编辑 / 删除账号，内置强密码生成器
- 不预置任何示例账号密码

### 其他
- 回收站：恢复 / 彻底删除
- 首次启动插入虚构示例笔记（周会纪要、报销票据等），仅插入一次

## 在 Mac 上打开运行

1. 解压源码包，用 Xcode 15 或更新版本打开 `MemoApp.xcodeproj`。
2. 选中工程 → `MemoApp` target → Signing & Capabilities：
   - 把 Team 选成你自己的 Apple ID / 开发团队；
   - 如 Bundle ID `com.ri.memoapp` 与他人冲突，改成你自己的唯一标识
     （测试 target 的 `com.ri.memoapp.tests` 一并对应修改）。
3. 选择一台 iPhone 模拟器或真机，点运行（⌘R）。
4. 单元测试：Product → Test（⌘U），运行 `MemoAppTests` 中的搜索引擎测试。

注意事项：
- **Face ID 请用真机验证**。模拟器可在 Features → Face ID 菜单里模拟
  Enrolled / Matching Face，但真实生物识别流程以真机为准。
- 首次打开保险库时系统会请求 Face ID 权限，说明文案已通过
  `INFOPLIST_KEY_NSFaceIDUsageDescription` 配置。
- 从相册选图走系统 PhotosPicker，一般不需要相册权限弹窗；
  工程同时配置了相册用途说明以备后续扩展。

## Windows 用户路线（没有 Mac 时）

iOS App 的编译、签名和上架最终都离不开 macOS + Xcode，
但日常写代码完全可以在 Windows 上完成，编译交给云端。

### 日常开发：Windows 编辑 + GitHub Actions 编译验证

1. 在 Windows 上安装 [VS Code](https://code.visualstudio.com/) 和
   [Git](https://git-scm.com/)，VS Code 里装 Swift 语言扩展可获得语法高亮
   （Windows 上没有 iOS SDK，无法本地编译运行，只能编辑）。
2. 把本工程推送到你自己的 GitHub 仓库（公开或私有均可；
   私有仓库的 macOS runner 分钟数计入 GitHub Actions 额度，注意用量）。
3. 工程已带 `.github/workflows/ios-build.yml`：每次 push / PR 后，
   GitHub 的 macOS runner 会自动用 `xcodebuild` 做未签名模拟器构建
   （`build` + `build-for-testing`，scheme 为 `MemoApp`），
   在仓库的 Actions 页签查看是否编译通过、点开日志看报错位置。
4. 改代码 → 提交 → 推送 → 看 Actions 结果，循环迭代。
   注意：模拟器未签名产物**不能**装到真机上运行，它只验证“能编译”。

### 真机安装 / TestFlight / App Store

这三件事都需要 Apple Developer 账号与代码签名，绕不过去：

- 注册 Apple Developer Program（付费会员），在 App Store Connect
  创建 App 记录，Bundle ID 需与工程中的一致（把占位 `com.ri.memoapp`
  改成你自己的）。
- 签名与打包有三条可选路径：
  1. **云 Mac**：租一台云端 Mac（如 MacStadium、MacinCloud 等服务），
     远程登录后用 Xcode 像本地 Mac 一样选 Team、连真机、Archive 上传；
  2. **CI 签名**：在 GitHub Actions 里导入签名证书（.p12）与
     Provisioning Profile（存入仓库 Secrets，切勿提交到代码库），
     用 xcodebuild archive + exportArchive 产出 IPA，
     再用 Transporter / App Store Connect API 上传 TestFlight；
     证书管理可配合 fastlane match；
  3. **Xcode Cloud**：Apple 官方 CI，在 App Store Connect 中配置后
     推送代码自动构建并分发 TestFlight，签名由 Apple 托管，
     对无 Mac 用户相对省心，但首次配置仍需在网页端完成并绑定开发者账号。
- Face ID 真机验证、推送通知、CloudKit 等能力也都要在签名后的
  真机包或 TestFlight 包上验证，模拟器只能模拟一部分。

一句话总结：**Windows 写代码 + GitHub Actions 验证编译**可以支撑开发阶段；
到了要装真机、发 TestFlight、上架时，再用云 Mac / CI 签名 / Xcode Cloud
完成最后一步，并准备好 Apple Developer 账号。

## 已知限制（第一版）

- **未在 Xcode 中编译验证**：本工程源码在 Linux 环境编写，没有 Swift / Xcode
  工具链，交付时未实际编译运行；推送到 GitHub 后可由
  `.github/workflows/ios-build.yml` 在 macOS runner 上自动编译验证。首次在 Xcode 打开时如有个别 API 报错，
  按报错位置微调即可；工程文件为手工生成，如 Xcode 提示修复工程设置，
  接受默认修复方案。
- **CloudKit 同步未启用**：当前为本地 SwiftData 存储。启用方法：
  1. 在 Signing & Capabilities 中添加 iCloud 能力并勾选 CloudKit，
     创建容器（例如 `iCloud.com.ri.memoapp`）；
  2. 把 `MemoApp.swift` 中 `ModelConfiguration` 改为带
     `cloudKitDatabase: .private("iCloud.com.ri.memoapp")` 的配置；
  3. 注意：保险库主密钥只存本机 Keychain、不同步，换机后旧密文无法解密，
     做同步前需先设计密钥迁移 / 恢复方案（例如加密导出 + 主密码恢复），
     不要直接把密文同步过去就以为能用。
- **搜索为内存匹配，未接入 SQLite FTS5**：当前对本地笔记逐条做
  规范化 + 拼音 + 模糊匹配，数百到数千条记录足够流畅。
  记录量继续增长后，建议迁移到 SQLite FTS5 trigram 全文索引，
  或为每条笔记预计算并缓存拼音串。
- 语义搜索、自动标签、“问我的笔记”、桌面小组件、分享扩展、
  App Intents、TOTP 验证码、密码健康检查、自动填充扩展均未实现，
  见下方后续路线。
- 无 App 图标资源，Xcode 会用占位图标并给出警告，不影响运行。

## 后续路线

- V1.1：桌面小组件、分享扩展（从其他 App 快速存入）、App Intents / Siri 记录
- V1.2：CloudKit 同步（含保险库密钥恢复方案）、加密导出 / 导入
- V2：语义搜索（记不清原话也能找）、自动标签建议、“问我的笔记”
- 保险库增强：TOTP 验证码、密码健康检查、系统自动填充扩展

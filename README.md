# 椰子云盘 iOS 客户端（CoconutDrive）

一个极简的 iPhone 客户端：**登录 → 浏览我的文件夹 → 预览 / 下载（图片、文档等）**。
纯 SwiftUI 实现，零第三方依赖，最低支持 iOS 26。

## 功能

- 登录：服务器地址 + 用户名 + 密码；密码走与网页端一致的服务端 RSA 挑战加密（PKCS#1 v1.5），Token 保存在 Keychain，下次打开自动登录
- 文件浏览：文件夹逐级进入；文件夹与文件分页加载（下拉刷新、滚动到底自动加载更多）
- 图片列表缩略图（带认证头加载并做内存缓存）
- 文件下载：点击文件自动开始下载并显示进度；下载完成后：
  - **打开预览**：系统 Quick Look（图片、PDF、Office 文档、文本、视频等）
  - **存储 / 分享**：系统分享面板，可保存到「文件」、相册或发送给好友
- 加密文件：提示输入「文件密码」后再下载，密码错误可重新输入
- 退出登录：右上角头像菜单

## 用到的后端接口

| 接口 | 说明 |
| --- | --- |
| `GET /api/user/challenge` | 获取 RSA 公钥与挑战 ID |
| `POST /api/user/login` | 登录（密码为 RSA 加密后的 Base64） |
| `GET /api/file/list` | 目录列表（`virtualPath` 为目录 ID，缺省为根目录；支持分页） |
| `GET /api/file/thumbnail/:fileId` | 缩略图（需 `Authorization: Bearer <token>`） |
| `GET /api/download/preview` | 文件流下载/预览（`file_id` 为 `uf_id`，加密文件需 `file_password`） |

请求与响应结构与现有后端 `src/pkg/models/base.go` 的 `JsonResponse { code, message, data }` 一致；`code == 401` 时会自动退出登录。

## 目录结构

```
app/
├── project.yml                  # XcodeGen 工程配置
└── CoconutDrive/
    ├── App/CoconutDriveApp.swift
    ├── Models/APIModels.swift   # 接口数据模型
    ├── Services/
    │   ├── APIClient.swift          # 网络请求与信封解包
    │   ├── RSAEncryptor.swift       # RSA 公钥加密（Security 框架）
    │   ├── KeychainStore.swift      # Token 存取
    │   ├── SessionStore.swift       # 全局登录态
    │   ├── FileDownloadService.swift# 带进度的文件下载
    │   └── ThumbnailLoader.swift    # 缩略图加载缓存
    ├── ViewModels/
    │   ├── LoginViewModel.swift
    │   ├── DirectoryViewModel.swift
    │   └── FileDetailViewModel.swift
    ├── Views/
    │   ├── RootView.swift           # 登录态切换
    │   ├── LoginView.swift
    │   ├── HomeView.swift           # NavigationStack
    │   ├── DirectoryView.swift      # 目录列表
    │   ├── FileRowView.swift
    │   ├── FileDetailView.swift     # 下载 / 预览 / 分享
    │   └── QuickLookView.swift
    ├── Utilities/FileDisplay.swift  # 大小、类型、图标
    └── Resources/
        ├── Info.plist
        └── Assets.xcassets
```

## 构建运行（在 Mac 上）

1. 安装 [XcodeGen](https://github.com/yonaskolb/XcodeGen)：`brew install xcodegen`
2. 生成本地工程文件：

   ```bash
   cd app
   xcodegen generate
   ```

3. 打开工程：`open CoconutDrive.xcodeproj`
4. 选择 Target `CoconutDrive` → Signing & Capabilities：
   - 勾选 **Automatically manage signing**，选择你的开发团队（Team）
   - 如 Bundle ID 冲突，可自行修改 `PRODUCT_BUNDLE_IDENTIFIER`
5. 连接 iPhone（需 iOS 26 及以上），选择真机运行

> 工程文件（`.xcodeproj`）未提交到仓库，每次修改 `project.yml` 后重新执行 `xcodegen generate` 即可。

## GitHub Actions 远程编译（无需 Mac）

仓库根目录的 `.github/workflows/ios-build.yml` 提供了一条 `workflow_dispatch` 手动触发的远程构建流水线（macOS 运行器：XcodeGen 生成工程 → xcodebuild 编译/打包），触发方式与《docs/GitHub远程使用方式说明.md》中的 `gh` 用法一致。

### 三种构建模式（`build_mode`）

| 模式 | 说明 | 需要 Secrets |
| --- | --- | --- |
| `simulator` | 仅模拟器编译验证 | 否 |
| `unsigned` | 真机未签名 IPA，用 AltStore / Sideloadly / 爱思助手等侧载工具重新签名后安装 | 否 |
| `adhoc` | 用仓库 Secrets 中的证书与描述文件签名，产出可直接安装的真机 IPA | 是 |

### 触发与下载产物

```bash
# 触发构建（--ref 必须是远端存在的分支，如 main / 1.1.x）
gh workflow run "Build CoconutDrive IPA" \
  --repo <owner>/<repo> --ref <branch> -f build_mode=unsigned

# 查看运行列表 / 状态
gh run list --repo <owner>/<repo> --workflow "Build CoconutDrive IPA" --limit 3
gh run view <runID> --repo <owner>/<repo> --json status,conclusion

# 下载产物（artifact 固定名 CoconutDrive-ipa，内含 CoconutDrive-unsigned.ipa 或 CoconutDrive-signed.ipa）
gh run download <runID> --repo <owner>/<repo> --name CoconutDrive-ipa
```

### adhoc 签名模式需配置的仓库 Secrets

| Secret | 必填 | 说明 |
| --- | --- | --- |
| `IOS_TEAM_ID` | 是 | Apple Developer Team ID |
| `IOS_P12_BASE64` | 是 | 签名证书 `.p12` 的 base64（`base64 -i cert.p12 \| pbcopy`） |
| `IOS_P12_PASSWORD` | 是 | `.p12` 导出密码 |
| `IOS_PROFILE_BASE64` | 是 | 描述文件 `.mobileprovision` 的 base64（`base64 -i xxx.mobileprovision \| pbcopy`） |
| `IOS_SIGN_IDENTITY` | 否 | 签名证书身份，默认 `Apple Distribution` |
| `IOS_EXPORT_METHOD` | 否 | 导出方式，默认 `ad-hoc`（可改 `development`） |

注意：

- Bundle ID 固定为 `online.iscoconut.CoconutDrive`，描述文件需与之匹配（或同步修改 `project.yml` 与 workflow 中的 `BUNDLE_ID`）
- ad-hoc / development 描述文件需包含要安装设备的 UDID
- 工程文件由 CI 临时生成，`.xcodeproj` 无需提交
- workflow 默认 `runs-on: macos-26`（需要 Xcode 26 / iOS 26 SDK）；若账号没有该运行器可改为 `macos-latest`
- 每次构建消耗 macOS runner 分钟数（计费倍率高于 Linux），且仅手动触发，不做 push 自动构建

## 使用说明

- 登录页「服务器地址」填后端 HTTP 地址，例如 `http://192.168.1.10:8080`（与 `config.toml` 中 `server.port` 一致，可省略 `http://`，会自动补全）
- 点击任意文件即进入下载：进度完成后点「存储 / 分享」→ 选择「存储到“文件”」或「存储图像」即可保存到手机
- 带锁图标的文件为加密文件，下载前需输入你账号设置的文件密码
- 若提示无权限，请在管理后台为对应用户组勾选 `file:preview`（文件预览）与 `file:download`（文件下载）权限

## 说明与限制

- 仅包含浏览、预览、下载功能；不包含上传、删除、重命名、分享管理、离线下载等
- 下载文件保存在 App 临时目录（`tmp/CoconutDriveDownloads/<uf_id>/<文件名>`），通过系统分享面板另存；离开文件详情页会取消未完成的下载
- 下载为前台任务（非后台传输），App 切后台可能被系统暂停
- `Info.plist` 已开启 `NSAllowsArbitraryLoads` 以支持局域网/自建服务器的 HTTP 访问；如服务器配置了 HTTPS，建议在登录页直接填写 `https://` 地址
- 未包含 App 图标，可在 `Resources/Assets.xcassets` 中自行添加 `AppIcon`

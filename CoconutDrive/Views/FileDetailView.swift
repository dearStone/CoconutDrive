import SwiftUI

/// 文件详情页：自动下载（加密文件先输入文件密码），完成后支持 Quick Look 预览与系统分享/存储
struct FileDetailView: View {
    let file: FileItem

    @Environment(SessionStore.self) private var session
    @State private var model: FileDetailViewModel
    @State private var passwordInput = ""
    @State private var showQuickLook = false
    @State private var previewImage: UIImage?

    init(file: FileItem) {
        self.file = file
        _model = State(initialValue: FileDetailViewModel(file: file))
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                header
                content
            }
            .padding(20)
            .frame(maxWidth: .infinity)
        }
        .background(Color(uiColor: .systemGroupedBackground))
        .navigationTitle(file.fileName)
        .navigationBarTitleDisplayMode(.inline)
        .task {
            await model.startIfNeeded(session: session)
        }
        .sheet(isPresented: $showQuickLook) {
            if case .ready(let url) = model.phase {
                QuickLookView(url: url)
                    .ignoresSafeArea()
            }
        }
    }

    // MARK: - 头部信息

    private var header: some View {
        VStack(spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(Color(uiColor: .secondarySystemGroupedBackground))
                if let previewImage {
                    Image(uiImage: previewImage)
                        .resizable()
                        .scaledToFit()
                } else {
                    Image(systemName: FileDisplay.iconName(for: file))
                        .font(.system(size: 44))
                        .foregroundStyle(FileDisplay.iconColor(for: file))
                }
            }
            .frame(width: 96, height: 96)
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))

            Text(file.fileName)
                .font(.headline)
                .multilineTextAlignment(.center)

            Text(metaText)
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }

    private var metaText: String {
        var parts = [FileDisplay.sizeText(file.fileSize), FileDisplay.kindText(for: file)]
        if file.isEnc {
            parts.append("已加密")
        }
        return parts.joined(separator: " · ")
    }

    // MARK: - 主体状态

    @ViewBuilder
    private var content: some View {
        switch model.phase {
        case .idle:
            ProgressView("正在准备…")
                .padding(.top, 12)
        case .downloading(let progress):
            downloadingSection(progress: progress)
        case .needsPassword:
            passwordSection
        case .ready(let url):
            readySection(url: url)
        case .failed(let message):
            failedSection(message: message)
        }
    }

    private func downloadingSection(progress: Double) -> some View {
        VStack(spacing: 10) {
            if progress >= 0 {
                ProgressView(value: min(max(progress, 0), 1))
                    .progressViewStyle(.linear)
                Text("正在下载 \(Int(progress * 100))%")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } else {
                ProgressView()
                Text("正在下载…")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.top, 12)
    }

    private var passwordSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("该文件已加密，请输入文件密码后下载")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            if let hint = model.passwordHint {
                Text(hint)
                    .font(.footnote)
                    .foregroundStyle(.red)
            }
            SecureField("文件密码", text: $passwordInput)
                .textFieldStyle(.roundedBorder)
                .textContentType(.password)
                .onSubmit { submitPassword() }
            Button {
                submitPassword()
            } label: {
                Label("开始下载", systemImage: "arrow.down.circle")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(passwordInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
        .padding(16)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func submitPassword() {
        let input = passwordInput
        Task { await model.submitPassword(input, session: session) }
    }

    private func readySection(url: URL) -> some View {
        VStack(spacing: 14) {
            HStack(spacing: 12) {
                Button {
                    showQuickLook = true
                } label: {
                    Label("打开预览", systemImage: "eye")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .controlSize(.large)

                ShareLink(item: url) {
                    Label("存储 / 分享", systemImage: "square.and.arrow.up")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
            }
            Text("下载完成后点击“存储 / 分享”，可保存到“文件”、相册或发送给好友")
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .task(id: url) {
            guard FileDisplay.isImage(file) else { return }
            previewImage = UIImage(contentsOfFile: url.path)
        }
    }

    private func failedSection(message: String) -> some View {
        VStack(spacing: 12) {
            Image(systemName: "exclamationmark.triangle")
                .font(.system(size: 34))
                .foregroundStyle(.orange)
            Text(message)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Button {
                Task { await model.retry(session: session) }
            } label: {
                Label("重试", systemImage: "arrow.clockwise")
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
        }
        .padding(.top, 8)
    }
}

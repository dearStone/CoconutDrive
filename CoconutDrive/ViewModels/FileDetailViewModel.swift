import Foundation
import Observation

/// 文件详情页状态：下载进度、加密文件密码校验、下载完成后的本地路径
@MainActor
@Observable
final class FileDetailViewModel {
    enum Phase {
        case idle
        case needsPassword
        /// 0...1，负数表示总量未知
        case downloading(Double)
        case ready(URL)
        case failed(String)
    }

    let file: FileItem
    private(set) var phase: Phase = .idle
    private(set) var passwordHint: String?
    private var started = false

    init(file: FileItem) {
        self.file = file
    }

    func startIfNeeded(session: SessionStore) async {
        guard !started else { return }
        started = true
        if file.isEnc {
            phase = .needsPassword
        } else {
            await performDownload(session: session, password: nil)
        }
    }

    func submitPassword(_ password: String, session: SessionStore) async {
        let trimmed = password.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        await performDownload(session: session, password: trimmed)
    }

    func retry(session: SessionStore) async {
        if file.isEnc {
            phase = .needsPassword
        } else {
            await performDownload(session: session, password: nil)
        }
    }

    // MARK: - Private

    private func performDownload(session: SessionStore, password: String?) async {
        guard let client = session.apiClient else {
            phase = .failed("登录状态已失效，请重新登录")
            return
        }
        do {
            let request = try client.makePreviewRequest(fileID: file.fileID, filePassword: password)
            let destination = Self.destinationURL(for: file)
            passwordHint = nil
            phase = .downloading(-1)

            var failureMessage: String?
            var completedURL: URL?
            for await event in FileDownloadService.download(request: request, destinationURL: destination) {
                switch event {
                case .progress(let progress):
                    phase = .downloading(progress)
                case .completed(let url):
                    completedURL = url
                case .failed(let message):
                    failureMessage = message
                }
            }

            if let completedURL {
                phase = .ready(completedURL)
                return
            }

            let message = failureMessage ?? "下载失败"
            if message.contains("登录已过期") {
                session.logout()
                phase = .failed(message)
            } else if file.isEnc && message.contains("密码") {
                // 密码错误或未提供密码：回到密码输入状态并展示提示
                passwordHint = message
                phase = .needsPassword
            } else {
                phase = .failed(message)
            }
        } catch {
            session.handleAuthFailureIfNeeded(error)
            phase = .failed(error.friendlyMessage)
        }
    }

    /// 临时文件保存路径：tmp/CoconutDriveDownloads/<uf_id>/<原始文件名>
    nonisolated static func destinationURL(for file: FileItem) -> URL {
        let base = FileManager.default.temporaryDirectory
            .appendingPathComponent("CoconutDriveDownloads", isDirectory: true)
            .appendingPathComponent(file.fileID, isDirectory: true)
        return base.appendingPathComponent(sanitizedFileName(file.fileName))
    }

    nonisolated static func sanitizedFileName(_ name: String) -> String {
        let invalid = CharacterSet(charactersIn: "/\\:")
        var result = name.components(separatedBy: invalid).joined(separator: "_")
        result = result.trimmingCharacters(in: .whitespacesAndNewlines)
        if result.isEmpty || result == "." || result == ".." {
            result = "未命名文件"
        }
        return result
    }
}

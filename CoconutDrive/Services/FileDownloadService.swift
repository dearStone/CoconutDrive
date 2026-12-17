import Foundation

/// 下载过程中的事件流
enum DownloadEvent: Sendable {
    /// 下载进度（0...1，负数表示总量未知）
    case progress(Double)
    /// 下载完成，文件已移动到本地 URL
    case completed(URL)
    /// 下载失败，附带可展示的错误文案
    case failed(String)
}

/// 基于 URLSessionDownloadTask 的文件下载服务，支持进度回调（单次下载对应一个实例）
final class FileDownloadService: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
    private var continuation: AsyncStream<DownloadEvent>.Continuation?
    private var session: URLSession?
    private let destinationURL: URL
    private var pendingErrorMessage: String?
    private var lastReportedProgress: Double = -2

    private init(destinationURL: URL) {
        self.destinationURL = destinationURL
    }

    /// 发起下载并返回事件流；消费方任务取消时自动取消底层下载任务
    static func download(request: URLRequest, destinationURL: URL) -> AsyncStream<DownloadEvent> {
        let service = FileDownloadService(destinationURL: destinationURL)
        return AsyncStream { continuation in
            service.continuation = continuation
            let configuration = URLSessionConfiguration.default
            configuration.timeoutIntervalForRequest = 60
            configuration.timeoutIntervalForResource = 12 * 60 * 60
            let session = URLSession(configuration: configuration, delegate: service, delegateQueue: nil)
            service.session = session
            let task = session.downloadTask(with: request)
            continuation.onTermination = { @Sendable _ in
                task.cancel()
            }
            task.resume()
        }
    }

    // MARK: - URLSessionDownloadDelegate

    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didWriteData bytesWritten: Int64,
        totalBytesWritten: Int64,
        totalBytesExpectedToWrite: Int64
    ) {
        let progress: Double
        if totalBytesExpectedToWrite > 0 {
            progress = Double(totalBytesWritten) / Double(totalBytesExpectedToWrite)
        } else {
            progress = -1
        }
        // 节流：进度变化超过 0.1% 才上报，避免事件过多
        if progress < 0 || lastReportedProgress < 0 || progress - lastReportedProgress >= 0.001 {
            lastReportedProgress = progress
            continuation?.yield(.progress(progress))
        }
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        guard let http = downloadTask.response as? HTTPURLResponse else {
            pendingErrorMessage = "服务器响应异常"
            return
        }
        let contentType = http.value(forHTTPHeaderField: "Content-Type")?.lowercased() ?? ""
        // 服务端出错时会返回 HTTP 200/4xx + JSON 错误体（而不是文件流）
        if contentType.contains("json") || http.statusCode >= 400 {
            if let data = try? Data(contentsOf: location), let message = APIClient.parseErrorMessage(from: data) {
                pendingErrorMessage = message
                return
            }
            if http.statusCode >= 400 {
                pendingErrorMessage = http.statusCode == 401 ? "登录已过期，请重新登录" : "下载失败（HTTP \(http.statusCode)）"
                return
            }
            // HTTP 200 且不是错误信封：视为正常文件（例如用户下载的 JSON 文件），继续保存
        }
        do {
            let fileManager = FileManager.default
            try fileManager.createDirectory(at: destinationURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            if fileManager.fileExists(atPath: destinationURL.path) {
                try fileManager.removeItem(at: destinationURL)
            }
            try fileManager.moveItem(at: location, to: destinationURL)
        } catch {
            pendingErrorMessage = "保存文件失败：\(error.localizedDescription)"
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        defer {
            session.finishTasksAndInvalidate()
            continuation?.finish()
            continuation = nil
        }
        if let pendingErrorMessage {
            continuation?.yield(.failed(pendingErrorMessage))
            return
        }
        if let error {
            if let urlError = error as? URLError, urlError.code == .cancelled {
                continuation?.yield(.failed("下载已取消"))
            } else {
                continuation?.yield(.failed(error.friendlyMessage))
            }
            return
        }
        continuation?.yield(.completed(destinationURL))
    }
}

import Foundation
import Observation

/// 单个目录（文件夹）的文件列表状态：首屏加载、下拉刷新、滚动加载更多
@MainActor
@Observable
final class DirectoryViewModel {
    let folderID: String
    private let pageSize = 50

    private(set) var folders: [FolderItem] = []
    private(set) var files: [FileItem] = []
    private(set) var isLoading = false
    private(set) var isLoadingMore = false
    private(set) var errorMessage: String?
    private(set) var hasLoadedOnce = false
    private var page = 1
    private var total = 0

    var hasMore: Bool {
        folders.count + files.count < total
    }

    init(folderID: String) {
        self.folderID = folderID
    }

    func loadIfNeeded(session: SessionStore) async {
        guard !hasLoadedOnce else { return }
        await reload(session: session)
    }

    func reload(session: SessionStore) async {
        guard let client = session.apiClient else { return }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            let data = try await client.fileList(pathID: folderID, page: 1, pageSize: pageSize)
            folders = data.folders
            files = data.files
            total = data.total
            page = 1
            hasLoadedOnce = true
        } catch {
            errorMessage = error.friendlyMessage
            session.handleAuthFailureIfNeeded(error)
        }
    }

    func loadMoreIfNeeded(session: SessionStore) async {
        guard hasLoadedOnce, hasMore, !isLoading, !isLoadingMore, let client = session.apiClient else { return }
        isLoadingMore = true
        defer { isLoadingMore = false }
        do {
            let nextPage = page + 1
            let data = try await client.fileList(pathID: folderID, page: nextPage, pageSize: pageSize)
            let existingFolderIDs = Set(folders.map(\.id))
            folders.append(contentsOf: data.folders.filter { !existingFolderIDs.contains($0.id) })
            let existingFileIDs = Set(files.map(\.fileID))
            files.append(contentsOf: data.files.filter { !existingFileIDs.contains($0.fileID) })
            total = data.total
            page = nextPage
        } catch {
            // 加载更多失败不清空已有内容，仅提示错误
            errorMessage = error.friendlyMessage
            session.handleAuthFailureIfNeeded(error)
        }
    }
}

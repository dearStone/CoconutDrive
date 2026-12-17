import SwiftUI

/// 单个目录页面：文件夹列表 + 文件列表，支持下拉刷新与滚动加载更多
struct DirectoryView: View {
    let folderID: String
    let folderName: String

    @Environment(SessionStore.self) private var session
    @State private var model: DirectoryViewModel

    init(folderID: String, folderName: String) {
        self.folderID = folderID
        self.folderName = folderName
        _model = State(initialValue: DirectoryViewModel(folderID: folderID))
    }

    var body: some View {
        List {
            if let errorMessage = model.errorMessage, model.folders.isEmpty && model.files.isEmpty {
                Section {
                    errorRow(errorMessage)
                }
            }
            if model.hasLoadedOnce && model.folders.isEmpty && model.files.isEmpty && model.errorMessage == nil {
                Section {
                    ContentUnavailableView("空文件夹", systemImage: "folder", description: Text("这个文件夹里还没有内容"))
                }
                .listRowBackground(Color.clear)
            }
            if !model.folders.isEmpty {
                Section("文件夹") {
                    ForEach(model.folders) { folder in
                        NavigationLink(value: FolderNode(id: folder.path, name: folder.name)) {
                            FolderRowView(folder: folder)
                        }
                        .onAppear {
                            if folder.id == model.folders.last?.id {
                                loadMore()
                            }
                        }
                    }
                }
            }
            if !model.files.isEmpty {
                Section("文件") {
                    ForEach(model.files) { file in
                        NavigationLink(value: file) {
                            FileRowView(file: file)
                        }
                        .onAppear {
                            if file.fileID == model.files.last?.fileID {
                                loadMore()
                            }
                        }
                    }
                    if model.isLoadingMore {
                        HStack {
                            Spacer()
                            ProgressView()
                            Spacer()
                        }
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .overlay {
            if model.isLoading && !model.hasLoadedOnce {
                ProgressView("加载中…")
            }
        }
        .refreshable {
            await model.reload(session: session)
        }
        .navigationTitle(folderName.isEmpty ? "我的文件" : folderName)
        .navigationBarTitleDisplayMode(.inline)
        .task {
            await model.loadIfNeeded(session: session)
        }
    }

    private func loadMore() {
        Task {
            await model.loadMoreIfNeeded(session: session)
        }
    }

    private func errorRow(_ message: String) -> some View {
        VStack(spacing: 10) {
            Text(message)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Button("重试") {
                Task { await model.reload(session: session) }
            }
            .buttonStyle(.bordered)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
    }
}

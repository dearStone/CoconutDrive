import SwiftUI

/// 目录导航节点（NavigationStack 的 path 值）
struct FolderNode: Hashable {
    let id: String
    let name: String
}

struct FolderRowView: View {
    let folder: FolderItem

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "folder.fill")
                .font(.title3)
                .foregroundStyle(.blue)
                .frame(width: 42, height: 42)
            Text(folder.name)
                .font(.body)
                .lineLimit(1)
        }
    }
}

struct FileRowView: View {
    let file: FileItem

    @Environment(SessionStore.self) private var session
    @State private var thumbnail: UIImage?

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color(uiColor: .secondarySystemFill))
                if let thumbnail {
                    Image(uiImage: thumbnail)
                        .resizable()
                        .scaledToFill()
                } else {
                    Image(systemName: FileDisplay.iconName(for: file))
                        .font(.system(size: 20))
                        .foregroundStyle(FileDisplay.iconColor(for: file))
                }
            }
            .frame(width: 42, height: 42)
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 4) {
                    Text(file.fileName)
                        .font(.body)
                        .lineLimit(1)
                    if file.isEnc {
                        Image(systemName: "lock.fill")
                            .font(.caption2)
                            .foregroundStyle(.orange)
                    }
                }
                Text("\(FileDisplay.sizeText(file.fileSize)) · \(FileDisplay.kindText(for: file))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .task(id: file.fileID) {
            guard file.hasThumbnail, !file.isEnc, let client = session.apiClient else { return }
            thumbnail = await ThumbnailLoader.shared.image(for: file, client: client)
        }
    }
}

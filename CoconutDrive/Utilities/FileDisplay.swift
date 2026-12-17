import SwiftUI

/// 文件展示辅助：大小、类型文案、图标与颜色
enum FileDisplay {
    static func sizeText(_ bytes: Int) -> String {
        if bytes < 1024 {
            return "\(bytes) B"
        }
        let formatter = ByteCountFormatter()
        formatter.allowedUnits = [.useKB, .useMB, .useGB]
        formatter.countStyle = .file
        return formatter.string(fromByteCount: Int64(bytes))
    }

    static func kindText(for file: FileItem) -> String {
        let ext = (file.fileName as NSString).pathExtension.uppercased()
        if !ext.isEmpty {
            return ext
        }
        if let slash = file.mimeType.firstIndex(of: "/") {
            let subtype = file.mimeType[file.mimeType.index(after: slash)...]
            if !subtype.isEmpty {
                return String(subtype).uppercased()
            }
        }
        return "文件"
    }

    static func isImage(_ file: FileItem) -> Bool {
        file.mimeType.lowercased().hasPrefix("image/")
    }

    static func iconName(for file: FileItem) -> String {
        let mime = file.mimeType.lowercased()
        let ext = (file.fileName as NSString).pathExtension.lowercased()
        if mime.hasPrefix("image/") { return "photo" }
        if mime.hasPrefix("video/") { return "film" }
        if mime.hasPrefix("audio/") { return "music.note" }
        if mime.contains("pdf") { return "doc.richtext" }
        if ["zip", "rar", "7z", "tar", "gz", "bz2", "xz"].contains(ext) { return "archivebox" }
        if ["doc", "docx", "rtf", "pages"].contains(ext) || mime.hasPrefix("text/") { return "doc.text" }
        if ["xls", "xlsx", "csv", "numbers"].contains(ext) { return "tablecells" }
        if ["ppt", "pptx", "key"].contains(ext) { return "play.rectangle" }
        return "doc"
    }

    static func iconColor(for file: FileItem) -> Color {
        let mime = file.mimeType.lowercased()
        let ext = (file.fileName as NSString).pathExtension.lowercased()
        if mime.hasPrefix("image/") { return .green }
        if mime.hasPrefix("video/") { return .purple }
        if mime.hasPrefix("audio/") { return .pink }
        if mime.contains("pdf") { return .red }
        if ["zip", "rar", "7z", "tar", "gz"].contains(ext) { return .brown }
        return .blue
    }
}

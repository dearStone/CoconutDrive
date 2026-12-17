import Foundation

/// 后端统一响应包装：{ code, message, data }
struct APIEnvelope<T: Decodable>: Decodable {
    let code: Int
    let message: String?
    let data: T?
}

/// GET /api/user/challenge 返回数据
struct ChallengeData: Decodable {
    let publicKey: String
    let id: String
}

/// POST /api/user/login 返回数据
struct LoginData: Decodable {
    let token: String
    let userInfo: UserLite?

    enum CodingKeys: String, CodingKey {
        case token
        case userInfo = "user_info"
    }
}

struct UserLite: Decodable {
    let userName: String?
    let name: String?

    enum CodingKeys: String, CodingKey {
        case userName = "user_name"
        case name
    }
}

/// GET /api/file/list 返回数据
struct FileListData: Decodable {
    let folders: [FolderItem]
    let files: [FileItem]
    let total: Int
    let page: Int
    let pageSize: Int

    enum CodingKeys: String, CodingKey {
        case folders, files, total, page
        case pageSize = "page_size"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        folders = try container.decodeIfPresent([FolderItem].self, forKey: .folders) ?? []
        files = try container.decodeIfPresent([FileItem].self, forKey: .files) ?? []
        total = try container.decodeIfPresent(Int.self, forKey: .total) ?? 0
        page = try container.decodeIfPresent(Int.self, forKey: .page) ?? 1
        pageSize = try container.decodeIfPresent(Int.self, forKey: .pageSize) ?? 50
    }
}

struct FolderItem: Decodable, Identifiable, Hashable {
    let id: Int
    let name: String
    /// 目录 ID（字符串形式），用于请求子目录文件列表的 virtualPath 参数
    let path: String

    enum CodingKeys: String, CodingKey {
        case id, name, path
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(Int.self, forKey: .id)
        name = try container.decodeIfPresent(String.self, forKey: .name) ?? "未命名文件夹"
        path = try container.decodeIfPresent(String.self, forKey: .path) ?? String(id)
    }
}

struct FileItem: Decodable, Identifiable, Hashable {
    /// 注意：服务端返回的 file_id 实际为 user_files.uf_id，用于预览/下载接口
    let fileID: String
    let fileName: String
    let fileSize: Int
    let mimeType: String
    let isEnc: Bool
    let hasThumbnail: Bool
    let isPublic: Bool

    var id: String { fileID }

    enum CodingKeys: String, CodingKey {
        case fileID = "file_id"
        case fileName = "file_name"
        case fileSize = "file_size"
        case mimeType = "mime_type"
        case isEnc = "is_enc"
        case hasThumbnail = "has_thumbnail"
        case isPublic = "public"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        fileID = try container.decode(String.self, forKey: .fileID)
        fileName = try container.decodeIfPresent(String.self, forKey: .fileName) ?? "未命名文件"
        fileSize = try container.decodeIfPresent(Int.self, forKey: .fileSize) ?? 0
        mimeType = try container.decodeIfPresent(String.self, forKey: .mimeType) ?? ""
        isEnc = try container.decodeIfPresent(Bool.self, forKey: .isEnc) ?? false
        hasThumbnail = try container.decodeIfPresent(Bool.self, forKey: .hasThumbnail) ?? false
        isPublic = try container.decodeIfPresent(Bool.self, forKey: .isPublic) ?? false
    }
}

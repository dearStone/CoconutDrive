import Foundation

/// 后端业务错误（code 对应服务端 JsonResponse.code）
struct APIError: LocalizedError {
    let code: Int?
    let message: String

    var errorDescription: String? { message }
}

extension Error {
    /// 统一转换为适合展示给用户的中文错误文案
    var friendlyMessage: String {
        if let apiError = self as? APIError {
            return apiError.message
        }
        if let urlError = self as? URLError {
            switch urlError.code {
            case .notConnectedToInternet, .networkConnectionLost:
                return "网络不可用，请检查网络连接"
            case .cannotConnectToHost, .cannotFindHost, .timedOut, .dnsLookupFailed:
                return "无法连接服务器，请检查服务器地址和端口"
            case .secureConnectionFailed, .serverCertificateUntrusted:
                return "HTTPS 连接失败，请检查服务器证书"
            default:
                return "网络错误：\(urlError.localizedDescription)"
            }
        }
        return localizedDescription
    }
}

struct APIClient {
    let baseURL: URL
    let token: String?

    init(baseURL: URL, token: String? = nil) {
        self.baseURL = baseURL
        self.token = token
    }

    // MARK: - Request builders

    func makeURL(path: String, query: [String: String] = [:]) throws -> URL {
        guard var components = URLComponents(url: baseURL, resolvingAgainstBaseURL: false) else {
            throw APIError(code: nil, message: "服务器地址无效")
        }
        var basePath = components.path
        while basePath.hasSuffix("/") {
            basePath.removeLast()
        }
        components.path = basePath + path
        if !query.isEmpty {
            components.queryItems = query
                .sorted { $0.key < $1.key }
                .map { URLQueryItem(name: $0.key, value: $0.value) }
        }
        guard let url = components.url else {
            throw APIError(code: nil, message: "服务器地址无效")
        }
        return url
    }

    func makeRequest(
        path: String,
        method: String = "GET",
        query: [String: String] = [:]
    ) throws -> URLRequest {
        let url = try makeURL(path: path, query: query)
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.timeoutInterval = 60
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let token, !token.isEmpty {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        return request
    }

    /// 发送 JSON 请求并解包 { code, message, data }
    func request<T: Decodable>(
        _ path: String,
        method: String = "GET",
        query: [String: String] = [:],
        jsonBody: [String: Any]? = nil
    ) async throws -> T {
        var urlRequest = try makeRequest(path: path, method: method, query: query)
        if let jsonBody {
            urlRequest.httpBody = try JSONSerialization.data(withJSONObject: jsonBody)
            urlRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }

        let (data, response) = try await URLSession.shared.data(for: urlRequest)
        let statusCode = (response as? HTTPURLResponse)?.statusCode

        // 服务端失败时也可能返回 HTTP 200 + 非 200 code，统一按信封解包
        if let envelope = try? JSONDecoder().decode(APIEnvelope<T>.self, from: data) {
            if envelope.code == 200, let payload = envelope.data {
                return payload
            }
            let fallback = envelope.code == 200 ? "服务器返回数据为空" : "请求失败（\(envelope.code)）"
            let message = envelope.message?.isEmpty == false ? envelope.message! : fallback
            throw APIError(code: envelope.code, message: message)
        }

        // 信封解析失败时尝试提取错误信息（如 HTTP 400/500 返回的 JsonResponse）
        if let message = Self.parseErrorMessage(from: data) {
            throw APIError(code: statusCode, message: message)
        }
        if statusCode == 401 {
            throw APIError(code: 401, message: "登录已过期，请重新登录")
        }
        throw APIError(code: statusCode, message: "服务器返回数据异常")
    }

    // MARK: - API

    /// 获取登录挑战值（RSA 公钥 + 挑战 ID）
    func challenge() async throws -> ChallengeData {
        try await request("/api/user/challenge")
    }

    /// 登录（encryptedPassword 为 RSA 加密后的 Base64 字符串）
    func login(username: String, encryptedPassword: String, challenge: String) async throws -> LoginData {
        try await request(
            "/api/user/login",
            method: "POST",
            jsonBody: [
                "username": username,
                "password": encryptedPassword,
                "challenge": challenge
            ]
        )
    }

    /// 获取指定目录（pathID 为空表示根目录）的文件列表
    func fileList(pathID: String, page: Int, pageSize: Int = 50) async throws -> FileListData {
        var query: [String: String] = [
            "page": String(page),
            "pageSize": String(pageSize)
        ]
        if !pathID.isEmpty {
            query["virtualPath"] = pathID
        }
        return try await request("/api/file/list", query: query)
    }

    /// 获取文件缩略图（需要 Authorization 头，不能用 AsyncImage 直接加载）
    func thumbnail(fileID: String) async throws -> Data {
        let url = try makeURL(path: "/api/file/thumbnail/\(fileID)")
        var urlRequest = URLRequest(url: url)
        urlRequest.timeoutInterval = 30
        if let token, !token.isEmpty {
            urlRequest.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        let (data, response) = try await URLSession.shared.data(for: urlRequest)
        let http = response as? HTTPURLResponse
        let contentType = http?.value(forHTTPHeaderField: "Content-Type")?.lowercased() ?? ""
        if contentType.contains("json") {
            let message = Self.parseErrorMessage(from: data) ?? "缩略图加载失败"
            throw APIError(code: http?.statusCode, message: message)
        }
        guard http?.statusCode == 200 else {
            throw APIError(code: http?.statusCode, message: "缩略图加载失败")
        }
        return data
    }

    /// 构造文件下载/预览请求（GET /api/download/preview）
    func makePreviewRequest(fileID: String, filePassword: String? = nil) throws -> URLRequest {
        var query: [String: String] = ["file_id": fileID]
        if let filePassword, !filePassword.isEmpty {
            query["file_password"] = filePassword
        }
        return try makeRequest(path: "/api/download/preview", query: query)
    }

    // MARK: - Helpers

    private struct ErrorEnvelope: Decodable {
        let code: Int
        let message: String?
    }

    /// 从服务端 JSON 错误信封中提取 message（code == 200 视为正常数据，不当作错误）
    static func parseErrorMessage(from data: Data) -> String? {
        guard let envelope = try? JSONDecoder().decode(ErrorEnvelope.self, from: data),
              envelope.code != 200,
              let message = envelope.message, !message.isEmpty else {
            return nil
        }
        return message
    }
}

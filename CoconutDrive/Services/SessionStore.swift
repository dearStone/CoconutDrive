import Foundation
import Observation

/// 全局登录会话：保存服务器地址、用户名（UserDefaults）与 Token（Keychain）
@MainActor
@Observable
final class SessionStore {
    private(set) var token: String?
    private(set) var userName: String
    private(set) var serverAddress: String

    private enum Keys {
        static let token = "authToken"
        static let serverAddress = "coconut.serverAddress"
        static let username = "coconut.username"
    }

    init() {
        token = KeychainStore.read(Keys.token)
        userName = UserDefaults.standard.string(forKey: Keys.username) ?? ""
        serverAddress = UserDefaults.standard.string(forKey: Keys.serverAddress) ?? ""
    }

    var isLoggedIn: Bool {
        token?.isEmpty == false && serverURL != nil
    }

    var serverURL: URL? {
        Self.normalize(serverAddress)
    }

    /// 带认证的 API 客户端
    var apiClient: APIClient? {
        guard let serverURL, let token, !token.isEmpty else { return nil }
        return APIClient(baseURL: serverURL, token: token)
    }

    func login(serverAddress: String, username: String, password: String) async throws {
        let trimmedAddress = serverAddress.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedUsername = username.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = Self.normalize(trimmedAddress) else {
            throw APIError(code: nil, message: "请输入正确的服务器地址，例如 http://192.168.1.10:8080")
        }
        guard !trimmedUsername.isEmpty else {
            throw APIError(code: nil, message: "请输入用户名")
        }
        guard !password.isEmpty else {
            throw APIError(code: nil, message: "请输入密码")
        }

        let client = APIClient(baseURL: url)
        let challenge = try await client.challenge()
        let encryptedPassword = try RSAEncryptor.encrypt(password, publicKeyPEM: challenge.publicKey)
        let loginData = try await client.login(
            username: trimmedUsername,
            encryptedPassword: encryptedPassword,
            challenge: challenge.id
        )
        guard !loginData.token.isEmpty else {
            throw APIError(code: nil, message: "登录失败：服务器未返回有效凭证")
        }

        token = loginData.token
        self.serverAddress = trimmedAddress
        let displayName = loginData.userInfo?.name ?? ""
        userName = displayName.isEmpty ? trimmedUsername : displayName

        KeychainStore.save(loginData.token, for: Keys.token)
        UserDefaults.standard.set(trimmedAddress, forKey: Keys.serverAddress)
        UserDefaults.standard.set(trimmedUsername, forKey: Keys.username)
    }

    func logout() {
        token = nil
        KeychainStore.delete(Keys.token)
    }

    /// 服务端返回 401（Token 过期或被清理）时自动退出登录
    func handleAuthFailureIfNeeded(_ error: Error) {
        if let apiError = error as? APIError, apiError.code == 401 {
            logout()
        }
    }

    /// 规范化服务器地址：补全 http:// 并去掉末尾斜杠
    static func normalize(_ raw: String) -> URL? {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        let lower = text.lowercased()
        if !lower.hasPrefix("http://") && !lower.hasPrefix("https://") {
            text = "http://" + text
        }
        while text.hasSuffix("/") {
            text.removeLast()
        }
        guard let components = URLComponents(string: text),
              let host = components.host, !host.isEmpty else {
            return nil
        }
        return components.url
    }
}

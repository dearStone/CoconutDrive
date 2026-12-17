import Foundation
import Observation

@MainActor
@Observable
final class LoginViewModel {
    var serverAddress: String
    var username: String
    var password: String = ""
    var isSubmitting = false
    var errorMessage: String?

    private enum Keys {
        static let serverAddress = "coconut.serverAddress"
        static let username = "coconut.username"
    }

    init() {
        serverAddress = UserDefaults.standard.string(forKey: Keys.serverAddress) ?? ""
        username = UserDefaults.standard.string(forKey: Keys.username) ?? ""
    }

    func submit(session: SessionStore) async {
        guard !isSubmitting else { return }
        errorMessage = nil
        isSubmitting = true
        defer { isSubmitting = false }
        do {
            try await session.login(serverAddress: serverAddress, username: username, password: password)
        } catch {
            errorMessage = error.friendlyMessage
        }
    }
}

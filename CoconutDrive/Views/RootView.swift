import SwiftUI

/// 根据登录状态切换登录页 / 文件浏览页
struct RootView: View {
    @Environment(SessionStore.self) private var session

    var body: some View {
        if session.isLoggedIn {
            HomeView()
        } else {
            LoginView()
        }
    }
}

import SwiftUI

/// 登录后的主界面：NavigationStack + 文件浏览
struct HomeView: View {
    @Environment(SessionStore.self) private var session

    var body: some View {
        NavigationStack {
            DirectoryView(folderID: "", folderName: "")
                .navigationDestination(for: FolderNode.self) { node in
                    DirectoryView(folderID: node.id, folderName: node.name)
                }
                .navigationDestination(for: FileItem.self) { file in
                    FileDetailView(file: file)
                }
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        accountMenu
                    }
                }
        }
    }

    private var accountMenu: some View {
        Menu {
            Section {
                Label(session.userName.isEmpty ? "已登录" : session.userName, systemImage: "person.crop.circle")
                if let server = session.serverURL?.absoluteString {
                    Text(server)
                }
            }
            Button(role: .destructive) {
                session.logout()
            } label: {
                Label("退出登录", systemImage: "rectangle.portrait.and.arrow.right")
            }
        } label: {
            Image(systemName: "person.crop.circle")
                .font(.title3)
        }
    }
}

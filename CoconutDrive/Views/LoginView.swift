import SwiftUI

struct LoginView: View {
    @Environment(SessionStore.self) private var session
    @State private var model = LoginViewModel()

    var body: some View {
        ScrollView {
            VStack(spacing: 26) {
                brandHeader
                formCard
                submitButton
                if let errorMessage = model.errorMessage {
                    Text(errorMessage)
                        .font(.footnote)
                        .foregroundStyle(.red)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 8)
                }
            }
            .padding(.horizontal, 24)
            .padding(.top, 72)
            .padding(.bottom, 32)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Color(uiColor: .systemGroupedBackground))
    }

    private var brandHeader: some View {
        VStack(spacing: 12) {
            Image(systemName: "cloud.fill")
                .font(.system(size: 46))
                .foregroundStyle(.tint)
                .frame(width: 92, height: 92)
                .background(Color.accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            Text("椰子云盘")
                .font(.title.bold())
            Text("登录后即可浏览并下载您的文件")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }

    private var formCard: some View {
        VStack(spacing: 14) {
            fieldLabel("服务器地址")
            TextField("例如 http://192.168.1.10:8080", text: $model.serverAddress)
                .keyboardType(.URL)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .textFieldStyle(.roundedBorder)

            fieldLabel("用户名")
            TextField("请输入用户名", text: $model.username)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .textFieldStyle(.roundedBorder)

            fieldLabel("密码")
            SecureField("请输入密码", text: $model.password)
                .textContentType(.password)
                .textFieldStyle(.roundedBorder)
                .onSubmit { submit() }
        }
        .padding(18)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func fieldLabel(_ text: String) -> some View {
        HStack {
            Text(text)
                .font(.footnote)
                .foregroundStyle(.secondary)
            Spacer()
        }
        .padding(.bottom, -8)
    }

    private var submitButton: some View {
        Button {
            submit()
        } label: {
            ZStack {
                Text("登 录")
                    .font(.headline)
                    .opacity(model.isSubmitting ? 0 : 1)
                if model.isSubmitting {
                    ProgressView()
                        .tint(.white)
                }
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.borderedProminent)
        .controlSize(.large)
        .disabled(model.isSubmitting)
    }

    private func submit() {
        Task { await model.submit(session: session) }
    }
}

import SwiftUI

struct PasswordRecoveryView: View {
    @EnvironmentObject private var appState: AppState
    @State private var password = ""
    @State private var confirmation = ""
    @State private var isSaving = false
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                SectionPanel(title: "Choose a new password", subtitle: "Your recovery link has been verified.") {
                    SecureField("New password", text: $password)
                        .textContentType(.newPassword).fieldStyle()
                    SecureField("Confirm new password", text: $confirmation)
                        .textContentType(.newPassword).fieldStyle()
                    Text("Use at least 8 characters.").font(.footnote).foregroundStyle(.secondary)
                    if let errorMessage { Text(errorMessage).foregroundStyle(BrandColors.error).font(.callout) }
                    Button {
                        Task {
                            isSaving = true
                            defer { isSaving = false }
                            do { try await appState.finishPasswordRecovery(password) }
                            catch { errorMessage = error.localizedDescription }
                        }
                    } label: {
                        if isSaving { ProgressView().tint(.white).frame(maxWidth: .infinity) }
                        else { Text("Update password").frame(maxWidth: .infinity) }
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    .disabled(isSaving || password.count < 8 || password != confirmation)
                }
                .padding(20)
            }
            .background(BrandBackground())
            .navigationTitle("Reset password")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { Task { await appState.signOut() } }.disabled(isSaving)
                }
            }
        }
        .interactiveDismissDisabled()
    }
}

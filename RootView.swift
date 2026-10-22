import SwiftUI

struct RootView: View {
    @EnvironmentObject private var appState: AppState

    var body: some View {
        Group {
            if appState.isRestoringSession {
                ProgressView()
                    .tint(BrandColors.violet)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(BrandBackground())
            } else if appState.hasCompletedOnboarding {
                TodayView()
            } else {
                OnboardingView()
            }
        }
        .tint(BrandColors.violet)
        .onOpenURL { url in
            Task { await appState.handleRecoveryURL(url) }
        }
        .sheet(isPresented: $appState.isRecoveringPassword) {
            PasswordRecoveryView()
                .environmentObject(appState)
        }
        .alert("Account recovery", isPresented: Binding(
            get: { appState.recoveryMessage != nil },
            set: { if !$0 { appState.recoveryMessage = nil } }
        )) {
            Button("OK") { appState.recoveryMessage = nil }
        } message: { Text(appState.recoveryMessage ?? "") }
        .task {
            await appState.restoreSessionIfAvailable()
        }
    }
}

#Preview {
    RootView()
        .environmentObject(AppState())
}

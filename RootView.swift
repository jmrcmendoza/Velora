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
        .preferredColorScheme(.light)
        .task {
            await appState.restoreSessionIfAvailable()
        }
    }
}

#Preview {
    RootView()
        .environmentObject(AppState())
}

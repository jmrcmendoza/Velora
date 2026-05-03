import SwiftUI

struct RootView: View {
    @EnvironmentObject private var appState: AppState

    var body: some View {
        Group {
            if appState.hasCompletedOnboarding {
                TodayView()
            } else {
                OnboardingView()
            }
        }
        .preferredColorScheme(.light)
    }
}

#Preview {
    RootView()
        .environmentObject(AppState())
}


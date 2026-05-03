import SwiftUI

struct OnboardingView: View {
    @EnvironmentObject private var appState: AppState
    @State private var authMode: AuthMode = .register
    @State private var displayName = ""
    @State private var email = ""
    @State private var password = ""
    @State private var ageRange: AgeRange = .twentyFiveTo34
    @State private var sex: BiologicalSex = .preferNotToSay
    @State private var targetBodyDirection: TargetBodyDirection = .maintain
    @State private var activityLevel: ActivityLevel = .moderate
    @State private var coachingTone: CoachingTone = .calm
    @State private var importantNotes = ""
    @State private var isAuthenticating = false
    @State private var authMessage: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    header
                    accountSection
                    profileSection
                    notesSection
                    disclaimer
                    continueButton
                }
                .padding(24)
            }
            .background(BrandColors.ivory.ignoresSafeArea())
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Velora")
                .font(.system(size: 42, weight: .semibold, design: .rounded))
                .foregroundStyle(BrandColors.evergreen)
            Text("Personal wellness, guided intelligently.")
                .font(.title3.weight(.medium))
                .foregroundStyle(BrandColors.charcoal)
            Text("Set up your private profile so coaching can match your goals, routine, and preferences.")
                .font(.body)
                .foregroundStyle(BrandColors.charcoal.opacity(0.72))
        }
    }

    private var accountSection: some View {
        SectionPanel(title: "Account") {
            Picker("Mode", selection: $authMode) {
                ForEach(AuthMode.allCases) { mode in
                    Text(mode.title).tag(mode)
                }
            }
            .pickerStyle(.segmented)

            TextField("Name", text: $displayName)
                .textContentType(.name)
                .fieldStyle()
            TextField("Email", text: $email)
                .textContentType(.emailAddress)
                .textInputAutocapitalization(.never)
                .keyboardType(.emailAddress)
                .fieldStyle()
            SecureField("Password", text: $password)
                .textContentType(authMode == .register ? .newPassword : .password)
                .fieldStyle()

            if let authMessage {
                Text(authMessage)
                    .font(.footnote)
                    .foregroundStyle(BrandColors.charcoal.opacity(0.72))
            }
        }
    }

    private var profileSection: some View {
        SectionPanel(title: "Profile") {
            Picker("Age", selection: $ageRange) {
                ForEach(AgeRange.allCases) { option in
                    Text(option.rawValue).tag(option)
                }
            }
            Picker("Sex", selection: $sex) {
                ForEach(BiologicalSex.allCases) { option in
                    Text(option.rawValue).tag(option)
                }
            }
            Picker("Goal", selection: $targetBodyDirection) {
                ForEach(TargetBodyDirection.allCases) { option in
                    Text(option.rawValue).tag(option)
                }
            }
            Picker("Activity", selection: $activityLevel) {
                ForEach(ActivityLevel.allCases) { option in
                    Text(option.rawValue).tag(option)
                }
            }
            Picker("Tone", selection: $coachingTone) {
                ForEach(CoachingTone.allCases) { option in
                    Text(option.rawValue).tag(option)
                }
            }
        }
    }

    private var notesSection: some View {
        SectionPanel(title: "Important Notes") {
            TextEditor(text: $importantNotes)
                .frame(minHeight: 96)
                .padding(10)
                .background(.white)
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(BrandColors.sage.opacity(0.7), lineWidth: 1)
                )
        }
    }

    private var disclaimer: some View {
        Text("Velora provides general wellness guidance. It does not diagnose, treat, or replace professional medical advice.")
            .font(.footnote)
            .foregroundStyle(BrandColors.charcoal.opacity(0.68))
    }

    private var continueButton: some View {
        Button {
            Task {
                await authenticateAndContinue()
            }
        } label: {
            if isAuthenticating {
                ProgressView()
                    .tint(.white)
                    .frame(maxWidth: .infinity)
            } else {
                Text(authMode.buttonTitle)
                    .frame(maxWidth: .infinity)
            }
        }
        .disabled(isAuthenticating || email.isEmpty || password.isEmpty)
        .buttonStyle(PrimaryButtonStyle())
    }

    private func authenticateAndContinue() async {
        isAuthenticating = true
        authMessage = nil

        defer {
            isAuthenticating = false
        }

        do {
            let supabaseService = try SupabaseService()
            let authService = AuthService(supabaseService: supabaseService)
            let profileSyncService = ProfileSyncService(supabaseService: supabaseService)
            let importantNotesSyncService = ImportantNotesSyncService(supabaseService: supabaseService)
            let aiContextSyncService = AIContextSyncService(supabaseService: supabaseService)
            let user: AuthenticatedUser

            switch authMode {
            case .register:
                user = try await authService.register(email: email, password: password)
            case .signIn:
                user = try await authService.signIn(email: email, password: password)
            }

            guard !user.requiresEmailConfirmation else {
                authMessage = "Check your email to confirm your Velora account, then sign in."
                return
            }

            let profile = UserProfile(
                id: user.id,
                displayName: displayName.isEmpty ? "Friend" : displayName,
                ageRange: ageRange,
                sex: sex,
                heightCm: nil,
                currentWeightKg: nil,
                targetBodyDirection: targetBodyDirection,
                activityLevel: activityLevel,
                dietaryPreferences: [],
                dietaryRestrictions: [],
                typicalMealSchedule: "",
                coachingTone: coachingTone,
                importantNotes: importantNotes
                    .split(separator: "\n")
                    .map { String($0).trimmingCharacters(in: .whitespacesAndNewlines) }
                    .filter { !$0.isEmpty },
                updatedAt: .now
            )

            try await profileSyncService.upsertProfile(profile)
            try await importantNotesSyncService.replaceActiveNotes(profile.importantNotes, for: user.id)
            try await aiContextSyncService.upsertContext(for: profile)
            appState.completeOnboarding(with: profile, user: user)
        } catch {
            authMessage = error.localizedDescription
        }
    }
}

private enum AuthMode: String, CaseIterable, Identifiable {
    case register
    case signIn

    var id: String { rawValue }

    var title: String {
        switch self {
        case .register:
            "Register"
        case .signIn:
            "Sign In"
        }
    }

    var buttonTitle: String {
        switch self {
        case .register:
            "Create Account"
        case .signIn:
            "Sign In"
        }
    }
}

#Preview {
    OnboardingView()
        .environmentObject(AppState())
}

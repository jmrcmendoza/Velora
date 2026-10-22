import SwiftUI

struct OnboardingView: View {
    @EnvironmentObject private var appState: AppState
    @State private var currentStep: OnboardingStep = .account
    @State private var authMode: AuthMode = .signIn
    @State private var displayName = ""
    @State private var email = ""
    @State private var password = ""
    @State private var ageRange: AgeRange?
    @State private var sex: BiologicalSex?
    @State private var heightCm = ""
    @State private var currentWeightKg = ""
    @State private var targetBodyDirection: TargetBodyDirection = .maintain
    @State private var activityLevel: ActivityLevel = .moderate
    @State private var coachingTone: CoachingTone = .calm
    @State private var dietaryPreferences = Set<DietaryPreference>()
    @State private var dietaryRestrictions = Set<DietaryRestriction>()
    @State private var typicalMealSchedule: MealSchedule = .balanced
    @State private var workoutLocation: WorkoutLocation = .home
    @State private var trainingExperience: TrainingExperience = .beginner
    @State private var currentFitnessLevel: CurrentFitnessLevel = .starting
    @State private var preferredWorkoutDurationMinutes = 30.0
    @State private var weeklyWorkoutTarget = 3.0
    @State private var availableEquipment = Set<WorkoutEquipment>()
    @State private var workoutLimitationsNote = ""
    @State private var importantNotes = ""
    @State private var skippedSteps = Set<OnboardingStep>()
    @State private var isAuthenticating = false
    @State private var authMessage: String?
    @State private var pendingProfileUser: AuthenticatedUser?
    @State private var failedAuthAttemptCount = 0
    @State private var authCooldownEndsAt: Date?
    @State private var authCooldownRemainingSeconds = 0

    private let maxFailedAuthAttempts = 3
    private let authCooldownDurationSeconds = 30

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    header
                    if authMode == .register { onboardingProgress }
                    stepContent
                    disclaimer
                    navigationControls
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 30)
            }
            .background(BrandBackground())
        }
        .task(id: authCooldownEndsAt) {
            await updateAuthCooldownCountdown()
        }
    }

    private var onboardingProgress: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Step \(currentStep.index + 1) of \(OnboardingStep.allCases.count)")
                .font(.caption.weight(.semibold))
                .foregroundStyle(BrandColors.evergreen)
            ProgressView(value: Double(currentStep.index + 1), total: Double(OnboardingStep.allCases.count))
                .tint(BrandColors.evergreen)
            Text("Personal details are optional. You can update them in Settings anytime.")
                .font(.footnote)
                .foregroundStyle(BrandColors.charcoal.opacity(0.74))
        }
        .accessibilityElement(children: .combine)
    }

    private func skipCurrentStep() {
        skippedSteps.insert(currentStep)
        switch currentStep {
        case .goal:
            targetBodyDirection = .maintain
            coachingTone = .calm
        case .body:
            ageRange = nil
            sex = nil
            heightCm = ""
            currentWeightKg = ""
        case .notes:
            importantNotes = ""
        case .routine:
            activityLevel = .moderate
            typicalMealSchedule = .balanced
            dietaryPreferences = []
            dietaryRestrictions = []
        case .workout:
            workoutLocation = .home
            trainingExperience = .beginner
            currentFitnessLevel = .starting
            preferredWorkoutDurationMinutes = 30
            weeklyWorkoutTarget = 3
            availableEquipment = []
            workoutLimitationsNote = ""
        default:
            break
        }
        moveForward(markAsSkipped: true)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 14) {
                VeloraMark(size: 56)

                VStack(alignment: .leading, spacing: 2) {
                    Text("Velora")
                        .font(.largeTitle.weight(.semibold))
                        .foregroundStyle(BrandColors.evergreen)
                    Text("AI Wellness Coach")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(BrandColors.violet)
                }
            }

            Text("Personal wellness, guided intelligently.")
                .font(.title2.weight(.semibold))
                .foregroundStyle(BrandColors.charcoal)
            Text(headerSubtitle)
                .font(.callout)
                .lineSpacing(2)
                .foregroundStyle(BrandColors.charcoal.opacity(0.74))
        }
    }

    private var headerSubtitle: String {
        switch authMode {
        case .register:
            "Connect your health data, track meals with confidence, and receive daily guidance shaped around your life."
        case .signIn:
            "Sign in to continue your calm daily wellness guidance."
        case .resetPassword:
            "We will email you a secure link to choose a new password."
        }
    }

    @ViewBuilder
    private var stepContent: some View {
        switch currentStep {
        case .account:
            accountSection
        case .goal:
            goalSection
        case .body:
            bodySection
        case .routine:
            routineSection
        case .workout:
            workoutSection
        case .notes:
            notesSection
        case .review:
            reviewSection
        }
    }

    private var accountSection: some View {
        SectionPanel(title: authMode.accountTitle, subtitle: authMode.accountSubtitle) {
            if authMode == .register {
                TextField("Name", text: $displayName)
                    .textContentType(.name)
                    .accessibilityLabel("Name")
                    .fieldStyle()
            }

            TextField("Email", text: $email)
                .textContentType(.emailAddress)
                .accessibilityLabel("Email")
                .textInputAutocapitalization(.never)
                .keyboardType(.emailAddress)
                .fieldStyle()
            if authMode != .resetPassword {
                SecureField("Password", text: $password)
                    .textContentType(authMode == .signIn ? .password : .newPassword)
                    .accessibilityLabel("Password")
                    .fieldStyle()
            }

            if let authMessage {
                Text(authMessage)
                    .font(.footnote)
                    .foregroundStyle(BrandColors.charcoal.opacity(0.72))
            }
        }
    }

    private var goalSection: some View {
        SectionPanel(
            title: "What are you working toward?",
            subtitle: "This helps Velora shape coaching without turning wellness into a strict program."
        ) {
            SingleChoiceQuestion(
                selection: $targetBodyDirection,
                options: TargetBodyDirection.allCases,
                label: \.rawValue
            )
            SingleChoiceQuestion(
                title: "Preferred coaching style",
                selection: $coachingTone,
                options: CoachingTone.allCases,
                label: \.rawValue
            )
        }
    }

    private var bodySection: some View {
        SectionPanel(
            title: "Personal profile",
            subtitle: "Optional details improve meal and activity guidance."
        ) {
            Picker("Age range", selection: $ageRange) {
                Text("Not provided").tag(nil as AgeRange?)
                ForEach(AgeRange.allCases) { option in
                    Text(option.rawValue).tag(Optional(option))
                }
            }
            .tint(BrandColors.evergreen)
            Picker("Sex", selection: $sex) {
                Text("Not provided").tag(nil as BiologicalSex?)
                ForEach(BiologicalSex.allCases) { option in
                    Text(option.rawValue).tag(Optional(option))
                }
            }
            .tint(BrandColors.evergreen)
            TextField("Height in cm", text: $heightCm)
                .accessibilityLabel("Height in centimeters")
                .keyboardType(.decimalPad)
                .fieldStyle()
            TextField("Current weight in kg", text: $currentWeightKg)
                .accessibilityLabel("Current weight in kilograms")
                .keyboardType(.decimalPad)
                .fieldStyle()
        }
    }

    private var routineSection: some View {
        SectionPanel(
            title: "Daily rhythm",
            subtitle: "Choose the patterns closest to your usual life."
        ) {
            SingleChoiceQuestion(
                title: "Activity level",
                selection: $activityLevel,
                options: ActivityLevel.allCases,
                label: \.rawValue
            )
            SingleChoiceQuestion(
                title: "Typical meal rhythm",
                selection: $typicalMealSchedule,
                options: MealSchedule.allCases,
                label: \.rawValue
            )
            MultiChoiceQuestion(
                title: "Diet preferences",
                selections: $dietaryPreferences,
                options: DietaryPreference.allCases,
                label: \.rawValue
            )
            MultiChoiceQuestion(
                title: "Diet restrictions",
                selections: $dietaryRestrictions,
                options: DietaryRestriction.allCases,
                label: \.rawValue
            )
        }
    }

    private var notesSection: some View {
        SectionPanel(
            title: "Important notes",
            subtitle: "Add injuries, schedule constraints, foods to avoid, or anything coaching should remember."
        ) {
            TextEditor(text: $importantNotes)
                .accessibilityLabel("Important notes for your coach")
                .frame(minHeight: 96)
                .padding(10)
                .background(BrandColors.surface)
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(BrandColors.sage.opacity(0.7), lineWidth: 1)
                )
        }
    }

    private var workoutSection: some View {
        SectionPanel(
            title: "Workout setup",
            subtitle: "A few basics help Velora avoid generic routines."
        ) {
            SingleChoiceQuestion(
                title: "Usual workout location",
                selection: $workoutLocation,
                options: WorkoutLocation.allCases,
                label: \.rawValue
            )

            SingleChoiceQuestion(
                title: "Training experience",
                selection: $trainingExperience,
                options: TrainingExperience.allCases,
                label: \.rawValue
            )

            SingleChoiceQuestion(
                title: "Current fitness level",
                selection: $currentFitnessLevel,
                options: CurrentFitnessLevel.allCases,
                label: \.rawValue
            )

            MultiChoiceQuestion(
                title: "Available equipment",
                selections: $availableEquipment,
                options: WorkoutEquipment.allCases,
                label: \.rawValue
            )

            workoutSlider(title: "Preferred duration", value: $preferredWorkoutDurationMinutes, range: 5...120, suffix: " min", step: 5)
            workoutSlider(title: "Weekly target", value: $weeklyWorkoutTarget, range: 1...7, suffix: "x", step: 1)

            VStack(alignment: .leading, spacing: 8) {
                Text("Workout limitations")
                    .font(.callout.weight(.semibold))
                    .foregroundStyle(BrandColors.charcoal)

                TextEditor(text: $workoutLimitationsNote)
                    .accessibilityLabel("Workout limitations")
                    .frame(minHeight: 86)
                    .padding(10)
                    .background(BrandColors.surface)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8)
                            .stroke(BrandColors.sage.opacity(0.7), lineWidth: 1)
                    )
            }
        }
    }

    private var reviewSection: some View {
        SectionPanel(title: "Review", subtitle: "A quick check before Velora saves your profile.") {
            MetricRow(label: "Name", value: displayName.isEmpty ? "Friend" : displayName)
            MetricRow(label: "Goal", value: skippedSteps.contains(.goal) ? "Default: \(targetBodyDirection.rawValue)" : targetBodyDirection.rawValue)
            MetricRow(label: "Age", value: ageRange?.rawValue ?? "Not provided")
            if let height = parsedHeightCm {
                MetricRow(label: "Height", value: "\(formattedNumber(height)) cm")
            }
            if let weight = parsedCurrentWeightKg {
                MetricRow(label: "Current weight", value: "\(formattedNumber(weight)) kg")
            }
            MetricRow(label: "Activity", value: skippedSteps.contains(.routine) ? "Default: \(activityLevel.rawValue)" : activityLevel.rawValue)
            MetricRow(label: "Meal rhythm", value: skippedSteps.contains(.routine) ? "Not provided" : typicalMealSchedule.rawValue)
            MetricRow(label: "Tone", value: coachingTone.rawValue)
            MetricRow(label: "Workout", value: "\(skippedSteps.contains(.workout) ? "Default: " : "")\(workoutLocation.rawValue), \(Int(preferredWorkoutDurationMinutes)) min")
            MetricRow(label: "Training", value: "\(trainingExperience.rawValue), \(Int(weeklyWorkoutTarget))x/week")

            if !availableEquipment.isEmpty {
                MetricRow(label: "Equipment", value: availableEquipment.displayText)
            }

            if !dietaryPreferences.isEmpty {
                MetricRow(label: "Food preferences", value: dietaryPreferences.displayText)
            }

            if !dietaryRestrictions.isEmpty {
                MetricRow(label: "Restrictions", value: dietaryRestrictions.displayText)
            }
        }
    }

    private var parsedHeightCm: Double? {
        NutritionNumber.parse(heightCm)
    }

    private var parsedCurrentWeightKg: Double? {
        NutritionNumber.parse(currentWeightKg)
    }

    private var disclaimer: some View {
        Text("Velora provides general wellness guidance. It does not diagnose, treat, or replace professional medical advice.")
            .font(.footnote)
            .lineSpacing(2)
            .foregroundStyle(BrandColors.charcoal.opacity(0.68))
    }

    private func workoutSlider(
        title: String,
        value: Binding<Double>,
        range: ClosedRange<Double>,
        suffix: String,
        step: Double
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(title)
                    .font(.callout.weight(.semibold))
                    .foregroundStyle(BrandColors.charcoal)
                Spacer()
                Text("\(Int(value.wrappedValue))\(suffix)")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(BrandColors.violet)
            }

            Slider(value: value, in: range, step: step)
                .accessibilityLabel(title)
                .accessibilityValue("\(Int(value.wrappedValue))\(suffix)")
                .tint(BrandColors.violet)
        }
    }

    private var navigationControls: some View {
        VStack(spacing: 12) {
            HStack(spacing: 12) {
                if currentStep != .account && authMode == .register {
                    Button {
                        moveBack()
                    } label: {
                        Text("Back")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(SecondaryButtonStyle())
                }

                Button {
                    primaryAction()
                } label: {
                    if isAuthenticating {
                        ProgressView()
                            .tint(.white)
                            .frame(maxWidth: .infinity)
                    } else {
                        Text(primaryButtonTitle)
                            .frame(maxWidth: .infinity)
                    }
                }
                .disabled(!canUsePrimaryAction)
                .buttonStyle(PrimaryButtonStyle())
            }

            if authMode == .register && currentStep != .account && currentStep != .review {
                Button("Skip for now") {
                    skipCurrentStep()
                }
                .accessibilityHint("You can add these details in Settings later.")
                .font(.callout.weight(.semibold))
                .foregroundStyle(BrandColors.evergreen)
            }

            if authMode == .signIn {
                Button {
                    startPasswordReset()
                } label: {
                    Text("Forgot password?")
                        .font(.callout.weight(.semibold))
                }
                .foregroundStyle(BrandColors.violet)

                Button {
                    startRegistration()
                } label: {
                    Text("New to Velora? Create an account")
                        .font(.callout.weight(.semibold))
                }
                .foregroundStyle(BrandColors.evergreen)
            } else if authMode == .resetPassword {
                Button("Back to sign in") {
                    startSignIn()
                }
                .font(.callout.weight(.semibold))
                .foregroundStyle(BrandColors.evergreen)
            } else if currentStep == .account {
                Button("Already have an account? Sign in") {
                    startSignIn()
                }
                .font(.callout.weight(.semibold))
                .foregroundStyle(BrandColors.evergreen)
            }
        }
    }

    private var primaryButtonTitle: String {
        if isAuthSubmissionStep && isAuthCooldownActive {
            return "Try again in \(authCooldownRemainingSeconds)s"
        }

        switch authMode {
        case .signIn:
            return "Sign In"
        case .resetPassword:
            return "Send recovery email"
        case .register:
            break
        }

        if currentStep == .review {
            return authMode.buttonTitle
        }

        return "Continue"
    }

    private var canUsePrimaryAction: Bool {
        guard !isAuthenticating else {
            return false
        }

        if isAuthSubmissionStep && isAuthCooldownActive {
            return false
        }

        if authMode == .signIn {
            return !email.isEmpty && !password.isEmpty
        }

        if authMode == .resetPassword {
            return !email.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }

        switch currentStep {
        case .account:
            return !displayName.isEmpty && !email.isEmpty && !password.isEmpty
        default:
            return true
        }
    }

    private var isAuthSubmissionStep: Bool {
        authMode == .signIn || authMode == .resetPassword || currentStep == .review
    }

    private var isAuthCooldownActive: Bool {
        guard let authCooldownEndsAt else {
            return false
        }

        return authCooldownEndsAt > .now
    }

    private func primaryAction() {
        guard !(isAuthSubmissionStep && isAuthCooldownActive) else {
            return
        }

        if authMode == .resetPassword {
            Task {
                await requestRecoveryEmail()
            }
            return
        }

        if authMode == .signIn || currentStep == .review {
            Task {
                await authenticateAndContinue()
            }
            return
        }

        moveForward()
    }

    private func moveForward(markAsSkipped: Bool = false) {
        if !markAsSkipped { skippedSteps.remove(currentStep) }
        guard let nextStep = currentStep.next else {
            return
        }

        currentStep = nextStep
    }

    private func moveBack() {
        guard let previousStep = currentStep.previous else {
            return
        }

        currentStep = previousStep
    }

    private func startRegistration() {
        authMode = .register
        currentStep = .account
        authMessage = nil
    }

    private func startSignIn() {
        authMode = .signIn
        currentStep = .account
        authMessage = nil
    }

    private func startPasswordReset() {
        authMode = .resetPassword
        currentStep = .account
        password = ""
        authMessage = nil
    }

    private func requestRecoveryEmail() async {
        isAuthenticating = true
        authMessage = nil
        defer { isAuthenticating = false }
        do {
            try await AuthService().requestPasswordRecovery(email: email)
            authMode = .signIn
            password = ""
            resetAuthCooldown()
            authMessage = "If this email has a Velora account, a recovery link is on its way. Open it on this device to choose a new password."
        } catch {
            if !recordFailedAuthAttempt() { authMessage = userFacingAuthMessage(for: error) }
        }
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

            if let pendingProfileUser {
                user = pendingProfileUser
            } else {
                switch authMode {
                case .register:
                    user = try await authService.register(email: email, password: password)
                case .signIn:
                    user = try await authService.signIn(email: email, password: password)
                case .resetPassword:
                    authMessage = "Reset your password first, then sign in."
                    return
                }
            }

            guard !user.requiresEmailConfirmation else {
                authMessage = "Check your email to confirm your Velora account, then sign in."
                resetAuthCooldown()
                return
            }

            if authMode == .signIn {
                guard var profile = try await profileSyncService.fetchProfile(for: user.id) else {
                    pendingProfileUser = user
                    displayName = displayName.isEmpty ? "Friend" : displayName
                    authMode = .register
                    currentStep = .goal
                    authMessage = "Finish your Velora profile to continue."
                    return
                }

                profile.importantNotes = try await importantNotesSyncService.fetchActiveNotes(for: user.id)
                appState.completeOnboarding(with: profile, user: user)
                resetAuthCooldown()
                return
            }

            let profile = UserProfile(
                id: pendingProfileUser?.id ?? user.id,
                displayName: displayName.isEmpty ? "Friend" : displayName,
                ageRange: ageRange,
                sex: sex,
                heightCm: parsedHeightCm,
                currentWeightKg: parsedCurrentWeightKg,
                targetBodyDirection: targetBodyDirection,
                activityLevel: activityLevel,
                dietaryPreferences: dietaryPreferences.map(\.rawValue).sorted(),
                dietaryRestrictions: dietaryRestrictions.map(\.rawValue).sorted(),
                typicalMealSchedule: skippedSteps.contains(.routine) ? "" : typicalMealSchedule.rawValue,
                coachingTone: coachingTone,
                workoutLocation: workoutLocation,
                trainingExperience: trainingExperience,
                currentFitnessLevel: currentFitnessLevel,
                preferredWorkoutDurationMinutes: Int(preferredWorkoutDurationMinutes),
                weeklyWorkoutTarget: Int(weeklyWorkoutTarget),
                availableEquipment: availableEquipment.map(\.rawValue).sorted(),
                preferredFocusAreas: [],
                preferredExercises: [],
                dislikedExercises: [],
                workoutLimitationsNote: workoutLimitationsNote.trimmingCharacters(in: .whitespacesAndNewlines),
                importantNotes: importantNotes
                    .split(separator: "\n")
                    .map { String($0).trimmingCharacters(in: .whitespacesAndNewlines) }
                    .filter { !$0.isEmpty },
                updatedAt: .now
            )

            try await profileSyncService.upsertProfile(profile)
            try await importantNotesSyncService.replaceActiveNotes(profile.importantNotes, for: profile.id)
            try await aiContextSyncService.upsertContext(for: profile)
            appState.completeOnboarding(with: profile, user: pendingProfileUser ?? user)
            pendingProfileUser = nil
            resetAuthCooldown()
        } catch {
            let didStartCooldown = recordFailedAuthAttempt()
            if !didStartCooldown {
                authMessage = userFacingAuthMessage(for: error)
            }
        }
    }

    private func recordFailedAuthAttempt() -> Bool {
        failedAuthAttemptCount += 1

        guard failedAuthAttemptCount >= maxFailedAuthAttempts else {
            return false
        }

        let remainingSeconds = authCooldownDurationSeconds
        authCooldownRemainingSeconds = remainingSeconds
        authCooldownEndsAt = Date().addingTimeInterval(TimeInterval(remainingSeconds))
        authMessage = "Too many attempts. Try again in \(remainingSeconds) seconds."
        return true
    }

    private func resetAuthCooldown() {
        failedAuthAttemptCount = 0
        authCooldownEndsAt = nil
        authCooldownRemainingSeconds = 0
    }

    private func updateAuthCooldownCountdown() async {
        while let authCooldownEndsAt {
            let remainingSeconds = max(0, Int(ceil(authCooldownEndsAt.timeIntervalSinceNow)))
            authCooldownRemainingSeconds = remainingSeconds

            guard remainingSeconds > 0 else {
                resetAuthCooldown()
                return
            }

            authMessage = "Too many attempts. Try again in \(remainingSeconds) seconds."

            do {
                try await Task.sleep(for: .seconds(1))
            } catch {
                return
            }
        }
    }

    private func userFacingAuthMessage(for error: Error) -> String {
        let message = error.localizedDescription
        let normalizedMessage = message.lowercased()

        if normalizedMessage.contains("family invite list")
            || normalizedMessage.contains("not on the velora")
            || normalizedMessage.contains("403") {
            return "This email is not eligible for Velora access yet. Please use an approved account and try again."
        }

        return message
    }

    private func formattedNumber(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(0...1)))
    }
}

private enum OnboardingStep: String, CaseIterable, Identifiable {
    case account
    case goal
    case body
    case routine
    case workout
    case notes
    case review

    var id: String { rawValue }

    var index: Int {
        Self.allCases.firstIndex(of: self) ?? 0
    }

    var next: OnboardingStep? {
        let steps = Self.allCases
        let nextIndex = index + 1
        guard steps.indices.contains(nextIndex) else {
            return nil
        }
        return steps[nextIndex]
    }

    var previous: OnboardingStep? {
        let steps = Self.allCases
        let previousIndex = index - 1
        guard steps.indices.contains(previousIndex) else {
            return nil
        }
        return steps[previousIndex]
    }
}

private enum AuthMode: String, CaseIterable, Identifiable {
    case register
    case signIn
    case resetPassword

    var id: String { rawValue }

    var title: String {
        switch self {
        case .register:
            "Register"
        case .signIn:
            "Sign In"
        case .resetPassword:
            "Reset Password"
        }
    }

    var accountTitle: String {
        switch self {
        case .register:
            "Create your account"
        case .signIn:
            "Welcome back"
        case .resetPassword:
            "Reset password"
        }
    }

    var accountSubtitle: String {
        switch self {
        case .register:
            "Start with a private account, then tune Velora around your goals."
        case .signIn:
            "Use the account connected to your wellness profile."
        case .resetPassword:
            "Enter your account email. The recovery link verifies that this account belongs to you."
        }
    }

    var buttonTitle: String {
        switch self {
        case .register:
            "Create Account"
        case .signIn:
            "Sign In"
        case .resetPassword:
            "Reset password"
        }
    }
}

private enum MealSchedule: String, CaseIterable, Identifiable, Hashable {
    case balanced = "3 meals a day"
    case smallFrequent = "Small frequent meals"
    case intermittent = "Intermittent fasting"
    case variable = "Changes day to day"

    var id: String { rawValue }
}

private enum DietaryPreference: String, CaseIterable, Identifiable, Hashable {
    case highProtein = "High protein"
    case mostlyHomeCooked = "Mostly home-cooked"
    case plantForward = "Plant-forward"
    case quickMeals = "Quick meals"

    var id: String { rawValue }
}

private enum DietaryRestriction: String, CaseIterable, Identifiable, Hashable {
    case dairyFree = "Dairy-free"
    case glutenFree = "Gluten-free"
    case lowSodium = "Low sodium"
    case noPork = "No pork"
    case none = "None"

    var id: String { rawValue }
}

private struct SingleChoiceQuestion<Option: Identifiable & Hashable>: View {
    var title: String?
    @Binding var selection: Option
    var options: [Option]
    var label: KeyPath<Option, String>

    init(
        title: String? = nil,
        selection: Binding<Option>,
        options: [Option],
        label: KeyPath<Option, String>
    ) {
        self.title = title
        _selection = selection
        self.options = options
        self.label = label
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let title {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(BrandColors.charcoal)
            }

            LazyVGrid(columns: [GridItem(.adaptive(minimum: 132), spacing: 10)], spacing: 10) {
                ForEach(options) { option in
                    ChoiceButton(
                        title: option[keyPath: label],
                        isSelected: selection == option
                    ) {
                        selection = option
                    }
                }
            }
        }
    }
}

private struct MultiChoiceQuestion<Option: Identifiable & Hashable>: View {
    var title: String
    @Binding var selections: Set<Option>
    var options: [Option]
    var label: KeyPath<Option, String>

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(BrandColors.charcoal)

            LazyVGrid(columns: [GridItem(.adaptive(minimum: 132), spacing: 10)], spacing: 10) {
                ForEach(options) { option in
                    ChoiceButton(
                        title: option[keyPath: label],
                        isSelected: selections.contains(option)
                    ) {
                        toggle(option)
                    }
                }
            }
        }
    }

    private func toggle(_ option: Option) {
        if selections.contains(option) {
            selections.remove(option)
        } else {
            selections.insert(option)
        }
    }
}

private struct ChoiceButton: View {
    var title: String
    var isSelected: Bool
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if isSelected { Image(systemName: "checkmark.circle.fill").accessibilityHidden(true) }
                Text(title)
                    .font(.callout.weight(.semibold))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, minHeight: 48)
            .padding(.horizontal, 10)
        }
        .accessibilityLabel(title)
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
        .foregroundStyle(isSelected ? .white : BrandColors.evergreen)
        .background(isSelected ? BrandColors.buttonFill : BrandColors.sage.opacity(0.22))
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(isSelected ? BrandColors.gold.opacity(0.65) : BrandColors.sage.opacity(0.75), lineWidth: 1)
        )
    }
}

private struct SecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(BrandColors.evergreen)
            .padding(.vertical, 15)
            .background(configuration.isPressed ? BrandColors.sage.opacity(0.45) : BrandColors.surface)
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(BrandColors.sage.opacity(0.7), lineWidth: 1)
            )
    }
}

private extension Set where Element: RawRepresentable, Element.RawValue == String {
    var displayText: String {
        map(\.rawValue).sorted().joined(separator: ", ")
    }
}

#Preview {
    OnboardingView()
        .environmentObject(AppState())
}

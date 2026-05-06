import SwiftUI

struct WorkoutCoachView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var appState: AppState

    @State private var energyLevel = 3.0
    @State private var sorenessLevel = 1.0
    @State private var availableMinutes = 30.0
    @State private var notes = ""
    @State private var errorMessage: String?
    @State private var isSaving = false
    @State private var didSaveContext = false

    private var hasSavedWorkoutContextToday: Bool {
        if didSaveContext {
            return true
        }

        guard let latest = appState.latestCheckIn else {
            return false
        }

        return Calendar.current.isDate(latest.checkedInAt, inSameDayAs: .now)
    }

    private var workoutPlan: WorkoutPlan {
        WorkoutPlan.recommendation(
            energyLevel: Int(energyLevel),
            sorenessLevel: Int(sorenessLevel),
            availableMinutes: Int(availableMinutes),
            goal: appState.profile.targetBodyDirection,
            exerciseMinutesToday: appState.healthSnapshot.exerciseMinutes
        )
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    if !hasSavedWorkoutContextToday {
                        header
                        readinessCheck
                    }
                    workoutRoutine

                    if let errorMessage {
                        Text(errorMessage)
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(BrandColors.gold)
                    }

                    if !hasSavedWorkoutContextToday {
                        Button {
                            Task {
                                await saveWorkoutContext()
                            }
                        } label: {
                            HStack {
                                Spacer()
                                if isSaving {
                                    ProgressView()
                                        .tint(.white)
                                } else {
                                    Text("Get Today's Workout")
                                }
                                Spacer()
                            }
                        }
                        .buttonStyle(PrimaryButtonStyle())
                        .disabled(isSaving)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 24)
            }
            .background(BrandBackground())
            .navigationTitle("Workout")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if hasSavedWorkoutContextToday {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Done") {
                            dismiss()
                        }
                        .foregroundStyle(BrandColors.evergreen)
                    }
                } else {
                    ToolbarItem(placement: .topBarLeading) {
                        Button("Cancel") {
                            dismiss()
                        }
                        .foregroundStyle(BrandColors.evergreen)
                    }
                }
            }
            .onAppear {
                applyLatestWorkoutContext()
            }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 16) {
            BrandIconBadge(
                systemImage: "figure.strengthtraining.traditional",
                foregroundColor: .white,
                backgroundColor: BrandColors.evergreen
            )

            VStack(alignment: .leading, spacing: 8) {
                Text("Check readiness first")
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(BrandColors.evergreen)

                Text("A quick pre-workout check helps Velora choose the right intensity before any workout coaching runs.")
                    .font(.callout)
                    .lineSpacing(2)
                    .foregroundStyle(BrandColors.charcoal.opacity(0.74))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .panelStyle()
    }

    private var readinessCheck: some View {
        SectionPanel(title: "Before workout", subtitle: "Keep this quick. These are the only fields needed for now.") {
            VStack(spacing: 18) {
                workoutSlider(title: "Energy", value: $energyLevel, range: 1...5, suffix: "/5")
                workoutSlider(title: "Soreness", value: $sorenessLevel, range: 0...5, suffix: "/5")
                workoutSlider(title: "Available time", value: $availableMinutes, range: 0...120, suffix: " min", step: 5)
            }

            Divider()
                .overlay(BrandColors.sage.opacity(0.45))

            VStack(alignment: .leading, spacing: 8) {
                Text("Notes")
                    .font(.callout.weight(.semibold))
                    .foregroundStyle(BrandColors.charcoal)

                TextEditor(text: $notes)
                    .frame(minHeight: 96)
                    .scrollContentBackground(.hidden)
                    .padding(8)
                    .background(.white)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8)
                            .stroke(BrandColors.sage.opacity(0.7), lineWidth: 1)
                    )
            }
        }
    }

    private var workoutRoutine: some View {
        SectionPanel(title: hasSavedWorkoutContextToday ? "Today's workout" : "Workout preview", subtitle: hasSavedWorkoutContextToday ? "Ready for today." : "Local preview. AI is not called here.") {
            if hasSavedWorkoutContextToday {
                MetricRow(label: "Readiness", value: "Energy \(Int(energyLevel))/5, soreness \(Int(sorenessLevel))/5")
                MetricRow(label: "Time", value: "\(Int(availableMinutes)) min")

                if !notes.isEmpty {
                    Text(notes)
                        .font(.footnote)
                        .lineSpacing(2)
                        .foregroundStyle(BrandColors.charcoal.opacity(0.66))
                        .fixedSize(horizontal: false, vertical: true)
                }

                Divider()
                    .overlay(BrandColors.sage.opacity(0.45))
            }

            HStack(alignment: .top, spacing: 12) {
                BrandIconBadge(
                    systemImage: workoutPlan.systemImage,
                    foregroundColor: .white,
                    backgroundColor: BrandColors.violet
                )

                VStack(alignment: .leading, spacing: 6) {
                    Text(workoutPlan.title)
                        .font(.headline)
                        .foregroundStyle(BrandColors.charcoal)

                    Text(workoutPlan.summary)
                        .font(.subheadline)
                        .lineSpacing(2)
                        .foregroundStyle(BrandColors.charcoal.opacity(0.72))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Divider()
                .overlay(BrandColors.sage.opacity(0.45))

            Text(workoutPlan.action)
                .font(.callout.weight(.semibold))
                .lineSpacing(2)
                .foregroundStyle(BrandColors.evergreen)
                .fixedSize(horizontal: false, vertical: true)

            if hasSavedWorkoutContextToday {
                Divider()
                    .overlay(BrandColors.sage.opacity(0.45))

                VStack(alignment: .leading, spacing: 12) {
                    WorkoutRoutineRow(title: "Warm up", detail: workoutPlan.warmup)
                    WorkoutRoutineRow(title: "Main work", detail: workoutPlan.mainWork)
                    WorkoutRoutineRow(title: "Cool down", detail: workoutPlan.cooldown)
                }
            }
        }
    }

    private func workoutSlider(
        title: String,
        value: Binding<Double>,
        range: ClosedRange<Double>,
        suffix: String,
        step: Double = 1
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
                .tint(BrandColors.violet)
        }
    }

    private func applyLatestWorkoutContext() {
        guard let latest = appState.latestCheckIn else {
            return
        }

        energyLevel = Double(latest.energyLevel)
        sorenessLevel = Double(latest.sorenessLevel)
        availableMinutes = Double(latest.availableMinutes)
        notes = latest.notes
    }

    private func saveWorkoutContext() async {
        guard let user = appState.authenticatedUser else {
            errorMessage = "Sign in before creating today's workout."
            return
        }

        errorMessage = nil
        isSaving = true
        defer { isSaving = false }

        let checkIn = CheckIn(
            id: UUID(),
            userId: user.id,
            checkedInAt: .now,
            energyLevel: Int(energyLevel),
            hungerLevel: 3,
            stressLevel: 2,
            sorenessLevel: Int(sorenessLevel),
            availableMinutes: Int(availableMinutes),
            notes: notes.trimmingCharacters(in: .whitespacesAndNewlines)
        )

        do {
            try await appState.saveCheckIn(checkIn)
            didSaveContext = true
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

private struct WorkoutPlan {
    var title: String
    var summary: String
    var action: String
    var warmup: String
    var mainWork: String
    var cooldown: String
    var systemImage: String

    static func recommendation(
        energyLevel: Int,
        sorenessLevel: Int,
        availableMinutes: Int,
        goal: TargetBodyDirection,
        exerciseMinutesToday: Int
    ) -> WorkoutPlan {
        if availableMinutes < 15 {
            return WorkoutPlan(
                title: "Micro session",
                summary: "You have a small workout window, so the useful move is consistency, not a full routine.",
                action: "Do 8 to 12 minutes: warm up, one strength circuit, then stop cleanly.",
                warmup: "2 minutes easy movement.",
                mainWork: "6 to 8 minutes of squats, push-ups, and rows or band pulls.",
                cooldown: "1 to 2 minutes slow breathing and gentle stretching.",
                systemImage: "timer"
            )
        }

        if energyLevel <= 2 || sorenessLevel >= 4 {
            return WorkoutPlan(
                title: "Recovery-first workout",
                summary: "Energy or soreness suggests a lighter day. This keeps momentum without forcing intensity.",
                action: "Choose mobility, an easy walk, or light zone 2 work. Keep effort conversational.",
                warmup: "5 minutes easy walking or gentle cycling.",
                mainWork: "15 to 25 minutes easy cardio or mobility work with no hard sets.",
                cooldown: "5 minutes stretching the sore areas lightly.",
                systemImage: "figure.cooldown"
            )
        }

        switch goal {
        case .buildMuscle:
            return WorkoutPlan(
                title: "Strength focus",
                summary: "Your goal supports a strength session today, and your readiness looks workable.",
                action: "Prioritize compound movements, leave a little energy in reserve, and keep form crisp.",
                warmup: "5 to 8 minutes light cardio plus ramp-up sets.",
                mainWork: "3 strength movements for 3 sets each, staying 1 to 2 reps shy of failure.",
                cooldown: "3 to 5 minutes easy walking and mobility.",
                systemImage: "figure.strengthtraining.traditional"
            )
        case .leaner:
            return WorkoutPlan(
                title: "Strength plus easy finish",
                summary: "For getting leaner, the best session is one you can recover from and repeat.",
                action: "Use a short strength block, then add easy walking if time allows.",
                warmup: "5 minutes brisk walking and dynamic mobility.",
                mainWork: "20 to 30 minutes full-body strength, then easy walking if time remains.",
                cooldown: "3 minutes slow breathing and light stretching.",
                systemImage: "figure.walk"
            )
        case .performance:
            return WorkoutPlan(
                title: "Performance practice",
                summary: "You have \(exerciseMinutesToday) exercise minutes logged today, so keep the work intentional.",
                action: "Pick the main skill or lift first, then use accessories only if time and energy still feel good.",
                warmup: "8 minutes movement prep specific to today's skill.",
                mainWork: "Practice the main lift, run, or skill first, then add 1 to 2 supporting blocks.",
                cooldown: "5 minutes easy movement and notes on how it felt.",
                systemImage: "flame.fill"
            )
        case .maintain:
            return WorkoutPlan(
                title: "Balanced session",
                summary: "Maintenance calls for steady work that fits your day without needing a dramatic push.",
                action: "Do a moderate full-body session or a brisk walk with a few mobility drills.",
                warmup: "5 minutes easy movement.",
                mainWork: "20 to 35 minutes moderate full-body work or a brisk walk.",
                cooldown: "3 to 5 minutes mobility for hips, back, and shoulders.",
                systemImage: "equal.circle.fill"
            )
        }
    }
}

private struct WorkoutRoutineRow: View {
    var title: String
    var detail: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.callout.weight(.semibold))
                .foregroundStyle(BrandColors.charcoal)

            Text(detail)
                .font(.subheadline)
                .lineSpacing(2)
                .foregroundStyle(BrandColors.charcoal.opacity(0.72))
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

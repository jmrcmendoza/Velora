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
        appState.workoutCoachResult?.plan ?? CoachingResultService.localWorkoutPlan(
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
            .task {
                if hasSavedWorkoutContextToday {
                    await appState.refreshWorkoutCoachResult()
                }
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
        SectionPanel(title: hasSavedWorkoutContextToday ? "Today's workout" : "Workout preview", subtitle: hasSavedWorkoutContextToday ? appState.workoutCoachResultStatus : "Local preview. AI is not called here.") {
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

                if appState.workoutCoachResult == nil {
                    ProgressView()
                        .tint(BrandColors.violet)
                } else {
                    VStack(alignment: .leading, spacing: 12) {
                        WorkoutRoutineRow(title: "Warm up", detail: workoutPlan.warmup)
                        WorkoutRoutineRow(title: "Main work", detail: workoutPlan.mainWork)
                        WorkoutRoutineRow(title: "Cool down", detail: workoutPlan.cooldown)
                    }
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
            await appState.refreshWorkoutCoachResult()
        } catch {
            errorMessage = error.localizedDescription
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

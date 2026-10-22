import SwiftUI

struct WorkoutCoachView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var appState: AppState
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var isLoadingPlan = false
    @State private var isEditingReadiness = false
    @State private var isShowingSession = false
    @State private var sessionOutcome: WorkoutSessionOutcome?
    @State private var sessionWorkoutResult: WorkoutCoachResult?
    @State private var energyLevel = 3.0
    @State private var sorenessLevel = 1.0
    @State private var availableMinutes = 30.0
    @State private var notes = ""
    @State private var errorMessage: String?
    @State private var isSaving = false
    @State private var didSaveContext = false
    @State private var isShowingWorkoutLog = false
    @State private var shouldScrollToWorkoutResult = false
    @State private var shouldScrollToWorkoutError = false
    @State private var isWorkoutResultHighlighted = false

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
            profile: appState.profile,
            exerciseMinutesToday: appState.healthSnapshot.exerciseMinutes
        )
    }

    var body: some View {
        NavigationStack {
            ScrollViewReader { scrollProxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        if !hasSavedWorkoutContextToday || isEditingReadiness {
                            header
                            readinessCheck
                        }
                        workoutRoutine
                            .id(WorkoutScrollTarget.workoutRoutine)
                            .resultRevealHighlight(isWorkoutResultHighlighted)
                        workoutLogSection

                        if let errorMessage {
                            Text(errorMessage)
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(BrandColors.error)
                                .id(WorkoutScrollTarget.errorMessage)
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 24)
                    .padding(.bottom, hasSavedWorkoutContextToday && !isEditingReadiness ? 24 : 112)
                }
                .onChange(of: shouldScrollToWorkoutResult) { _, shouldScroll in
                    guard shouldScroll else {
                        return
                    }

                    shouldScrollToWorkoutResult = false
                    triggerWorkoutResultHighlight()
                    withAnimation(reduceMotion ? nil : .spring(response: 0.42, dampingFraction: 0.86)) {
                        scrollProxy.scrollTo(WorkoutScrollTarget.workoutRoutine, anchor: .top)
                    }
                }
                .onChange(of: shouldScrollToWorkoutError) { _, shouldScroll in
                    guard shouldScroll else {
                        return
                    }

                    shouldScrollToWorkoutError = false
                    withAnimation(reduceMotion ? nil : .spring(response: 0.42, dampingFraction: 0.86)) {
                        scrollProxy.scrollTo(WorkoutScrollTarget.errorMessage, anchor: .center)
                    }
                }
            }
            .background(BrandBackground())
            .navigationTitle("Workout")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if hasSavedWorkoutContextToday {
                    ToolbarItem(placement: .topBarLeading) {
                        if !isEditingReadiness {
                            Button("Update readiness") { isEditingReadiness = true }
                        }
                    }
                    ToolbarItem(placement: .topBarTrailing) {
                        Button(isEditingReadiness ? "Cancel changes" : "Done") {
                            if isEditingReadiness {
                                applyLatestWorkoutContext()
                                isEditingReadiness = false
                            } else { dismiss() }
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
                    await refreshCurrentPlan()
                } else if appState.workoutCoachResult != nil {
                    await appState.refreshWorkoutLog()
                }
            }
            .sheet(isPresented: $isShowingWorkoutLog, onDismiss: {
                sessionOutcome = nil
                sessionWorkoutResult = nil
            }) {
                if let workoutResult = sessionOutcome != nil ? sessionWorkoutResult : appState.workoutCoachResult {
                    WorkoutLogEditorView(
                        workoutResult: workoutResult,
                        existingLog: appState.workoutLog?.workoutResultId == workoutResult.id ? appState.workoutLog : nil,
                        sessionOutcome: sessionOutcome
                    ) { log in
                        try await appState.saveWorkoutLog(log)
                    }
                }
            }
            .sheet(isPresented: $isShowingSession, onDismiss: {
                if sessionOutcome != nil { isShowingWorkoutLog = true }
            }) {
                WorkoutSessionView(plan: sessionWorkoutResult?.plan ?? workoutPlan) { outcome in
                    sessionOutcome = outcome
                    isShowingSession = false
                }
            }
            .safeAreaInset(edge: .bottom) {
                if !hasSavedWorkoutContextToday || isEditingReadiness {
                    StickyActionBar {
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
                                    Text(isEditingReadiness ? "Update today’s workout" : "Get Today’s Workout")
                                }
                                Spacer()
                            }
                        }
                        .buttonStyle(PrimaryButtonStyle())
                        .disabled(isSaving)
                    }
                }
            }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 16) {
            BrandIconBadge(
                systemImage: "figure.strengthtraining.traditional",
                foregroundColor: .white,
                backgroundColor: BrandColors.buttonFill
            )

            VStack(alignment: .leading, spacing: 8) {
                Text("Check readiness first")
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(BrandColors.evergreen)

                Text("A quick check helps choose movement that fits your energy and available time.")
                    .font(.callout)
                    .lineSpacing(2)
                    .foregroundStyle(BrandColors.charcoal.opacity(0.74))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .panelStyle()
    }

    private var readinessCheck: some View {
        SectionPanel(title: "How do you feel?", subtitle: isEditingReadiness ? "Adjust today’s plan. Previously logged workouts stay in your history." : "Choose what feels accurate today.") {
            VStack(spacing: 18) {
                workoutSlider(title: "Energy", value: $energyLevel, range: 1...5, suffix: "/5")
                workoutSlider(title: "Soreness", value: $sorenessLevel, range: 0...5, suffix: "/5")
                workoutSlider(title: "Available time", value: $availableMinutes, range: 5...120, suffix: " min", step: 5)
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
                    .background(BrandColors.surface)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8)
                            .stroke(BrandColors.sage.opacity(0.7), lineWidth: 1)
                    )
            }
        }
    }

    @ViewBuilder
    private var workoutLogSection: some View {
        if let workoutResult = appState.workoutCoachResult {
            SectionPanel(title: "Post-workout log", subtitle: appState.workoutLogStatus) {
                if let log = appState.workoutLog {
                    let summary = WorkoutLogSummary.make(for: log)

                    VStack(alignment: .leading, spacing: 10) {
                        MetricRow(label: "Status", value: log.status.summaryText)
                        MetricRow(label: "Duration", value: "\(log.actualDurationMinutes) min")

                        if log.status != .skipped {
                            if let difficulty = log.difficultyRating {
                                MetricRow(label: "Difficulty", value: "\(difficulty)/10")
                            }

                            if let fatigue = log.fatigueRating {
                                MetricRow(label: "Fatigue", value: "\(fatigue)/10")
                            }
                        }

                        MetricRow(label: "Pain", value: log.painLevel.rawValue)

                        if !log.skippedExercises.isEmpty {
                            MetricRow(label: "Skipped", value: log.skippedExercises.joined(separator: ", "))
                        }
                    }

                    Divider()
                        .overlay(BrandColors.sage.opacity(0.45))

                    VStack(alignment: .leading, spacing: 6) {
                        Text(summary.title)
                            .font(.callout.weight(.semibold))
                            .foregroundStyle(BrandColors.charcoal)

                        Text(summary.message)
                            .font(.subheadline)
                            .lineSpacing(2)
                            .foregroundStyle(BrandColors.charcoal.opacity(0.74))
                            .fixedSize(horizontal: false, vertical: true)

                        Text(summary.nextStep)
                            .font(.footnote.weight(.semibold))
                            .lineSpacing(2)
                            .foregroundStyle(BrandColors.evergreen)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    Button("Edit Workout Log") {
                        isShowingWorkoutLog = true
                    }
                    .buttonStyle(SecondaryCapsuleButtonStyle())
                } else {
                    Text("Save a quick note on how this workout actually landed. This will not replace today's plan.")
                        .font(.subheadline)
                        .lineSpacing(2)
                        .foregroundStyle(BrandColors.charcoal.opacity(0.72))
                        .fixedSize(horizontal: false, vertical: true)

                    Button("Log Workout") {
                        isShowingWorkoutLog = true
                    }
                    .buttonStyle(PrimaryButtonStyle())
                }
            }
            .onAppear {
                if workoutResult.id != appState.workoutLog?.workoutResultId {
                    Task {
                        await appState.refreshWorkoutLog()
                    }
                }
            }
        }
    }

    private var workoutRoutine: some View {
        SectionPanel(title: hasSavedWorkoutContextToday ? "Today’s workout" : "Workout preview", subtitle: hasSavedWorkoutContextToday ? appState.workoutCoachResultStatus : "An initial suggestion based on your preferences. Save your readiness for today’s full plan.") {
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
                    backgroundColor: BrandColors.accentFill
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

            VStack(alignment: .leading, spacing: 10) {
                MetricRow(label: "Focus", value: workoutPlan.focusArea)
                MetricRow(label: "Duration", value: "\(workoutPlan.estimatedDurationMinutes) min")
                MetricRow(label: "Intensity", value: workoutPlan.intensityTarget)
            }

            Text(workoutPlan.reason)
                .font(.subheadline)
                .lineSpacing(2)
                .foregroundStyle(BrandColors.charcoal.opacity(0.74))
                .fixedSize(horizontal: false, vertical: true)

            Text(workoutPlan.action)
                .font(.callout.weight(.semibold))
                .lineSpacing(2)
                .foregroundStyle(BrandColors.evergreen)
                .fixedSize(horizontal: false, vertical: true)

            if hasSavedWorkoutContextToday {
                if appState.workoutCoachResult != nil && appState.workoutLog == nil && !isEditingReadiness {
                    Button {
                        sessionOutcome = nil
                        sessionWorkoutResult = appState.workoutCoachResult
                        isShowingSession = true
                    } label: {
                        Label("Start guided session", systemImage: "play.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    .disabled(isLoadingPlan)
                }
                Divider()
                    .overlay(BrandColors.sage.opacity(0.45))

                if appState.workoutCoachResult == nil {
                    if isSaving || isLoadingPlan {
                        ProgressView("Preparing your workout")
                            .tint(BrandColors.violet)
                    } else {
                        Text("Your workout is not available yet. Your saved readiness is safe.")
                            .font(.subheadline)
                        Button("Try again") { Task { await refreshCurrentPlan() } }
                            .buttonStyle(SecondaryCapsuleButtonStyle())
                    }
                } else {
                    VStack(alignment: .leading, spacing: 12) {
                        WorkoutListSection(title: "Warm up", items: workoutPlan.warmup)

                        VStack(alignment: .leading, spacing: 10) {
                            Text("Main workout")
                                .font(.callout.weight(.semibold))
                                .foregroundStyle(BrandColors.charcoal)

                            ForEach(workoutPlan.exercises) { exercise in
                                WorkoutExerciseCard(exercise: exercise)
                            }
                        }

                        WorkoutListSection(title: "Cool down", items: workoutPlan.cooldown)
                        WorkoutListSection(title: "Post-workout check-in", items: workoutPlan.postWorkoutCheckInQuestions)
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

            Slider(value: value, in: range, step: step) { Text(title) }
                .labelsHidden()
                .accessibilityValue("\(Int(value.wrappedValue))\(suffix)")
                .tint(BrandColors.violet)
        }
    }

    private func applyLatestWorkoutContext() {
        guard let latest = appState.latestCheckIn else {
            return
        }

        energyLevel = Double(latest.energyLevel)
        sorenessLevel = Double(latest.sorenessLevel)
        availableMinutes = Double(max(latest.availableMinutes, 5))
        notes = latest.notes
    }

    private func saveWorkoutContext() async {
        guard let user = appState.authenticatedUser else {
            errorMessage = "Sign in before creating today's workout."
            AppHaptics.error()
            shouldScrollToWorkoutError = true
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
            guard appState.workoutCoachResult?.checkInId == checkIn.id else {
                errorMessage = "Your readiness was saved, but the updated plan is not ready. Try again when you have a connection."
                isEditingReadiness = true
                shouldScrollToWorkoutError = true
                return
            }
            isEditingReadiness = false
            AppHaptics.success()
            shouldScrollToWorkoutResult = true
        } catch {
            errorMessage = error.localizedDescription
            AppHaptics.error()
            shouldScrollToWorkoutError = true
        }
    }

    private func refreshCurrentPlan() async {
        guard !isLoadingPlan else { return }
        isLoadingPlan = true
        defer { isLoadingPlan = false }
        await appState.refreshWorkoutCoachResult()
        if appState.workoutCoachResult == nil {
            errorMessage = "The workout could not be prepared. You can retry or update your readiness."
        }
    }

    private func triggerWorkoutResultHighlight() {
        guard !reduceMotion else { return }
        isWorkoutResultHighlighted = true
        Task {
            try? await Task.sleep(for: .milliseconds(900))
            isWorkoutResultHighlighted = false
        }
    }
}

private enum WorkoutScrollTarget {
    static let workoutRoutine = "workoutRoutine"
    static let errorMessage = "workoutErrorMessage"
}

private struct WorkoutLogEditorView: View {
    @Environment(\.dismiss) private var dismiss

    var workoutResult: WorkoutCoachResult
    var existingLog: WorkoutLog?
    var onSave: (WorkoutLog) async throws -> Void

    @State private var status: WorkoutCompletionStatus
    @State private var actualDurationMinutes: Int
    @State private var difficultyRating: Double
    @State private var fatigueRating: Double
    @State private var painLevel: WorkoutPainLevel
    @State private var painNote: String
    @State private var skippedExercises: Set<String>
    @State private var postWorkoutEnergyLevel: Double
    @State private var reflectionNote: String
    @State private var errorMessage: String?
    @State private var isSaving = false

    private var exerciseNames: [String] {
        workoutResult.plan.exercises.map(\.name)
    }

    init(
        workoutResult: WorkoutCoachResult,
        existingLog: WorkoutLog?,
        sessionOutcome: WorkoutSessionOutcome? = nil,
        onSave: @escaping (WorkoutLog) async throws -> Void
    ) {
        self.workoutResult = workoutResult
        self.existingLog = existingLog
        self.onSave = onSave

        _status = State(initialValue: existingLog?.status ?? sessionOutcome?.status ?? .completed)
        _actualDurationMinutes = State(initialValue: existingLog?.actualDurationMinutes ?? sessionOutcome?.durationMinutes ?? workoutResult.plan.estimatedDurationMinutes)
        _difficultyRating = State(initialValue: Double(existingLog?.difficultyRating ?? 5))
        _fatigueRating = State(initialValue: Double(existingLog?.fatigueRating ?? 5))
        _painLevel = State(initialValue: existingLog?.painLevel ?? .none)
        _painNote = State(initialValue: existingLog?.painNote ?? "")
        _skippedExercises = State(initialValue: Set(existingLog?.skippedExercises ?? sessionOutcome?.skippedExercises ?? []))
        _postWorkoutEnergyLevel = State(initialValue: Double(existingLog?.postWorkoutEnergyLevel ?? 3))
        _reflectionNote = State(initialValue: existingLog?.reflectionNote ?? sessionOutcome?.reflectionNote ?? "")
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    SectionPanel(title: "Workout result", subtitle: "Keep this quick and honest.") {
                        Picker("Status", selection: $status) {
                            ForEach(WorkoutCompletionStatus.allCases) { status in
                                Text(status.rawValue).tag(status)
                            }
                        }
                        .pickerStyle(.segmented)

                        Stepper("Duration: \(actualDurationMinutes) min", value: $actualDurationMinutes, in: 0...240, step: 5)
                            .font(.callout.weight(.semibold))
                            .foregroundStyle(BrandColors.charcoal)

                        if status != .skipped {
                            logSlider(title: "Difficulty", value: $difficultyRating, range: 1...10, suffix: "/10")
                            logSlider(title: "Fatigue", value: $fatigueRating, range: 1...10, suffix: "/10")
                        }
                    }

                    SectionPanel(title: "Comfort", subtitle: "Pain is feedback, not failure.") {
                        Picker("Pain", selection: $painLevel) {
                            ForEach(WorkoutPainLevel.allCases) { level in
                                Text(level.rawValue).tag(level)
                            }
                        }
                        .pickerStyle(.segmented)

                        if painLevel != .none {
                            logTextEditor(title: "Pain note", text: $painNote, minHeight: 72)
                        }
                    }

                    if !exerciseNames.isEmpty && status != .completed {
                        SectionPanel(title: "Skipped exercises", subtitle: "Select anything you left out.") {
                            VStack(spacing: 8) {
                                ForEach(exerciseNames, id: \.self) { name in
                                    Button {
                                        toggleExercise(name)
                                    } label: {
                                        HStack {
                                            Text(name)
                                                .font(.subheadline.weight(.semibold))
                                                .foregroundStyle(BrandColors.charcoal)
                                                .multilineTextAlignment(.leading)
                                            Spacer()
                                            Image(systemName: skippedExercises.contains(name) ? "checkmark.circle.fill" : "circle")
                                                .foregroundStyle(skippedExercises.contains(name) ? BrandColors.evergreen : BrandColors.sage)
                                        }
                                        .padding(12)
                                        .background(BrandColors.surface)
                                        .clipShape(RoundedRectangle(cornerRadius: 8))
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 8)
                                                .stroke(BrandColors.sage.opacity(0.5), lineWidth: 1)
                                        )
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityValue(skippedExercises.contains(name) ? "Skipped" : "Included")
                                    .accessibilityAddTraits(skippedExercises.contains(name) ? [.isSelected] : [])
                                }
                            }
                        }
                    }

                    SectionPanel(title: "Afterward", subtitle: "Optional context for future coaching.") {
                        logSlider(title: "Energy later", value: $postWorkoutEnergyLevel, range: 1...5, suffix: "/5")
                        logTextEditor(title: "Reflection", text: $reflectionNote, minHeight: 96)
                    }

                    if let errorMessage {
                        Text(errorMessage)
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(BrandColors.error)
                    }

                    Button {
                        Task {
                            await save()
                        }
                    } label: {
                        HStack {
                            Spacer()
                            if isSaving {
                                ProgressView()
                                    .tint(.white)
                            } else {
                                Text("Save Workout Log")
                            }
                            Spacer()
                        }
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    .disabled(isSaving)
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 24)
            }
            .background(BrandBackground())
            .navigationTitle("Log Workout")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") {
                        dismiss()
                    }
                    .foregroundStyle(BrandColors.evergreen)
                }
            }
        }
    }

    private func logSlider(
        title: String,
        value: Binding<Double>,
        range: ClosedRange<Double>,
        suffix: String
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

            Slider(value: value, in: range, step: 1)
                .tint(BrandColors.violet)
        }
    }

    private func logTextEditor(title: String, text: Binding<String>, minHeight: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.callout.weight(.semibold))
                .foregroundStyle(BrandColors.charcoal)

            TextEditor(text: text)
                .frame(minHeight: minHeight)
                .scrollContentBackground(.hidden)
                .padding(8)
                .background(BrandColors.surface)
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(BrandColors.sage.opacity(0.7), lineWidth: 1)
                )
        }
    }

    private func toggleExercise(_ name: String) {
        if skippedExercises.contains(name) {
            skippedExercises.remove(name)
        } else {
            skippedExercises.insert(name)
        }
    }

    private func save() async {
        errorMessage = nil
        isSaving = true
        defer { isSaving = false }

        let log = WorkoutLog(
            id: existingLog?.id ?? UUID(),
            userId: workoutResult.userId,
            workoutResultId: workoutResult.id,
            loggedAt: .now,
            status: status,
            actualDurationMinutes: actualDurationMinutes,
            difficultyRating: status == .skipped ? nil : Int(difficultyRating),
            fatigueRating: status == .skipped ? nil : Int(fatigueRating),
            painLevel: painLevel,
            painNote: painNote.trimmingCharacters(in: .whitespacesAndNewlines),
            skippedExercises: Array(skippedExercises).sorted(),
            postWorkoutEnergyLevel: Int(postWorkoutEnergyLevel),
            reflectionNote: reflectionNote.trimmingCharacters(in: .whitespacesAndNewlines),
            createdAt: existingLog?.createdAt,
            updatedAt: existingLog?.updatedAt
        )

        do {
            try await onSave(log)
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

private struct WorkoutListSection: View {
    var title: String
    var items: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.callout.weight(.semibold))
                .foregroundStyle(BrandColors.charcoal)

            VStack(alignment: .leading, spacing: 6) {
                ForEach(items, id: \.self) { item in
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Circle()
                            .fill(BrandColors.violet.opacity(0.72))
                            .frame(width: 5, height: 5)
                        Text(item)
                            .font(.subheadline)
                            .lineSpacing(2)
                            .foregroundStyle(BrandColors.charcoal.opacity(0.72))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }
}

private struct WorkoutExerciseCard: View {
    var exercise: WorkoutExercise

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 5) {
                Text(exercise.name)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(BrandColors.charcoal)

                VStack(alignment: .leading, spacing: 6) {
                    WorkoutExerciseMetaRow(label: "Sets", value: exercise.sets)
                    WorkoutExerciseMetaRow(label: "Work", value: exercise.repsOrTime)
                    WorkoutExerciseMetaRow(label: "Rest", value: exercise.rest)
                }
            }

            Text(exercise.formCue)
                .font(.footnote)
                .lineSpacing(2)
                .foregroundStyle(BrandColors.evergreen)
                .fixedSize(horizontal: false, vertical: true)

            VStack(alignment: .leading, spacing: 6) {
                WorkoutOptionRow(label: "Easier", value: exercise.easierOption)
                WorkoutOptionRow(label: "Harder", value: exercise.harderOption)
                WorkoutOptionRow(label: "Pain-safe", value: exercise.painSafeOption)
            }
        }
        .padding(12)
        .background(BrandColors.softIvory)
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(BrandColors.sage.opacity(0.5), lineWidth: 1)
        )
    }
}

private struct WorkoutExerciseMetaRow: View {
    var label: String
    var value: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(label)
                .font(.caption.weight(.semibold))
                .foregroundStyle(BrandColors.violet)
                .frame(width: 34, alignment: .leading)

            Text(value)
                .font(.caption.weight(.semibold))
                .lineSpacing(2)
                .foregroundStyle(BrandColors.charcoal.opacity(0.76))
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(BrandColors.surface)
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }
}

private struct WorkoutOptionRow: View {
    var label: String
    var value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.caption.weight(.semibold))
                .foregroundStyle(BrandColors.violet)

            Text(value)
                .font(.caption)
                .lineSpacing(2)
                .foregroundStyle(BrandColors.charcoal.opacity(0.68))
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

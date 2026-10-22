import SwiftUI

struct WorkoutSessionOutcome {
    var status: WorkoutCompletionStatus
    var durationMinutes: Int
    var skippedExercises: [String]
    var reflectionNote: String
}

struct WorkoutSessionView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    var plan: WorkoutPlan
    var onFinished: (WorkoutSessionOutcome) -> Void

    @State private var exerciseIndex = 0
    @State private var completedIndices = Set<Int>()
    @State private var easierIndices = Set<Int>()
    @State private var clock = WorkoutSessionClock()
    @State private var restDuration = 60
    @State private var restDeadline: Date?
    @State private var pausedRestSeconds: TimeInterval?
    @State private var isShowingCooldown = false
    @State private var isShowingEndConfirmation = false

    private var exercise: WorkoutExercise? { plan.exercises.indices.contains(exerciseIndex) ? plan.exercises[exerciseIndex] : nil }
    private var elapsed: TimeInterval { clock.elapsed() }
    private var isPaused: Bool { clock.isPaused }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(plan.title).font(.title2.bold())
                        ProgressView(value: Double(completedIndices.count), total: Double(max(plan.exercises.count, 1)))
                            .tint(BrandColors.violet)
                            .accessibilityLabel("Workout progress")
                            .accessibilityValue("\(completedIndices.count) of \(plan.exercises.count) exercises completed")
                        TimelineView(.periodic(from: .now, by: 1)) { _ in
                            Text("\(Int(elapsed) / 60) min active · \(isPaused ? "Paused" : "In progress")")
                                .font(.subheadline)
                        }
                        Button(isPaused ? "Resume session" : "Pause session") { togglePause() }
                            .buttonStyle(SecondaryCapsuleButtonStyle())
                    }.panelStyle()
                    if exerciseIndex == 0 && !plan.warmup.isEmpty {
                        SectionPanel(title: "Warm up first") {
                            ForEach(Array(plan.warmup.enumerated()), id: \.offset) { _, item in Text(item).font(.body) }
                        }
                    }
                    if isShowingCooldown {
                        SectionPanel(title: "Cool down") {
                            ForEach(Array(plan.cooldown.enumerated()), id: \.offset) { _, item in Text(item).font(.body) }
                        }
                        Button("Review and save workout log") { finish() }
                            .frame(maxWidth: .infinity)
                            .buttonStyle(PrimaryButtonStyle())
                    } else if let exercise {
                        SectionPanel(title: "Exercise \(exerciseIndex + 1) of \(plan.exercises.count)") {
                            Text(exercise.name).font(.title2.bold())
                            MetricRow(label: "Sets", value: exercise.sets)
                            MetricRow(label: "Work", value: exercise.repsOrTime)
                            MetricRow(label: "Suggested rest", value: exercise.rest)
                            Text(exercise.formCue).font(.body)
                            Toggle("Use the easier option", isOn: Binding(get: { easierIndices.contains(exerciseIndex) }, set: { selected in
                                if selected { easierIndices.insert(exerciseIndex) } else { easierIndices.remove(exerciseIndex) }
                            }))
                            .tint(BrandColors.violet)
                            if easierIndices.contains(exerciseIndex) {
                                Label(exercise.easierOption, systemImage: "arrow.down.right")
                                    .font(.body)
                            }
                            DisclosureGroup("Other options") {
                                VStack(alignment: .leading, spacing: 12) {
                                    Text("Harder: \(exercise.harderOption)")
                                    Text("If uncomfortable: \(exercise.painSafeOption)")
                                }.font(.subheadline).padding(.top, 10)
                            }
                        }
                        restTimer
                        Text("Keep movement comfortable and stop before your form breaks. Stop the session if sharp pain, dizziness, chest pain, or unusual breathlessness appears.")
                            .font(.footnote)
                            .foregroundStyle(BrandColors.charcoal.opacity(0.8))
                        Button(exerciseIndex == plan.exercises.count - 1 ? "Complete workout" : "Complete exercise and continue") {
                            completedIndices.insert(exerciseIndex)
                            advance()
                        }
                        .frame(maxWidth: .infinity)
                        .buttonStyle(PrimaryButtonStyle())
                        .disabled(isPaused)
                        Button("Skip this exercise") { advance() }
                            .buttonStyle(SecondaryCapsuleButtonStyle())
                            .disabled(isPaused)
                    } else {
                        ContentUnavailableView("No exercises in this plan", systemImage: "figure.walk", description: Text("Return to your workout to choose a plan."))
                    }
                }
                .padding(20)
                .foregroundStyle(BrandColors.charcoal)
            }
            .background(BrandBackground())
            .navigationTitle("Workout session")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarLeading) { Button("End session") { isShowingEndConfirmation = true } } }
            .confirmationDialog("Finish this session?", isPresented: $isShowingEndConfirmation, titleVisibility: .visible) {
                Button("Finish and review log") { finish() }
                Button("Discard session", role: .destructive) { dismiss() }
                Button("Keep going", role: .cancel) {}
            } message: {
                Text("Your workout is only saved after you review and save the log.")
            }
            .interactiveDismissDisabled()
            .onChange(of: scenePhase) { _, phase in
                if phase != .active && !isPaused { pause() }
            }
        }
    }

    private var restTimer: some View {
        SectionPanel(title: "Rest when you need it") {
            if let restDeadline {
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    let remaining = max(0, Int(ceil(restDeadline.timeIntervalSince(context.date))))
                    Text(remaining == 0 ? "Rest complete" : "\(remaining / 60):\(String(format: "%02d", remaining % 60)) remaining")
                        .font(.title2.monospacedDigit())
                        .accessibilityLabel(remaining == 0 ? "Rest complete" : "\(remaining) seconds of rest remaining")
                }
                Button("End rest") { self.restDeadline = nil }.buttonStyle(SecondaryCapsuleButtonStyle())
            } else if let pausedRestSeconds {
                Text("Rest paused · \(Int(ceil(pausedRestSeconds))) seconds remaining").font(.subheadline)
            } else {
                Picker("Rest duration", selection: $restDuration) {
                    Text("30 sec").tag(30)
                    Text("60 sec").tag(60)
                    Text("90 sec").tag(90)
                }
                .pickerStyle(.segmented)
                Button("Start rest timer") { restDeadline = .now.addingTimeInterval(Double(restDuration)) }
                    .buttonStyle(SecondaryCapsuleButtonStyle())
                    .disabled(isPaused)
            }
        }
    }

    private func pause() {
        clock.pause()
        if let deadline = restDeadline { pausedRestSeconds = max(0, deadline.timeIntervalSinceNow) }
        restDeadline = nil
    }

    private func togglePause() {
        if isPaused {
            clock.resume()
            if let remaining = pausedRestSeconds { restDeadline = .now.addingTimeInterval(remaining) }
            pausedRestSeconds = nil
        } else { pause() }
    }

    private func advance() {
        restDeadline = nil
        pausedRestSeconds = nil
        if exerciseIndex < plan.exercises.count - 1 { exerciseIndex += 1 }
        else if !plan.cooldown.isEmpty { isShowingCooldown = true }
        else { finish() }
    }

    private func finish() {
        let skipped = plan.exercises.enumerated().filter { !completedIndices.contains($0.offset) }.map { $0.element.name }
        let status: WorkoutCompletionStatus = completedIndices.isEmpty ? .skipped : (skipped.isEmpty ? .completed : .partial)
        let easierNames = easierIndices.sorted().filter { plan.exercises.indices.contains($0) }.map { plan.exercises[$0].name }
        let note = easierNames.isEmpty ? "" : "Used easier options for: \(easierNames.joined(separator: ", "))."
        let outcome = WorkoutSessionOutcome(status: status, durationMinutes: min(240, max(0, Int((elapsed / 60).rounded()))), skippedExercises: skipped, reflectionNote: note)
        onFinished(outcome)
        dismiss()
    }
}

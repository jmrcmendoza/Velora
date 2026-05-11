import Foundation

final class CoachingResultService: CoachingResultGenerating {
    private let syncService: CoachingResultSyncing
    private let remoteService: CoachingResultGenerating?
    private let isAICoachingEnabled: Bool
    private let calendar: Calendar

    init(
        syncService: CoachingResultSyncing,
        remoteService: CoachingResultGenerating? = nil,
        isAICoachingEnabled: Bool = AppConfig.isAICoachingEnabled,
        calendar: Calendar = .current
    ) {
        self.syncService = syncService
        self.remoteService = remoteService
        self.isAICoachingEnabled = isAICoachingEnabled
        self.calendar = calendar
    }

    convenience init() throws {
        let supabaseService = try SupabaseService()
        self.init(
            syncService: CoachingResultSyncService(supabaseService: supabaseService),
            remoteService: EdgeCoachingResultService(supabaseService: supabaseService)
        )
    }

    func generateDietResult(
        userId: UUID,
        profile: UserProfile,
        healthSnapshot: HealthSnapshot,
        meals: [MealRecord],
        latestCheckIn: CheckIn?,
        coachMemory: CoachMemorySummary?
    ) async throws -> DietCoachResult {
        let mealContext = MealAIContext(meals: meals)
        let currentContextKey = Self.dietContextKey(mealContext: mealContext, coachMemory: coachMemory)
        let savedResult = try await syncService.fetchDietResult(for: userId, on: .now)
        if let saved = savedResult, shouldReuseSavedResult(saved, currentContextKey: currentContextKey) {
            return saved
        }

        let generated = try await makeDietResult(
            userId: userId,
            profile: profile,
            healthSnapshot: healthSnapshot,
            meals: meals,
            latestCheckIn: latestCheckIn,
            coachMemory: coachMemory
        )
        var result = generated
        result.contextKey = currentContextKey
        try await syncService.saveDietResult(result)
        return result
    }

    func generateWorkoutResult(
        userId: UUID,
        profile: UserProfile,
        healthSnapshot: HealthSnapshot,
        latestCheckIn: CheckIn,
        workoutMemory: WorkoutMemorySummary?,
        coachMemory: CoachMemorySummary?
    ) async throws -> WorkoutCoachResult {
        let currentContextKey = Self.workoutContextKey(latestCheckIn: latestCheckIn, coachMemory: coachMemory)
        let savedResult = try await syncService.fetchWorkoutResult(for: userId, on: .now)
        if let saved = savedResult, shouldReuseSavedWorkoutResult(saved, currentContextKey: currentContextKey) {
            return saved
        }

        let generated = try await makeWorkoutResult(
            userId: userId,
            profile: profile,
            healthSnapshot: healthSnapshot,
            latestCheckIn: latestCheckIn,
            workoutMemory: workoutMemory,
            coachMemory: coachMemory
        )
        var result = generated
        result.contextKey = currentContextKey
        try await syncService.saveWorkoutResult(result)
        return result
    }

    private func shouldReuseSavedResult(_ result: DietCoachResult, currentContextKey: String) -> Bool {
        result.contextKey == currentContextKey && (!isAICoachingEnabled || result.model != "local-rules-v1")
    }

    private func shouldReuseSavedWorkoutResult(_ result: WorkoutCoachResult, currentContextKey: String) -> Bool {
        result.contextKey == currentContextKey && (!isAICoachingEnabled || result.model != "local-rules-v1")
    }

    private func makeDietResult(
        userId: UUID,
        profile: UserProfile,
        healthSnapshot: HealthSnapshot,
        meals: [MealRecord],
        latestCheckIn: CheckIn?,
        coachMemory: CoachMemorySummary?
    ) async throws -> DietCoachResult {
        guard isAICoachingEnabled, let remoteService else {
            return Self.localDietResult(
                userId: userId,
                profile: profile,
                healthSnapshot: healthSnapshot,
                meals: meals,
                latestCheckIn: latestCheckIn,
                coachMemory: coachMemory,
                calendar: calendar
            )
        }

        do {
            return try await remoteService.generateDietResult(
                userId: userId,
                profile: profile,
                healthSnapshot: healthSnapshot,
                meals: meals,
                latestCheckIn: latestCheckIn,
                coachMemory: coachMemory
            )
        } catch {
            return Self.localDietResult(
                userId: userId,
                profile: profile,
                healthSnapshot: healthSnapshot,
                meals: meals,
                latestCheckIn: latestCheckIn,
                coachMemory: coachMemory,
                calendar: calendar
            )
        }
    }

    private func makeWorkoutResult(
        userId: UUID,
        profile: UserProfile,
        healthSnapshot: HealthSnapshot,
        latestCheckIn: CheckIn,
        workoutMemory: WorkoutMemorySummary?,
        coachMemory: CoachMemorySummary?
    ) async throws -> WorkoutCoachResult {
        guard isAICoachingEnabled, let remoteService else {
            return Self.localWorkoutResult(
                userId: userId,
                profile: profile,
                healthSnapshot: healthSnapshot,
                latestCheckIn: latestCheckIn,
                workoutMemory: workoutMemory,
                coachMemory: coachMemory,
                calendar: calendar
            )
        }

        do {
            return try await remoteService.generateWorkoutResult(
                userId: userId,
                profile: profile,
                healthSnapshot: healthSnapshot,
                latestCheckIn: latestCheckIn,
                workoutMemory: workoutMemory,
                coachMemory: coachMemory
            )
        } catch {
            return Self.localWorkoutResult(
                userId: userId,
                profile: profile,
                healthSnapshot: healthSnapshot,
                latestCheckIn: latestCheckIn,
                workoutMemory: workoutMemory,
                coachMemory: coachMemory,
                calendar: calendar
            )
        }
    }

    private static func dietContextKey(mealContext: MealAIContext, coachMemory: CoachMemorySummary?) -> String {
        [mealContext.contextKey, coachMemory?.memoryKey ?? CoachMemorySummary.empty.memoryKey].joined(separator: ":")
    }

    private static func workoutContextKey(latestCheckIn: CheckIn, coachMemory: CoachMemorySummary?) -> String {
        [
            latestCheckIn.id.uuidString,
            "\(latestCheckIn.energyLevel)",
            "\(latestCheckIn.sorenessLevel)",
            "\(latestCheckIn.availableMinutes)",
            coachMemory?.memoryKey ?? CoachMemorySummary.empty.memoryKey
        ].joined(separator: ":")
    }
}

extension CoachingResultService {
    static func localDietResult(
        userId: UUID,
        profile: UserProfile,
        healthSnapshot: HealthSnapshot,
        meals: [MealRecord],
        latestCheckIn: CheckIn?,
        coachMemory: CoachMemorySummary? = nil,
        calendar: Calendar = .current
    ) -> DietCoachResult {
        let totals = meals.isEmpty ? healthSnapshot.dietaryTotals : meals.dietaryTotals
        let memory = coachMemory ?? .empty
        var insights: [DietCoachInsight] = []

        if meals.isEmpty {
            insights.append(
                DietCoachInsight(
                    title: "Start with one real meal",
                    summary: "There are no saved meals for today yet, so the coach is using Health data and your profile as the starting point.",
                    action: "Scan your next meal and add what you know. After saving, this screen can speak to today's actual food.",
                    systemImage: "camera.fill",
                    tone: .attention
                )
            )
        }

        if totals.proteinG > 0 && totals.proteinG < 60 {
            insights.append(
                DietCoachInsight(
                    title: "Add a protein anchor",
                    summary: "Protein is still light today at \(Int(totals.proteinG)) g, which can make hunger harder to manage later.",
                    action: "For the next meal, choose one clear protein source first, then build the plate around it.",
                    systemImage: "bolt.heart.fill",
                    tone: .attention
                )
            )
        } else if totals.proteinG >= 60 {
            insights.append(
                DietCoachInsight(
                    title: "Protein is on track",
                    summary: "You have logged about \(Int(totals.proteinG)) g of protein today, which gives the rest of the day a steady base.",
                    action: "Keep the next choice simple: protein, fiber, and enough carbs if you still have activity ahead.",
                    systemImage: "checkmark.seal.fill",
                    tone: .positive
                )
            )
        }

        if memory.memoryKey != CoachMemorySummary.empty.memoryKey {
            insights.append(
                DietCoachInsight(
                    title: "Use the pattern",
                    summary: memory.nutritionPatterns.note,
                    action: "Let the next meal support the pattern without overcorrecting for earlier choices.",
                    systemImage: "chart.line.uptrend.xyaxis",
                    tone: memory.safetyFlags.isEmpty ? .steady : .attention
                )
            )
        }

        if let latestCheckIn {
            if latestCheckIn.energyLevel <= 2 {
                insights.append(
                    DietCoachInsight(
                        title: "Keep food easy on low energy",
                        summary: "Your saved workout readiness has energy at \(latestCheckIn.energyLevel)/5.",
                        action: "Pick a simple protein-forward meal or snack you already know works.",
                        systemImage: "clock.badge.checkmark",
                        tone: .attention
                    )
                )
            }

            if latestCheckIn.sorenessLevel >= 4 {
                insights.append(
                    DietCoachInsight(
                        title: "Support recovery",
                        summary: "Soreness is high in your workout readiness, so recovery matters today.",
                        action: "Make the next meal steady: protein, carbs, fluids, and enough total food to recover.",
                        systemImage: "leaf.fill",
                        tone: .steady
                    )
                )
            }
        }

        insights.append(goalDietInsight(for: profile.targetBodyDirection, healthSnapshot: healthSnapshot))

        if !profile.dietaryRestrictions.isEmpty || !profile.dietaryPreferences.isEmpty {
            let preferences = (profile.dietaryPreferences + profile.dietaryRestrictions).joined(separator: ", ")
            insights.append(
                DietCoachInsight(
                    title: "Respect your food rules",
                    summary: "Your profile includes: \(preferences).",
                    action: "Keep those as guardrails for suggestions and meal reviews so each choice fits your food rules.",
                    systemImage: "slider.horizontal.3",
                    tone: .steady
                )
            )
        }

        return DietCoachResult(
            id: UUID(),
            userId: userId,
            resultDate: calendar.startOfDay(for: .now),
            insights: Array(insights.prefix(4)),
            model: "local-rules-v1",
            contextKey: MealAIContext(meals: meals).contextKey,
            createdAt: .now
        )
    }

    static func localWorkoutResult(
        userId: UUID,
        profile: UserProfile,
        healthSnapshot: HealthSnapshot,
        latestCheckIn: CheckIn,
        workoutMemory: WorkoutMemorySummary? = nil,
        coachMemory: CoachMemorySummary? = nil,
        calendar: Calendar = .current
    ) -> WorkoutCoachResult {
        WorkoutCoachResult(
            id: UUID(),
            userId: userId,
            resultDate: calendar.startOfDay(for: .now),
            checkInId: latestCheckIn.id,
            plan: localWorkoutPlan(
                energyLevel: latestCheckIn.energyLevel,
                sorenessLevel: latestCheckIn.sorenessLevel,
                availableMinutes: latestCheckIn.availableMinutes,
                profile: profile,
                exerciseMinutesToday: healthSnapshot.exerciseMinutes,
                workoutMemory: workoutMemory,
                coachMemory: coachMemory
            ),
            model: "local-rules-v1",
            contextKey: nil,
            createdAt: .now
        )
    }

    static func localWorkoutPlan(
        energyLevel: Int,
        sorenessLevel: Int,
        availableMinutes: Int,
        profile: UserProfile,
        exerciseMinutesToday: Int,
        workoutMemory: WorkoutMemorySummary? = nil,
        coachMemory: CoachMemorySummary? = nil
    ) -> WorkoutPlan {
        let usableMinutes = max(min(availableMinutes, profile.preferredWorkoutDurationMinutes), 5)
        let duration = min(usableMinutes, usableMinutes < 15 ? 12 : 35)
        let hasGym = profile.workoutLocation == .gym || profile.availableEquipment.contains(WorkoutEquipment.gymAccess.rawValue)
        let hasBands = profile.availableEquipment.contains(WorkoutEquipment.resistanceBands.rawValue)
        let hasPullingEquipment = hasGym || hasBands || profile.availableEquipment.contains(WorkoutEquipment.dumbbells.rawValue)
        let pushName = profile.dislikedExercises.contains { $0.localizedCaseInsensitiveContains("push") } ? "Chest press pattern" : "Push-up pattern"
        let rowReps = hasPullingEquipment ? "8 to 12 reps" : "8 to 10 towel rows or prone swimmers"
        let limitationCue = profile.workoutLimitationsNote.isEmpty ? "Stop before form breaks." : "Respect your limitation note: \(profile.workoutLimitationsNote)"
        let memory = workoutMemory ?? .empty
        let memoryReason = memory.recentCount > 0 ? " \(memory.coachNote)" : ""
        let sharedMemoryReason = coachMemory?.safetyFlags.isEmpty == false ? " Shared memory also flags \(coachMemory?.safetyFlags.joined(separator: ", ") ?? "recovery constraints")." : ""
        let shouldProgressFromMemory = memory.recommendation == .progress

        if memory.recommendation == .reduce {
            return WorkoutPlan(
                title: "Recovery-aware reset",
                focusArea: "Recovery",
                estimatedDurationMinutes: min(availableMinutes, 30),
                intensityTarget: "Easy",
                reason: "Recent workout logs suggest reducing pressure today.\(memoryReason)\(sharedMemoryReason)",
                summary: "Recent feedback points toward a lighter day, so this keeps momentum without adding strain.",
                action: "Use easy movement and pain-safe options. Stop before form or comfort changes.",
                warmup: ["Easy walk or gentle cycling for 5 minutes", "Shoulder rolls and hip circles", "Slow bodyweight squats to a comfortable range"],
                exercises: [
                    WorkoutExercise(
                        name: "Easy movement block",
                        sets: "1 block",
                        repsOrTime: "10 to 20 minutes",
                        rest: "Pause whenever needed",
                        formCue: "Keep breathing steady and movement comfortable.",
                        easierOption: "Break it into 5-minute blocks.",
                        harderOption: "Add 5 minutes only if energy improves and there is no discomfort.",
                        painSafeOption: limitationCue
                    )
                ],
                cooldown: ["Light stretch for comfortable areas", "Slow breathing for 2 minutes"],
                systemImage: "figure.cooldown"
            )
        }

        if availableMinutes < 15 {
            return WorkoutPlan(
                title: "Micro session",
                focusArea: "Full body",
                estimatedDurationMinutes: duration,
                intensityTarget: "Easy",
                reason: "You have a small window and usually train \(profile.workoutLocation.rawValue.lowercased()), so this keeps the habit alive without pretending it is a full workout.\(memoryReason)\(sharedMemoryReason)",
                summary: "You have a small workout window, so the useful move is consistency, not a full routine.",
                action: "Use the next \(duration) minutes for easy movement, one simple strength circuit, then stop cleanly.",
                warmup: ["March in place for 60 seconds", "Arm circles for 30 seconds each direction", "Bodyweight good mornings for 60 seconds"],
                exercises: [
                    WorkoutExercise(
                        name: "Simple strength circuit",
                        sets: "2 rounds",
                        repsOrTime: "Squats 8 reps, incline push-ups 6 reps, \(hasPullingEquipment ? "rows" : "prone swimmers") 8 reps as time allows",
                        rest: "30 to 45 seconds between rounds",
                        formCue: "Keep every rep smooth and stop before form gets messy.",
                        easierOption: "Do one round or use wall push-ups.",
                        harderOption: shouldProgressFromMemory ? "Add only 1 clean rep per movement if the first round feels easy." : "Add one clean rep per movement if the first round feels easy.",
                        painSafeOption: limitationCue
                    )
                ],
                cooldown: ["Slow breathing for 60 seconds", "Gentle hip and chest stretch"],
                systemImage: "timer"
            )
        }

        if energyLevel <= 2 || sorenessLevel >= 4 {
            return WorkoutPlan(
                title: "Recovery-first workout",
                focusArea: "Recovery",
                estimatedDurationMinutes: min(availableMinutes, 30),
                intensityTarget: "Easy",
                reason: "Energy or soreness is telling us to protect recovery today, so the goal is movement quality in a \(profile.workoutLocation.rawValue.lowercased()) setting.\(memoryReason)\(sharedMemoryReason)",
                summary: "Energy or soreness suggests a lighter day. This keeps momentum without forcing intensity.",
                action: "Choose mobility, an easy walk, or light zone 2 work. Keep effort conversational.",
                warmup: ["Easy walk or gentle cycling for 5 minutes", "Shoulder rolls and hip circles", "Slow bodyweight squats to a comfortable depth"],
                exercises: [
                    WorkoutExercise(
                        name: "Easy zone 2 movement",
                        sets: "1 block",
                        repsOrTime: "15 to 25 minutes",
                        rest: "Keep the pace conversational",
                        formCue: "You should be able to breathe steadily the whole time.",
                        easierOption: "Break it into 5-minute blocks with short pauses.",
                        harderOption: shouldProgressFromMemory ? "Extend by 5 minutes only if energy improves and there is no discomfort." : "Extend by 5 minutes only if energy improves.",
                        painSafeOption: limitationCue
                    )
                ],
                cooldown: ["Light stretch for sore areas", "Slow nasal breathing for 2 minutes"],
                systemImage: "figure.cooldown"
            )
        }

        switch profile.targetBodyDirection {
        case .buildMuscle:
            return WorkoutPlan(
                title: "Strength focus",
                focusArea: "Strength",
                estimatedDurationMinutes: min(availableMinutes, 35),
                intensityTarget: "Moderate",
                reason: "Your goal supports strength work today, and your \(profile.trainingExperience.rawValue.lowercased()) training background calls for controlled sets with room left in reserve.\(memoryReason)\(sharedMemoryReason)",
                summary: "Your goal supports a strength session today, and your readiness looks workable.",
                action: "Prioritize compound movements, leave a little energy in reserve, and keep form crisp.",
                warmup: ["Light cardio for 5 minutes", "Hip hinges for 10 reps", "Incline push-up ramp-up set", "Bodyweight squats for 10 reps"],
                exercises: [
                    WorkoutExercise(name: "Squat pattern", sets: "3 sets", repsOrTime: shouldProgressFromMemory ? "9 to 11 reps" : "8 to 10 reps", rest: "60 seconds", formCue: "Keep pressure through the mid-foot and stop before depth changes your form.", easierOption: "Use sit-to-stand reps from a chair.", harderOption: "Add only 1 to 2 reps if every rep stays clean.", painSafeOption: "Use a smaller range or switch to glute bridges."),
                    WorkoutExercise(name: pushName, sets: "3 sets", repsOrTime: shouldProgressFromMemory ? "7 to 11 reps" : "6 to 10 reps", rest: "60 seconds", formCue: "Keep ribs down and shoulders comfortable.", easierOption: "Use wall or incline push-ups.", harderOption: "Lower the incline slightly or add 1 clean rep.", painSafeOption: limitationCue),
                    WorkoutExercise(name: "Row pattern", sets: "3 sets", repsOrTime: rowReps, rest: "60 seconds", formCue: "Pull elbows back without shrugging.", easierOption: "Use a lighter band or shorter range.", harderOption: "Pause for 1 second at the top.", painSafeOption: limitationCue)
                ],
                cooldown: ["Easy walk for 2 minutes", "Chest and hip flexor stretch", "Slow breathing for 60 seconds"],
                systemImage: "figure.strengthtraining.traditional"
            )
        case .leaner:
            return WorkoutPlan(
                title: "Strength plus easy finish",
                focusArea: "Full body",
                estimatedDurationMinutes: min(availableMinutes, 35),
                intensityTarget: "Moderate",
                reason: "For getting leaner, the best session today is repeatable \(profile.workoutLocation.rawValue.lowercased()) work with an easy finish, not an all-out burn.\(memoryReason)\(sharedMemoryReason)",
                summary: "For getting leaner, the best session is one you can recover from and repeat.",
                action: "Use a short strength block, then add easy walking if time allows.",
                warmup: ["Brisk walk for 5 minutes", "Walking lunges or step-backs for 8 reps each side", "Arm swings and shoulder rolls"],
                exercises: [
                    WorkoutExercise(name: "Full-body circuit", sets: "3 rounds", repsOrTime: shouldProgressFromMemory ? "Squats 11 reps, incline push-ups 9 reps, plank 25 seconds" : "Squats 10 reps, incline push-ups 8 reps, plank 20 seconds", rest: "45 to 60 seconds", formCue: "Stay steady enough that the last round still looks like the first.", easierOption: "Use 2 rounds or shorten the plank.", harderOption: "Add only one rep per movement next round if form is clean.", painSafeOption: limitationCue),
                    WorkoutExercise(name: "Easy finish", sets: "1 block", repsOrTime: "5 to 10 minutes walking", rest: "None needed", formCue: "Keep the pace comfortable and nasal-breathable.", easierOption: "Walk 3 minutes and stop cleanly.", harderOption: "Add 2 minutes if time remains.", painSafeOption: "Use gentle mobility instead of walking if joints feel off.")
                ],
                cooldown: ["Slow breathing for 90 seconds", "Light quad, hip, and chest stretching"],
                systemImage: "figure.walk"
            )
        case .performance:
            return WorkoutPlan(
                title: "Performance practice",
                focusArea: "Skill and capacity",
                estimatedDurationMinutes: min(availableMinutes, 40),
                intensityTarget: "Moderate",
                reason: "You have \(exerciseMinutesToday) exercise minutes logged today, so this keeps the work intentional around your \(profile.currentFitnessLevel.rawValue.lowercased()) fitness level.\(memoryReason)\(sharedMemoryReason)",
                summary: "You have \(exerciseMinutesToday) exercise minutes logged today, so keep the work intentional.",
                action: "Pick the main skill or lift first, then use accessories only if time and energy still feel good.",
                warmup: ["Easy movement for 5 minutes", "Dynamic mobility for the target skill", "Two light practice sets"],
                exercises: [
                    WorkoutExercise(name: "Main skill practice", sets: "4 sets", repsOrTime: "3 to 6 clean reps or 2-minute practice blocks", rest: "60 to 90 seconds", formCue: "Quality is the target; stop each set before speed or control drops.", easierOption: "Use fewer reps or a simpler variation.", harderOption: "Add one small practice block only if all sets stay sharp and recent logs support it.", painSafeOption: limitationCue),
                    WorkoutExercise(name: "Support block", sets: "2 sets", repsOrTime: "8 to 10 controlled reps", rest: "60 seconds", formCue: "Choose an accessory that supports the skill without draining you.", easierOption: "Do one set.", harderOption: "Add a second accessory only if time and energy remain.", painSafeOption: "Use mobility or breathing work instead.")
                ],
                cooldown: ["Easy movement for 3 minutes", "Write one quick note on how the session felt"],
                systemImage: "flame.fill"
            )
        case .maintain:
            return WorkoutPlan(
                title: "Balanced session",
                focusArea: "Full body",
                estimatedDurationMinutes: min(availableMinutes, 35),
                intensityTarget: "Moderate",
                reason: "Maintenance calls for a steady \(profile.workoutLocation.rawValue.lowercased()) session that fits your day and leaves enough recovery for tomorrow.\(memoryReason)\(sharedMemoryReason)",
                summary: "Maintenance calls for steady work that fits your day without needing a dramatic push.",
                action: "Do a moderate full-body session or a brisk walk with a few mobility drills.",
                warmup: ["Easy movement for 5 minutes", "Hip circles and shoulder rolls", "Bodyweight squats for 10 reps"],
                exercises: [
                    WorkoutExercise(name: "Balanced strength block", sets: "3 rounds", repsOrTime: shouldProgressFromMemory ? "Squat 9 reps, push 9 reps, row 11 reps" : "Squat 8 reps, push 8 reps, row 10 reps", rest: "45 to 60 seconds", formCue: "Keep the pace calm and the reps clean.", easierOption: "Do 2 rounds or use easier variations.", harderOption: "Add only one clean rep to each movement.", painSafeOption: limitationCue),
                    WorkoutExercise(name: "Mobility finisher", sets: "1 block", repsOrTime: "5 minutes", rest: "As needed", formCue: "Move through comfortable ranges only.", easierOption: "Pick two stretches and hold gently.", harderOption: "Add controlled transitions between positions.", painSafeOption: "Skip any range that creates joint pain.")
                ],
                cooldown: ["Mobility for hips, back, and shoulders", "Slow breathing for 60 seconds"],
                systemImage: "equal.circle.fill"
            )
        }
    }

    private static func goalDietInsight(for goal: TargetBodyDirection, healthSnapshot: HealthSnapshot) -> DietCoachInsight {
        switch goal {
        case .leaner:
            return DietCoachInsight(title: "Keep the plate calm", summary: "Your goal is to get leaner, so today's best move is steady control instead of aggressive restriction.", action: "Prioritize protein and vegetables next, then keep starch and fats intentional.", systemImage: "scalemass.fill", tone: .steady)
        case .buildMuscle:
            return DietCoachInsight(title: "Fuel muscle gain cleanly", summary: "Your goal is to build muscle, and you have \(healthSnapshot.exerciseMinutes) exercise minutes logged today.", action: "Pair protein with carbs around training or your next active window.", systemImage: "figure.strengthtraining.traditional", tone: .steady)
        case .maintain:
            return DietCoachInsight(title: "Maintain without overcorrecting", summary: "Your goal is maintenance, so the coach is looking for rhythm more than strict restriction.", action: "Choose a balanced next meal and avoid compensating too hard for earlier choices.", systemImage: "equal.circle.fill", tone: .steady)
        case .performance:
            return DietCoachInsight(title: "Support performance", summary: "Your goal is fitness performance, and today's steps are at \(healthSnapshot.steps.formatted()).", action: "Do not let the next meal get too light if you still want energy for movement later.", systemImage: "flame.fill", tone: .steady)
        }
    }
}

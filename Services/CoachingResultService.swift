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
        latestCheckIn: CheckIn?
    ) async throws -> DietCoachResult {
        let mealContext = MealAIContext(meals: meals)
        let savedResult = try await syncService.fetchDietResult(for: userId, on: .now)
        if let saved = savedResult, shouldReuseSavedResult(saved, currentContextKey: mealContext.contextKey) {
            return saved
        }

        let generated = try await makeDietResult(
            userId: userId,
            profile: profile,
            healthSnapshot: healthSnapshot,
            meals: meals,
            latestCheckIn: latestCheckIn
        )
        var result = generated
        result.contextKey = mealContext.contextKey
        try await syncService.saveDietResult(result)
        return result
    }

    func generateWorkoutResult(
        userId: UUID,
        profile: UserProfile,
        healthSnapshot: HealthSnapshot,
        latestCheckIn: CheckIn
    ) async throws -> WorkoutCoachResult {
        let savedResult = try await syncService.fetchWorkoutResult(for: userId, on: .now)
        if let saved = savedResult, shouldReuseSavedWorkoutResult(model: saved.model) {
            return saved
        }

        let generated = try await makeWorkoutResult(
            userId: userId,
            profile: profile,
            healthSnapshot: healthSnapshot,
            latestCheckIn: latestCheckIn
        )
        try await syncService.saveWorkoutResult(generated)
        return generated
    }

    private func shouldReuseSavedResult(_ result: DietCoachResult, currentContextKey: String) -> Bool {
        result.contextKey == currentContextKey && (!isAICoachingEnabled || result.model != "local-rules-v1")
    }

    private func shouldReuseSavedWorkoutResult(model: String) -> Bool {
        !isAICoachingEnabled || model != "local-rules-v1"
    }

    private func makeDietResult(
        userId: UUID,
        profile: UserProfile,
        healthSnapshot: HealthSnapshot,
        meals: [MealRecord],
        latestCheckIn: CheckIn?
    ) async throws -> DietCoachResult {
        guard isAICoachingEnabled, let remoteService else {
            return Self.localDietResult(
                userId: userId,
                profile: profile,
                healthSnapshot: healthSnapshot,
                meals: meals,
                latestCheckIn: latestCheckIn,
                calendar: calendar
            )
        }

        do {
            return try await remoteService.generateDietResult(
                userId: userId,
                profile: profile,
                healthSnapshot: healthSnapshot,
                meals: meals,
                latestCheckIn: latestCheckIn
            )
        } catch {
            return Self.localDietResult(
                userId: userId,
                profile: profile,
                healthSnapshot: healthSnapshot,
                meals: meals,
                latestCheckIn: latestCheckIn,
                calendar: calendar
            )
        }
    }

    private func makeWorkoutResult(
        userId: UUID,
        profile: UserProfile,
        healthSnapshot: HealthSnapshot,
        latestCheckIn: CheckIn
    ) async throws -> WorkoutCoachResult {
        guard isAICoachingEnabled, let remoteService else {
            return Self.localWorkoutResult(
                userId: userId,
                profile: profile,
                healthSnapshot: healthSnapshot,
                latestCheckIn: latestCheckIn,
                calendar: calendar
            )
        }

        do {
            return try await remoteService.generateWorkoutResult(
                userId: userId,
                profile: profile,
                healthSnapshot: healthSnapshot,
                latestCheckIn: latestCheckIn
            )
        } catch {
            return Self.localWorkoutResult(
                userId: userId,
                profile: profile,
                healthSnapshot: healthSnapshot,
                latestCheckIn: latestCheckIn,
                calendar: calendar
            )
        }
    }
}

extension CoachingResultService {
    static func localDietResult(
        userId: UUID,
        profile: UserProfile,
        healthSnapshot: HealthSnapshot,
        meals: [MealRecord],
        latestCheckIn: CheckIn?,
        calendar: Calendar = .current
    ) -> DietCoachResult {
        let totals = meals.isEmpty ? healthSnapshot.dietaryTotals : meals.dietaryTotals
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
                goal: profile.targetBodyDirection,
                exerciseMinutesToday: healthSnapshot.exerciseMinutes
            ),
            model: "local-rules-v1",
            createdAt: .now
        )
    }

    static func localWorkoutPlan(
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

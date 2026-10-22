import XCTest
@testable import Velora

final class BackendCoachingTests: XCTestCase {
    func testProfileFingerprintIncludesSafetyAndIgnoresSaveTimestamp() {
        var profile = UserProfile.empty
        let original = CoachCacheKey.profileFingerprint(profile)
        profile.updatedAt = profile.updatedAt.addingTimeInterval(60)
        XCTAssertEqual(original, CoachCacheKey.profileFingerprint(profile))
        profile.workoutLimitationsNote = "Avoid knee loading"
        XCTAssertNotEqual(original, CoachCacheKey.profileFingerprint(profile))
        let safetyKey = CoachCacheKey.profileFingerprint(profile)
        profile.availableEquipment = ["Resistance bands"]
        XCTAssertNotEqual(safetyKey, CoachCacheKey.profileFingerprint(profile))
    }

    func testDailyGuidanceSurvivesCloudReadAndWriteFailures() async throws {
        let sync = BackendSnapshotSync()
        sync.failReads = true
        sync.failWrites = true
        let service = DailyCoachService(snapshotSyncService: sync, isAICoachingEnabled: false)
        let generation = try await service.generateDailyCards(profile: .empty, snapshot: .empty(), trends: .empty, coachMemory: .empty)
        XCTAssertEqual(generation.model, "local-rules-v1")
        XCTAssertEqual(generation.cards.count, 3)
        XCTAssertTrue(generation.cards.contains { $0.summary.contains("unavailable or incomplete") })
    }

    func testChangingSafetyProfileInvalidatesPersistedWorkoutCache() async throws {
        let sync = BackendResultSync()
        let service = CoachingResultService(syncService: sync, isAICoachingEnabled: false)
        var profile = UserProfile.empty
        let checkIn = CheckIn.draft(for: profile.id)
        let first = try await service.generateWorkoutResult(userId: profile.id, profile: profile, healthSnapshot: .empty(), latestCheckIn: checkIn, workoutMemory: .empty, coachMemory: .empty)
        let reused = try await service.generateWorkoutResult(userId: profile.id, profile: profile, healthSnapshot: .empty(), latestCheckIn: checkIn, workoutMemory: .empty, coachMemory: .empty)
        XCTAssertEqual(first.id, reused.id)
        profile.workoutLimitationsNote = "Avoid overhead movement"
        let updated = try await service.generateWorkoutResult(userId: profile.id, profile: profile, healthSnapshot: .empty(), latestCheckIn: checkIn, workoutMemory: .empty, coachMemory: .empty)
        XCTAssertNotEqual(first.id, updated.id)
        XCTAssertEqual(sync.workoutVersions.map(\.id), [first.id, updated.id])
        XCTAssertEqual(sync.workoutVersions.first?.plan, first.plan)
    }

    func testDietAndWorkoutFallbackSurviveDatabaseOutage() async throws {
        let sync = BackendResultSync()
        sync.failReads = true
        sync.failWrites = true
        let service = CoachingResultService(syncService: sync, isAICoachingEnabled: false)
        let profile = UserProfile.empty
        let checkIn = CheckIn.draft(for: profile.id)
        let diet = try await service.generateDietResult(userId: profile.id, profile: profile, healthSnapshot: .empty(), meals: [], latestCheckIn: checkIn, coachMemory: .empty)
        let workout = try await service.generateWorkoutResult(userId: profile.id, profile: profile, healthSnapshot: .empty(), latestCheckIn: checkIn, workoutMemory: .empty, coachMemory: .empty)
        XCTAssertFalse(diet.insights.isEmpty)
        XCTAssertFalse(workout.plan.exercises.isEmpty)
    }

    func testWorkoutDurationNeverExceedsAvailableOrPreferredTime() {
        var profile = UserProfile.empty
        profile.preferredWorkoutDurationMinutes = 10
        for minutes in [0, 1, 4, 5, 8, 10, 30, 120] {
            let plan = CoachingResultService.localWorkoutPlan(energyLevel: 1, sorenessLevel: 5, availableMinutes: minutes, profile: profile, exerciseMinutesToday: 0)
            XCTAssertLessThanOrEqual(plan.estimatedDurationMinutes, min(minutes, 10))
            XCTAssertGreaterThanOrEqual(plan.estimatedDurationMinutes, 0)
            if minutes < 5 { XCTAssertTrue(plan.exercises.isEmpty) }
        }
    }
}

private enum BackendFailure: Error { case offline }
private final class BackendSnapshotSync: CoachSnapshotSyncing {
    var failReads = false
    var failWrites = false
    var snapshot: CoachSnapshot?
    func fetchSnapshot(for userId: UUID, on date: Date) async throws -> CoachSnapshot? {
        if failReads { throw BackendFailure.offline }
        return snapshot
    }
    func saveSnapshot(_ snapshot: CoachSnapshot, coachMemory: CoachMemorySummary?) async throws {
        if failWrites { throw BackendFailure.offline }
        self.snapshot = snapshot
    }
}
private final class BackendResultSync: CoachingResultSyncing {
    var failReads = false
    var failWrites = false
    var diet: DietCoachResult?
    var workoutVersions: [WorkoutCoachResult] = []
    func fetchDietResult(for userId: UUID, on date: Date) async throws -> DietCoachResult? {
        if failReads { throw BackendFailure.offline }; return diet
    }
    func saveDietResult(_ result: DietCoachResult) async throws {
        if failWrites { throw BackendFailure.offline }; diet = result
    }
    func fetchWorkoutResult(for userId: UUID, on date: Date) async throws -> WorkoutCoachResult? {
        if failReads { throw BackendFailure.offline }; return workoutVersions.last
    }
    func saveWorkoutResult(_ result: WorkoutCoachResult) async throws {
        if failWrites { throw BackendFailure.offline }; workoutVersions.append(result)
    }
}

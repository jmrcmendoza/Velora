import XCTest
@testable import Velora

@MainActor
final class SessionIsolationTests: XCTestCase {
    func testOldCheckInResponseCannotReplaceAnotherAccountsReadiness() async throws {
        let fixture = try Fixture()
        defer { fixture.removeFiles() }
        let userA = makeUser()
        let userB = makeUser()
        fixture.signIn(userA)
        let pause = SessionTestPause()
        fixture.cloud.checkInPause = pause
        fixture.cloud.checkIn = .draft(for: userA.id)
        let refresh = Task { await fixture.state.refreshLatestCheckIn() }
        await pause.waitUntilPaused()

        fixture.signIn(userB)
        let checkInB = CheckIn.draft(for: userB.id)
        fixture.state.latestCheckIn = checkInB
        fixture.state.checkInSyncStatus = "B readiness is current"
        let memoryB = fixture.state.coachMemorySummary
        await pause.resume()
        await refresh.value

        XCTAssertEqual(fixture.state.authenticatedUser, userB)
        XCTAssertEqual(fixture.state.latestCheckIn, checkInB)
        XCTAssertEqual(fixture.state.checkInSyncStatus, "B readiness is current")
        XCTAssertEqual(fixture.state.coachMemorySummary, memoryB)
    }

    func testOldDietCoachResponseCannotPublishIntoAnotherAccount() async throws {
        let fixture = try Fixture()
        defer { fixture.removeFiles() }
        let userA = makeUser()
        let userB = makeUser()
        fixture.signIn(userA)
        let pause = SessionTestPause()
        fixture.cloud.dietPause = pause
        fixture.cloud.diet = dietResult(for: userA.id)
        let refresh = Task { await fixture.state.refreshDietCoachResult() }
        await pause.waitUntilPaused()

        fixture.signIn(userB)
        let dietB = dietResult(for: userB.id)
        fixture.state.dietCoachResult = dietB
        fixture.state.dietCoachResultStatus = "B guidance is current"
        await pause.resume()
        await refresh.value

        XCTAssertEqual(fixture.state.dietCoachResult, dietB)
        XCTAssertEqual(fixture.state.dietCoachResultStatus, "B guidance is current")
    }

    func testOldSettingsResponseIsIgnoredEvenAfterReturningToSameAccount() async throws {
        let fixture = try Fixture()
        defer { fixture.removeFiles() }
        let userA = makeUser()
        let userB = makeUser()
        fixture.signIn(userA)
        let pause = SessionTestPause()
        fixture.cloud.settingsPause = pause
        var obsolete = UserSettings.defaults(for: userA.id)
        obsolete.selectedModel = "obsolete-session"
        fixture.cloud.fetchedSettings = obsolete
        let refresh = Task { await fixture.state.refreshSettings() }
        await pause.waitUntilPaused()

        fixture.signIn(userB)
        fixture.signIn(userA)
        var current = UserSettings.defaults(for: userA.id)
        current.selectedModel = "current-session"
        current.unitSystem = .imperial
        fixture.state.userSettings = current
        fixture.state.settingsSyncStatus = "Current session preferences"
        await pause.resume()
        await refresh.value

        XCTAssertEqual(fixture.state.userSettings, current)
        XCTAssertEqual(fixture.state.settingsSyncStatus, "Current session preferences")
        XCTAssertNotEqual(fixture.cache.load(for: userA.id)?.settings?.selectedModel, "obsolete-session")
    }

    func testRecoveryClearsPreviousAccountBeforeVerificationAndOnlyActivatesVerifiedUser() async throws {
        let fixture = try Fixture()
        defer { fixture.removeFiles() }
        let userA = makeUser()
        let userB = makeUser()
        fixture.signIn(userA, name: "Private A name")
        fixture.state.latestCheckIn = .draft(for: userA.id)
        fixture.state.dietCoachResult = dietResult(for: userA.id)
        fixture.state.coachCards = CoachCard.placeholderCards
        fixture.state.coachMemorySummary.summary = "Private A memory"
        fixture.state.healthSnapshot.steps = 12345
        fixture.state.healthNutritionWriteStatus = .authorized
        let pause = SessionTestPause()
        fixture.cloud.recoveryPause = pause
        fixture.cloud.recoveredUser = userB
        let recovery = Task { await fixture.state.handleRecoveryURL(recoveryURL) }
        await pause.waitUntilPaused()

        assertNoAccountData(fixture.state)
        XCTAssertFalse(fixture.state.isRecoveringPassword)
        XCTAssertEqual(fixture.state.healthSnapshot.steps, 0)
        XCTAssertNotEqual(fixture.state.healthNutritionWriteStatus, .authorized)

        await pause.resume()
        await recovery.value
        XCTAssertEqual(fixture.state.authenticatedUser, userB)
        XCTAssertTrue(fixture.state.isRecoveringPassword)
        XCTAssertFalse(fixture.state.hasCompletedOnboarding)
        XCTAssertTrue(fixture.state.profile.displayName.isEmpty)
        XCTAssertNil(fixture.state.userSettings)
        XCTAssertNil(fixture.state.recoveryMessage)
        XCTAssertNil(fixture.state.latestCheckIn)
        XCTAssertNil(fixture.state.dietCoachResult)
    }

    func testRejectedRecoveryLeavesPreviousAccountCleared() async throws {
        let fixture = try Fixture()
        defer { fixture.removeFiles() }
        fixture.signIn(makeUser(), name: "Private A name")
        fixture.cloud.failRecovery = true

        await fixture.state.handleRecoveryURL(recoveryURL)

        assertNoAccountData(fixture.state)
        XCTAssertFalse(fixture.state.isRecoveringPassword)
        XCTAssertNotNil(fixture.state.recoveryMessage)
    }

    func testSignOutClearsPrivateStateBeforeRemoteSignOutFinishes() async throws {
        let fixture = try Fixture()
        defer { fixture.removeFiles() }
        let userA = makeUser()
        let userB = makeUser()
        fixture.signIn(userA, name: "Private A name")
        fixture.state.latestCheckIn = .draft(for: userA.id)
        fixture.state.dietCoachResult = dietResult(for: userA.id)
        let pause = SessionTestPause()
        fixture.cloud.signOutPause = pause
        let signOut = Task { await fixture.state.signOut() }
        await pause.waitUntilPaused()

        assertNoAccountData(fixture.state)
        fixture.signIn(userB, name: "Account B")
        fixture.state.settingsSyncStatus = "B preferences are current"
        await pause.resume()
        await signOut.value

        XCTAssertEqual(fixture.state.authenticatedUser, userB)
        XCTAssertEqual(fixture.state.profile.displayName, "Account B")
        XCTAssertEqual(fixture.state.settingsSyncStatus, "B preferences are current")
    }

    func testDirtyPreferencesStayPendingUntilAllStoresFinishLatestProfileSave() async throws {
        let fixture = try Fixture()
        defer { fixture.removeFiles() }
        let user = makeUser()
        fixture.signIn(user)
        var settings = UserSettings.defaults(for: user.id)
        settings.unitSystem = .imperial
        settings.goal = .performance
        fixture.cloud.failSettingsSave = true

        try await fixture.state.saveSettings(settings)
        settings = try XCTUnwrap(fixture.state.userSettings)
        XCTAssertEqual(fixture.cache.load(for: user.id)?.pendingPreferencesSync, true)

        fixture.cloud.failSettingsSave = false
        var updated = fixture.state.profile
        updated.displayName = "Latest profile"
        updated.importantNotes = ["Avoid overhead loading"]
        let pause = SessionTestPause()
        fixture.cloud.contextPause = pause
        let save = Task { try await fixture.state.saveProfilePreferences(updated) }
        await pause.waitUntilPaused()

        XCTAssertEqual(fixture.cache.load(for: user.id)?.pendingPreferencesSync, true)
        XCTAssertEqual(fixture.cloud.savedSettings.last, settings)
        XCTAssertEqual(fixture.cloud.savedProfiles.last, updated)
        XCTAssertEqual(fixture.cloud.savedNotes.last?.notes, updated.importantNotes)
        await pause.resume()
        try await save.value

        let cached = try XCTUnwrap(fixture.cache.load(for: user.id))
        XCTAssertEqual(cached.pendingPreferencesSync, false)
        XCTAssertEqual(cached.settings, settings)
        XCTAssertEqual(cached.profile, updated)
        XCTAssertEqual(fixture.cloud.savedContexts.last, updated)
    }

    func testFailedContextFlushKeepsLatestPreferencesForCompleteRetry() async throws {
        let fixture = try Fixture()
        defer { fixture.removeFiles() }
        let user = makeUser()
        fixture.signIn(user)
        var updated = fixture.state.profile
        updated.displayName = "Saved offline"
        updated.importantNotes = ["Prefer gentle movement"]
        fixture.cloud.failContextSave = true

        try await fixture.state.saveProfilePreferences(updated)
        XCTAssertEqual(fixture.cache.load(for: user.id)?.pendingPreferencesSync, true)
        XCTAssertEqual(fixture.cache.load(for: user.id)?.profile, updated)

        fixture.cloud.failContextSave = false
        fixture.cloud.fetchedSettings = fixture.state.userSettings
        await fixture.state.refreshSettings()

        XCTAssertEqual(fixture.cache.load(for: user.id)?.pendingPreferencesSync, false)
        XCTAssertEqual(fixture.cloud.savedProfiles.last, updated)
        XCTAssertEqual(fixture.cloud.savedNotes.last?.notes, updated.importantNotes)
        XCTAssertEqual(fixture.cloud.savedContexts.last, updated)
        XCTAssertEqual(fixture.state.profile, updated)
    }

    private var recoveryURL: URL {
        URL(string: "app.velora.ios://auth/recovery?code=verified-by-mock")!
    }

    private func makeUser() -> AuthenticatedUser {
        AuthenticatedUser(id: UUID(), email: nil, requiresEmailConfirmation: false)
    }

    private func dietResult(for userID: UUID) -> DietCoachResult {
        DietCoachResult(id: UUID(), userId: userID, resultDate: .now, insights: [],
                        model: "local-rules-v1", contextKey: nil, createdAt: .now)
    }

    private func assertNoAccountData(_ state: AppState, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertNil(state.authenticatedUser, file: file, line: line)
        XCTAssertFalse(state.hasCompletedOnboarding, file: file, line: line)
        XCTAssertTrue(state.profile.displayName.isEmpty, file: file, line: line)
        XCTAssertNil(state.userSettings, file: file, line: line)
        XCTAssertNil(state.latestCheckIn, file: file, line: line)
        XCTAssertNil(state.dietCoachResult, file: file, line: line)
        XCTAssertNil(state.workoutCoachResult, file: file, line: line)
        XCTAssertNil(state.workoutLog, file: file, line: line)
        XCTAssertTrue(state.coachCards.isEmpty, file: file, line: line)
        XCTAssertEqual(state.coachMemorySummary, .empty, file: file, line: line)
        XCTAssertTrue(state.mealRecords.isEmpty, file: file, line: line)
        XCTAssertTrue(state.recentMealRecords.isEmpty, file: file, line: line)
        XCTAssertTrue(state.recentWorkoutEntries.isEmpty, file: file, line: line)
    }
}

@MainActor
private final class Fixture {
    let directory: URL
    let cache: LocalAccountCache
    let cloud = SessionTestCloud()
    let state: AppState

    init() throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("VeloraSessionTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        cache = LocalAccountCache(directory: directory.appendingPathComponent("accounts"))
        let cloud = cloud
        state = AppState(healthService: SessionTestHealth(),
            localMealStore: LocalMealStore(directory: directory.appendingPathComponent("meals")),
            accountCache: cache,
            coachServiceFactory: { throw SessionTestFailure.offline },
            profileSyncFactory: { cloud },
            mealRecordSyncFactory: { throw SessionTestFailure.offline },
            mealDetailTemplateSyncFactory: { throw SessionTestFailure.offline },
            mealPhotoStorageFactory: { throw SessionTestFailure.offline },
            mealEstimatingFactory: { throw SessionTestFailure.offline },
            aiContextSyncFactory: { cloud },
            userSettingsSyncFactory: { cloud },
            authServiceFactory: { cloud },
            importantNotesSyncFactory: { cloud },
            checkInSyncFactory: { cloud },
            coachingResultFactory: { cloud },
            workoutLogSyncFactory: { throw SessionTestFailure.offline },
            coachMemorySyncFactory: { throw SessionTestFailure.offline })
    }

    func signIn(_ user: AuthenticatedUser, name: String = "") {
        var profile = UserProfile.empty
        profile.id = user.id
        profile.displayName = name
        state.completeOnboarding(with: profile, user: user)
    }

    func removeFiles() { try? FileManager.default.removeItem(at: directory) }
}

/// Pauses a mocked response at an explicit boundary without sleeps or real services.
private actor SessionTestPause {
    private var response: CheckedContinuation<Void, Never>?
    private var start: CheckedContinuation<Void, Never>?

    func suspend() async {
        await withCheckedContinuation { continuation in
            response = continuation
            start?.resume()
            start = nil
        }
    }

    func waitUntilPaused() async {
        if response != nil { return }
        await withCheckedContinuation { start = $0 }
    }

    func resume() {
        response?.resume()
        response = nil
    }
}

private enum SessionTestFailure: Error { case offline }

private final class SessionTestCloud: AuthServicing, ProfileSyncing, ImportantNotesSyncing,
    AIContextSyncing, UserSettingsSyncing, CheckInSyncing, CoachingResultGenerating {
    var currentUser: AuthenticatedUser?
    var recoveredUser: AuthenticatedUser?
    var checkIn: CheckIn?
    var diet: DietCoachResult?
    var fetchedSettings: UserSettings?
    var checkInPause: SessionTestPause?
    var dietPause: SessionTestPause?
    var settingsPause: SessionTestPause?
    var recoveryPause: SessionTestPause?
    var signOutPause: SessionTestPause?
    var contextPause: SessionTestPause?
    var failRecovery = false
    var failSettingsSave = false
    var failContextSave = false
    var savedSettings: [UserSettings] = []
    var savedProfiles: [UserProfile] = []
    var savedNotes: [(userID: UUID, notes: [String])] = []
    var savedContexts: [UserProfile] = []

    func restoreSessionUser() async -> AuthenticatedUser? { currentUser }
    func signIn(email: String, password: String) async throws -> AuthenticatedUser { throw SessionTestFailure.offline }
    func register(email: String, password: String) async throws -> AuthenticatedUser { throw SessionTestFailure.offline }
    func updatePassword(_ newPassword: String) async throws { }
    func requestPasswordRecovery(email: String) async throws { }
    func signOut() async throws {
        await signOutPause?.suspend()
        currentUser = nil
    }
    func handleRecoveryCallback(_ url: URL) async throws -> AuthenticatedUser {
        await recoveryPause?.suspend()
        guard !failRecovery, let recoveredUser else { throw SessionTestFailure.offline }
        currentUser = recoveredUser
        return recoveredUser
    }
    func upsertProfile(_ profile: UserProfile) async throws { savedProfiles.append(profile) }
    func fetchProfile(for userId: UUID) async throws -> UserProfile? { nil }
    func replaceActiveNotes(_ notes: [String], for userId: UUID) async throws {
        savedNotes.append((userId, notes))
    }
    func fetchActiveNotes(for userId: UUID) async throws -> [String] { [] }
    func upsertContext(for profile: UserProfile) async throws {
        await contextPause?.suspend()
        if failContextSave { throw SessionTestFailure.offline }
        savedContexts.append(profile)
    }
    func updateRecentMealSummary(_ summary: String, for userId: UUID) async throws { }
    func fetchSettings(for userId: UUID) async throws -> UserSettings? {
        let result = fetchedSettings
        await settingsPause?.suspend()
        return result
    }
    func saveSettings(_ settings: UserSettings) async throws {
        if failSettingsSave { throw SessionTestFailure.offline }
        savedSettings.append(settings)
    }
    func fetchLatestCheckIn(for userId: UUID) async throws -> CheckIn? {
        let result = checkIn
        await checkInPause?.suspend()
        return result
    }
    func saveCheckIn(_ checkIn: CheckIn) async throws { }
    func generateDietResult(userId: UUID, profile: UserProfile, healthSnapshot: HealthSnapshot,
                            meals: [MealRecord], latestCheckIn: CheckIn?, coachMemory: CoachMemorySummary?) async throws -> DietCoachResult {
        let result = diet
        await dietPause?.suspend()
        return try XCTUnwrap(result)
    }
    func generateWorkoutResult(userId: UUID, profile: UserProfile, healthSnapshot: HealthSnapshot,
                               latestCheckIn: CheckIn, workoutMemory: WorkoutMemorySummary?,
                               coachMemory: CoachMemorySummary?) async throws -> WorkoutCoachResult { throw SessionTestFailure.offline }
}

@MainActor
private final class SessionTestHealth: HealthServicing {
    func requestReadAuthorizationIfNeeded() async throws { }
    func requestNutritionWriteAuthorization() async throws { }
    func nutritionWriteAuthorizationStatus() async -> HealthNutritionWriteAuthorizationStatus { .unavailable("Test fixture") }
    func fetchTodaySnapshot() async throws -> HealthSnapshot { .empty() }
    func fetchRecentTrends(days: Int) async throws -> HealthTrendSummary { .empty }
    func writeMealNutrition(_ values: MealEstimateResult, at date: Date) async throws -> [String] {
        XCTFail("Session tests must never write Apple Health nutrition")
        throw SessionTestFailure.offline
    }
    func writeMealNutrition(_ values: MealEstimateResult, at date: Date, mealID: UUID,
                            version: Int, replacingSampleIDs: [String]) async throws -> HealthMealWriteResult {
        XCTFail("Session tests must never write Apple Health nutrition")
        throw SessionTestFailure.offline
    }
    func deleteMealNutrition(mealID: UUID, sampleIDs: [String]) async throws {
        XCTFail("Session tests must never delete Apple Health nutrition")
    }
}

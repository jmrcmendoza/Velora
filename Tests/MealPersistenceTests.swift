import XCTest
@testable import Velora

@MainActor
final class MealPersistenceTests: XCTestCase {
    func testSyncOffAndDeniedHealthStillPersistMealAcrossRelaunch() async throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let user = makeUser()
        let store = LocalMealStore(directory: directory.appendingPathComponent("meals"))
        let health = MealTestHealth()
        health.denyWrites = true
        let cloud = MealTestCloud()
        let state = makeState(store: store, health: health, cloud: cloud, directory: directory, user: user, syncEnabled: false)
        let id = UUID()

        let result = try await saveMeal(in: state, id: id)
        XCTAssertFalse(result.didSaveToAppleHealth)
        XCTAssertEqual(state.mealRecords.map(\.id), [id])
        XCTAssertEqual(cloud.savedIDs, [])
        let saved = try XCTUnwrap(store.load(for: user.id).first)
        XCTAssertEqual(saved.id, id)
        XCTAssertTrue(saved.needsHealthSync)
        XCTAssertTrue(saved.needsCloudSync)
        XCTAssertNotEqual(saved.meal.healthKitWriteStatus, .saved)

        let relaunched = makeState(store: LocalMealStore(directory: directory.appendingPathComponent("meals")),
                                   health: MealTestHealth(), cloud: cloud, directory: directory, user: user, syncEnabled: false)
        XCTAssertEqual(relaunched.mealRecords.map(\.id), [id])
        XCTAssertEqual(relaunched.mealRecords.first?.finalUserEditedValues, values())
    }

    func testCloudFailureAndRetryKeepStableMealAndDoNotRepeatHealthWrite() async throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let user = makeUser()
        let store = LocalMealStore(directory: directory.appendingPathComponent("meals"))
        let health = MealTestHealth()
        let cloud = MealTestCloud()
        cloud.failSaves = true
        let state = makeState(store: store, health: health, cloud: cloud, directory: directory, user: user)
        let id = UUID()

        let result = try await saveMeal(in: state, id: id)
        XCTAssertTrue(result.didSaveToAppleHealth)
        XCTAssertEqual(health.writeCalls.count, 1)
        XCTAssertTrue(try XCTUnwrap(store.load(for: user.id).first).needsCloudSync)
        cloud.failSaves = false
        await state.retryPendingMeals()

        XCTAssertEqual(cloud.savedIDs, [id, id])
        XCTAssertEqual(health.writeCalls.count, 1)
        XCTAssertEqual(health.logicalWrites.count, 1)
        let persisted = try store.load(for: user.id)
        XCTAssertEqual(persisted.count, 1)
        XCTAssertEqual(persisted.first?.id, id)
        XCTAssertFalse(try XCTUnwrap(persisted.first).hasPendingWork)
        XCTAssertEqual(state.pendingMealOperationCount, 0)
    }

    func testDiskFailureStopsBeforeHealthAndCloudSideEffects() async throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = MealTestFailingStore()
        let health = MealTestHealth()
        let cloud = MealTestCloud()
        let state = makeState(store: store, health: health, cloud: cloud, directory: directory)
        do {
            _ = try await saveMeal(in: state, id: UUID())
            XCTFail("A failed durable save must surface the disk error.")
        } catch MealTestFailure.diskFull {
            // Expected: there is no external write to compensate for.
        }
        XCTAssertEqual(store.saveAttempts, 1)
        XCTAssertTrue(health.writeCalls.isEmpty)
        XCTAssertTrue(cloud.savedIDs.isEmpty)
        XCTAssertTrue(state.mealRecords.isEmpty)
    }

    func testAccountsKeepSeparateJournalsAndReloadTheirOwnRecords() async throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = LocalMealStore(directory: directory.appendingPathComponent("meals"))
        let userA = makeUser()
        let userB = makeUser()
        let state = makeState(store: store, health: MealTestHealth(), cloud: MealTestCloud(), directory: directory, user: userA, syncEnabled: false)
        let firstID = UUID()
        _ = try await saveMeal(in: state, id: firstID, writeToHealth: false)

        signIn(state, user: userB, syncEnabled: false)
        XCTAssertTrue(state.mealRecords.isEmpty)
        let secondID = UUID()
        _ = try await saveMeal(in: state, id: secondID, writeToHealth: false)
        XCTAssertEqual(state.mealRecords.map(\.id), [secondID])
        XCTAssertEqual(try store.load(for: userA.id).map(\.id), [firstID])
        XCTAssertEqual(try store.load(for: userB.id).map(\.id), [secondID])

        let relaunched = makeState(store: LocalMealStore(directory: directory.appendingPathComponent("meals")),
                                   health: MealTestHealth(), cloud: MealTestCloud(), directory: directory, user: userA, syncEnabled: false)
        XCTAssertEqual(relaunched.mealRecords.map(\.id), [firstID])
        XCTAssertFalse(relaunched.mealRecords.contains { $0.id == secondID })
    }

    func testEditKeepsIDIncrementsPersistedVersionAndMovesMealToChosenDay() async throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let user = makeUser()
        let store = LocalMealStore(directory: directory.appendingPathComponent("meals"))
        let state = makeState(store: store, health: MealTestHealth(), cloud: MealTestCloud(), directory: directory, user: user, syncEnabled: false)
        let id = UUID()
        _ = try await saveMeal(in: state, id: id, writeToHealth: false)
        let original = try XCTUnwrap(store.load(for: user.id).first)
        var changed = original.meal
        changed.finalUserEditedValues.caloriesKcal = 650
        changed.capturedAt = try XCTUnwrap(Calendar.current.date(byAdding: .day, value: -1, to: .now))

        try await state.updateMeal(changed, writeToHealth: false)
        let edited = try XCTUnwrap(store.load(for: user.id).first)
        XCTAssertEqual(edited.id, id)
        XCTAssertGreaterThan(edited.revision, original.revision)
        XCTAssertEqual(edited.meal.healthSyncVersion, edited.revision)
        XCTAssertEqual(edited.meal.finalUserEditedValues.caloriesKcal, 650)
        XCTAssertTrue(state.mealRecords.isEmpty)
        XCTAssertEqual(state.journalMeals(on: changed.capturedAt).map(\.id), [id])
    }

    func testFailedDeletionPersistsTombstoneAndRetryFinishesBothDestinations() async throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let user = makeUser()
        let store = LocalMealStore(directory: directory.appendingPathComponent("meals"))
        let health = MealTestHealth()
        let cloud = MealTestCloud()
        let state = makeState(store: store, health: health, cloud: cloud, directory: directory, user: user)
        let id = UUID()
        _ = try await saveMeal(in: state, id: id)
        let meal = try XCTUnwrap(state.mealRecords.first)
        let originalSampleIDs = meal.healthKitSampleIds
        health.failDeletes = true
        cloud.failDeletes = true

        try await state.deleteMeal(meal)
        XCTAssertTrue(state.mealRecords.isEmpty)
        let tombstone = try XCTUnwrap(store.load(for: user.id).first)
        XCTAssertTrue(tombstone.isDeleted)
        XCTAssertTrue(tombstone.needsHealthSync)
        XCTAssertTrue(tombstone.needsCloudSync)
        XCTAssertEqual(tombstone.meal.healthKitSampleIds, originalSampleIDs)
        XCTAssertEqual(state.pendingDeletionCount, 1)

        health.failDeletes = false
        cloud.failDeletes = false
        await state.retryPendingMeals()
        let finished = try XCTUnwrap(store.load(for: user.id).first)
        XCTAssertTrue(finished.isDeleted)
        XCTAssertFalse(finished.hasPendingWork)
        XCTAssertEqual(health.deletedMealIDs, [id, id])
        XCTAssertEqual(cloud.deletedIDs, [id, id])
        XCTAssertEqual(state.pendingDeletionCount, 0)
        XCTAssertTrue(state.journalMeals(on: .now).isEmpty)
    }

    func testInFlightSaveRejectsConcurrentEditAndCannotPublishIntoAnotherAccount() async throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let userA = makeUser()
        let userB = makeUser()
        let store = LocalMealStore(directory: directory.appendingPathComponent("meals"))
        let health = MealTestHealth()
        health.pauseWrites = true
        let cloud = MealTestCloud()
        let state = makeState(store: store, health: health, cloud: cloud, directory: directory, user: userA)
        let id = UUID()
        let saveTask = Task { try await self.saveMeal(in: state, id: id) }
        await health.waitForWriteStart()
        defer { health.releaseWrite() }
        let pending = try XCTUnwrap(state.mealRecords.first)
        do {
            try await state.updateMeal(pending, writeToHealth: true)
            XCTFail("Editing during an external save must be rejected.")
        } catch MealOperationError.operationInProgress { }

        signIn(state, user: userB, syncEnabled: false)
        health.releaseWrite()
        do {
            _ = try await saveTask.value
            XCTFail("The old account's result must not complete in a different account.")
        } catch MealOperationError.signInRequired { }
        XCTAssertTrue(state.mealRecords.isEmpty)
        XCTAssertTrue(try store.load(for: userB.id).isEmpty)
        XCTAssertEqual(try store.load(for: userA.id).map(\.id), [id])
        XCTAssertTrue(cloud.savedIDs.isEmpty)
    }

    func testCorruptLocalStoreIsSurfacedAndNeverOverwritten() async throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let user = makeUser()
        let mealDirectory = directory.appendingPathComponent("meals")
        try FileManager.default.createDirectory(at: mealDirectory, withIntermediateDirectories: true)
        let file = mealDirectory.appendingPathComponent(user.id.uuidString.lowercased()).appendingPathExtension("json")
        let invalid = Data("not a meal journal".utf8)
        try invalid.write(to: file)
        let health = MealTestHealth()
        let cloud = MealTestCloud()
        let state = makeState(store: LocalMealStore(directory: mealDirectory), health: health, cloud: cloud, directory: directory, user: user)
        do {
            _ = try await saveMeal(in: state, id: UUID())
            XCTFail("A corrupt journal must not be replaced by a new empty journal.")
        } catch { }
        XCTAssertEqual(try Data(contentsOf: file), invalid)
        XCTAssertTrue(health.writeCalls.isEmpty)
        XCTAssertTrue(cloud.savedIDs.isEmpty)
    }

    func testEditingVeloraOnlyMealDoesNotOptIntoHealth() async throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let health = MealTestHealth()
        let state = makeState(store: LocalMealStore(directory: directory.appendingPathComponent("meals")),
            health: health, cloud: MealTestCloud(), directory: directory, syncEnabled: false)
        let id = UUID()
        _ = try await saveMeal(in: state, id: id, writeToHealth: false)
        XCTAssertFalse(state.wantsHealthWrite(for: id))
        var meal = try XCTUnwrap(state.mealRecords.first)
        meal.finalUserEditedValues.proteinG = 35
        try await state.updateMeal(meal, writeToHealth: state.wantsHealthWrite(for: id))
        XCTAssertTrue(health.writeCalls.isEmpty)
        XCTAssertFalse(state.wantsHealthWrite(for: id))
    }

    func testUploadedPhotoDeletionIsDurableAndRetried() async throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let user = makeUser()
        let store = LocalMealStore(directory: directory.appendingPathComponent("meals"))
        let photos = MealTestPhotos()
        let state = makeState(store: store, health: MealTestHealth(), cloud: MealTestCloud(),
            directory: directory, user: user, photos: photos)
        let id = UUID()
        _ = try await state.saveReviewedMeal(imageData: Data([1, 2, 3]), estimate: values(),
            reviewedValues: values(), mealDetails: "", mealID: id, writeToHealth: false)
        let meal = try XCTUnwrap(state.mealRecords.first)
        let localPath = try XCTUnwrap(meal.localPhotoPath)
        XCTAssertTrue(FileManager.default.fileExists(atPath: localPath))
        photos.failDeletes = true
        try await state.deleteMeal(meal)
        XCTAssertTrue(state.mealRecords.isEmpty)
        XCTAssertFalse(FileManager.default.fileExists(atPath: localPath))
        XCTAssertEqual(try store.load(for: user.id).first?.needsPhotoDeletion, true)
        photos.failDeletes = false
        await state.retryPendingMeals()
        let tombstone = try XCTUnwrap(store.load(for: user.id).first)
        XCTAssertTrue(tombstone.isDeleted)
        XCTAssertFalse(tombstone.hasPendingWork)
        XCTAssertEqual(photos.deleteAttempts, 2)
    }

    private func temporaryDirectory() throws -> URL {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("VeloraMealTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }

    private func makeUser() -> AuthenticatedUser {
        AuthenticatedUser(id: UUID(), email: nil, requiresEmailConfirmation: false)
    }

    private func signIn(_ state: AppState, user: AuthenticatedUser, syncEnabled: Bool) {
        var profile = UserProfile.empty
        profile.id = user.id
        state.completeOnboarding(with: profile, user: user)
        var settings = UserSettings.defaults(for: user.id)
        settings.syncEnabled = syncEnabled
        state.userSettings = settings
    }

    private func makeState(store: LocalMealStoring, health: MealTestHealth, cloud: MealTestCloud,
                           directory: URL, user: AuthenticatedUser? = nil, syncEnabled: Bool = true, photos: MealPhotoStoring? = nil) -> AppState {
        let state = AppState(healthService: health, localMealStore: store,
            accountCache: LocalAccountCache(directory: directory.appendingPathComponent("accounts")),
            coachServiceFactory: { throw MealTestFailure.offline },
            profileSyncFactory: { throw MealTestFailure.offline },
            mealRecordSyncFactory: { cloud },
            mealDetailTemplateSyncFactory: { throw MealTestFailure.offline },
            mealPhotoStorageFactory: { if let photos { return photos }; throw MealTestFailure.offline },
            mealEstimatingFactory: { throw MealTestFailure.offline },
            aiContextSyncFactory: { throw MealTestFailure.offline },
            userSettingsSyncFactory: { throw MealTestFailure.offline },
            authServiceFactory: { throw MealTestFailure.offline },
            importantNotesSyncFactory: { throw MealTestFailure.offline },
            checkInSyncFactory: { throw MealTestFailure.offline },
            coachingResultFactory: { throw MealTestFailure.offline },
            workoutLogSyncFactory: { throw MealTestFailure.offline },
            coachMemorySyncFactory: { throw MealTestFailure.offline })
        signIn(state, user: user ?? makeUser(), syncEnabled: syncEnabled)
        return state
    }

    private func values() -> MealEstimateResult {
        MealEstimateResult(mealName: "Lunch", servingsText: "1 bowl", caloriesKcal: 500,
                           proteinG: 30, carbsG: 60, fatG: 15, confidence: 0.8, assumptions: [])
    }

    @discardableResult
    private func saveMeal(in state: AppState, id: UUID, writeToHealth: Bool = true) async throws -> MealSaveResult {
        try await state.saveReviewedMeal(imageData: nil, estimate: values(), reviewedValues: values(),
                                         mealDetails: "", mealID: id, writeToHealth: writeToHealth)
    }
}

final class NutritionNumberTests: XCTestCase {
    func testCommaAndPointDecimalLocalesRoundTrip() throws {
        for identifier in ["de_DE", "fr_FR", "en_US", "en_PH"] {
            let locale = Locale(identifier: identifier)
            let formatted = NutritionNumber.format(1234.5, locale: locale)
            XCTAssertEqual(try XCTUnwrap(NutritionNumber.parse(formatted, locale: locale)), 1234.5, accuracy: 0.0001)
        }
        XCTAssertEqual(NutritionNumber.parse("12,5", locale: Locale(identifier: "de_DE")), 12.5)
        XCTAssertEqual(NutritionNumber.parse("12.5", locale: Locale(identifier: "en_US")), 12.5)
    }

    func testInvalidNumbersAreRejectedWithoutPartialParsing() {
        let locale = Locale(identifier: "en_US")
        for input in ["", " ", "-1", "NaN", "nan", "inf", "Infinity", "1e3", "12g", "1.2.3", "1,000", "1000001", "."] {
            XCTAssertNil(NutritionNumber.parse(input, locale: locale), input)
        }
        XCTAssertNil(NutritionNumber.parse("12.5", locale: Locale(identifier: "de_DE")))
        XCTAssertNil(NutritionNumber.parse("12,5", locale: locale))
        XCTAssertEqual(NutritionNumber.parse(" 0 ", locale: locale), 0)
        XCTAssertEqual(NutritionNumber.parse("1000000", locale: locale), 1_000_000)
    }
}

private enum MealTestFailure: Error { case offline, diskFull, healthDenied }

@MainActor
private final class MealTestFailingStore: LocalMealStoring {
    var saveAttempts = 0
    func load(for userID: UUID) throws -> [StoredMeal] { [] }
    func save(_ meals: [StoredMeal], for userID: UUID) throws {
        saveAttempts += 1
        throw MealTestFailure.diskFull
    }
}

@MainActor
private final class MealTestHealth: HealthServicing {
    struct WriteCall { var mealID: UUID; var version: Int; var replacingIDs: [String] }
    var writeCalls: [WriteCall] = []
    var logicalWrites: Set<String> = []
    var deletedMealIDs: [UUID] = []
    var denyWrites = false
    var failDeletes = false
    var pauseWrites = false
    private var startWaiter: CheckedContinuation<Void, Never>?
    private var writeWaiter: CheckedContinuation<Void, Never>?

    func requestReadAuthorizationIfNeeded() async throws { }
    func requestNutritionWriteAuthorization() async throws { }
    func nutritionWriteAuthorizationStatus() async -> HealthNutritionWriteAuthorizationStatus {
        denyWrites ? .deniedOrMissing(missing: ["Protein"]) : .authorized
    }
    func fetchTodaySnapshot() async throws -> HealthSnapshot { .empty() }
    func fetchRecentTrends(days: Int) async throws -> HealthTrendSummary { .empty }
    func writeMealNutrition(_ values: MealEstimateResult, at date: Date) async throws -> [String] {
        XCTFail("Meal persistence must use the stable meal ID API.")
        return []
    }
    func writeMealNutrition(_ values: MealEstimateResult, at date: Date, mealID: UUID, version: Int,
                            replacingSampleIDs: [String]) async throws -> HealthMealWriteResult {
        writeCalls.append(WriteCall(mealID: mealID, version: version, replacingIDs: replacingSampleIDs))
        if pauseWrites { await withCheckedContinuation { continuation in
            writeWaiter = continuation
            startWaiter?.resume()
            startWaiter = nil
        } }
        else { startWaiter?.resume(); startWaiter = nil }
        if denyWrites { throw MealTestFailure.healthDenied }
        logicalWrites.insert("\(mealID.uuidString):\(version)")
        return HealthMealWriteResult(sampleIDs: [mealID.uuidString], writtenFields: ["Dietary Energy", "Protein"], missingFields: [])
    }
    func deleteMealNutrition(mealID: UUID, sampleIDs: [String]) async throws {
        deletedMealIDs.append(mealID)
        if failDeletes { throw MealTestFailure.healthDenied }
    }
    func waitForWriteStart() async {
        if writeWaiter != nil { return }
        await withCheckedContinuation { startWaiter = $0 }
    }
    func releaseWrite() { writeWaiter?.resume(); writeWaiter = nil }
}

private final class MealTestCloud: MealRecordSyncing {
    var savedIDs: [UUID] = []
    var deletedIDs: [UUID] = []
    var failSaves = false
    var failDeletes = false
    var records: [UUID: MealRecord] = [:]
    func fetchMeals(for userId: UUID, on date: Date) async throws -> [MealRecord] {
        records.values.filter { Calendar.current.isDate($0.capturedAt, inSameDayAs: date) }
    }
    func fetchMeals(for userId: UUID, from start: Date, to end: Date) async throws -> [MealRecord] {
        records.values.filter { $0.capturedAt >= start && $0.capturedAt < end }
    }
    func saveMeal(_ meal: MealRecord, for userId: UUID) async throws {
        savedIDs.append(meal.id)
        if failSaves { throw MealTestFailure.offline }
        records[meal.id] = meal
    }
    func deleteMeal(id: UUID, for userId: UUID) async throws {
        deletedIDs.append(id)
        if failDeletes { throw MealTestFailure.offline }
        records[id] = nil
    }
}

private final class MealTestPhotos: MealPhotoStoring {
    var failDeletes = false
    var deleteAttempts = 0
    func uploadMealPhoto(_ imageData: Data, mealId: UUID, userId: UUID, capturedAt: Date) async throws -> String {
        "\(userId.uuidString)/\(mealId.uuidString).jpg"
    }
    func downloadMealPhoto(storagePath: String) async throws -> Data { Data([1, 2, 3]) }
    func deleteMealPhoto(storagePath: String) async throws {
        deleteAttempts += 1
        if failDeletes { throw MealTestFailure.offline }
    }
}

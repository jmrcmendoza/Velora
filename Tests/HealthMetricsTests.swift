import XCTest
@testable import Velora

final class HealthMetricsTests: XCTestCase {
    private let origin = Date(timeIntervalSince1970: 1_700_000_000)

    func testOverlappingSleepSourcesCountEachInstantOnce() {
        let window = interval(0, 10)
        let samples = [interval(1, 9), interval(1, 9), interval(2, 4), interval(4, 7)]
        XCTAssertEqual(SleepIntervalUnion.totalSeconds(samples, clippedTo: window), 8 * 3600)
    }

    func testSleepUnionClipsWindowAndPreservesAwakeGaps() {
        let samples = [interval(-2, 2), interval(3, 5), interval(4, 8), interval(12, 13)]
        XCTAssertEqual(SleepIntervalUnion.totalSeconds(samples, clippedTo: interval(0, 6)), 5 * 3600)
        XCTAssertEqual(SleepIntervalUnion.totalSeconds([], clippedTo: interval(0, 6)), 0)
    }

    func testEmptySnapshotHasNoObservedZeros() {
        let snapshot = HealthSnapshot.empty(at: origin)
        for metric in HealthMetric.allCases {
            XCTAssertEqual(snapshot.availability(for: metric), .noData)
            XCTAssertNil(snapshot.value(for: metric))
        }
        XCTAssertTrue(HealthTrendSummary.empty.steps.isEmpty)
        XCTAssertTrue(HealthTrendSummary.empty.sleep.isEmpty)
    }

    func testObservedZeroIsDifferentFromNoDataAndQueryFailure() throws {
        var snapshot = HealthSnapshot.empty(at: origin)
        snapshot.metricAvailability?[HealthMetric.steps.rawValue] = .available
        snapshot.metricAvailability?[HealthMetric.exercise.rawValue] = .failed("Device is locked")
        XCTAssertEqual(snapshot.value(for: .steps), 0)
        XCTAssertNil(snapshot.value(for: .exercise))
        XCTAssertEqual(snapshot.availability(for: .exercise), .failed("Device is locked"))
        let restored = try JSONDecoder().decode(HealthSnapshot.self, from: JSONEncoder().encode(snapshot))
        XCTAssertEqual(restored, snapshot)
    }

    func testLegacySnapshotDecodesWithoutAvailabilityMetadata() throws {
        let snapshot = HealthSnapshot(date: origin, steps: 123, activeEnergyKcal: 0,
                                      exerciseMinutes: 0, sleepHours: nil, bodyMassKg: nil, dietaryTotals: .zero)
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(snapshot)) as? [String: Any])
        object.removeValue(forKey: "metricAvailability")
        let decoded = try JSONDecoder().decode(HealthSnapshot.self, from: JSONSerialization.data(withJSONObject: object))
        XCTAssertEqual(decoded.value(for: .steps), 123)
        XCTAssertNil(decoded.value(for: .activeEnergy))
        XCTAssertNil(decoded.value(for: .sleep))
    }

    func testLegacyTrendsDecodeWithoutMetadataAndKeepMissingDaysAbsent() throws {
        let data = Data("{\"steps\":[],\"activeEnergy\":[],\"exercise\":[],\"sleep\":[]}".utf8)
        let decoded = try JSONDecoder().decode(HealthTrendSummary.self, from: data)
        XCTAssertEqual(decoded.availability(for: .steps), .noData)
        XCTAssertEqual(decoded, .empty)
    }

    func testMealHealthIdentityStaysStableAcrossRetriesAndSeparatesNutrients() {
        let mealID = UUID()
        let energy = MealHealthIdentity.syncIdentifier(mealID: mealID, nutrientIdentifier: "energy")
        XCTAssertEqual(energy, MealHealthIdentity.syncIdentifier(mealID: mealID, nutrientIdentifier: "energy"))
        XCTAssertNotEqual(energy, MealHealthIdentity.syncIdentifier(mealID: mealID, nutrientIdentifier: "protein"))
        XCTAssertNotEqual(energy, MealHealthIdentity.syncIdentifier(mealID: UUID(), nutrientIdentifier: "energy"))
    }

    func testWriteResultDoesNotClaimHealthSaveWithoutStoredSamples() {
        let empty = HealthMealWriteResult(sampleIDs: [], writtenFields: [], missingFields: [])
        XCTAssertFalse(empty.didWrite)
        XCTAssertTrue(empty.message.contains("no nutrition values"))
        let denied = HealthMealWriteResult(sampleIDs: [], writtenFields: [], missingFields: ["Protein"])
        XCTAssertFalse(denied.didWrite)
        XCTAssertTrue(denied.message.contains("missing"))
        let partial = HealthMealWriteResult(sampleIDs: [UUID().uuidString], writtenFields: ["Protein"], missingFields: ["Sodium"])
        XCTAssertTrue(partial.didWrite)
        XCTAssertTrue(partial.message.contains("Missing access: Sodium"))
        let retainedReceipt = HealthMealWriteResult(sampleIDs: [UUID().uuidString], writtenFields: [], missingFields: ["Protein"])
        XCTAssertFalse(retainedReceipt.didWrite)
    }

    func testMemoryTreatsMissingHealthDataAsUnknown() {
        var snapshot = HealthSnapshot.empty(at: origin)
        snapshot.sleepHours = 4 // An unavailable stale backing value must not win over metadata.
        let memory = CoachMemorySummary.make(meals: [], healthSnapshot: snapshot, healthTrends: .empty,
                                             latestCheckIn: nil, workoutMemory: .empty)
        XCTAssertTrue(memory.movementPatterns.note.contains("no synced step data"))
        XCTAssertTrue(memory.movementPatterns.note.contains("Missing days are unknown"))
        XCTAssertNil(memory.readinessPatterns.sleepHours)
        XCTAssertFalse(memory.safetyFlags.contains("short recent sleep"))
        XCTAssertNil(memory.nutritionPatterns.fiberG)
        XCTAssertEqual(memory.nutritionPatterns.proteinPattern, "unknown")
    }

    func testMemoryAveragesOnlyObservedDaysAndLabelsCoverage() {
        var trends = HealthTrendSummary.empty
        trends.steps = [HealthMetricTrendPoint(date: origin, value: 1000),
                        HealthMetricTrendPoint(date: origin.addingTimeInterval(86400), value: 3000)]
        let movement = MovementMemoryPatterns(healthSnapshot: .empty(at: origin), healthTrends: trends, workoutMemory: .empty)
        XCTAssertEqual(movement.averageSteps7Days, 2000)
        XCTAssertTrue(movement.note.contains("across 2 observed days"))
        XCTAssertFalse(movement.note.contains("0 exercise minutes"))
    }

    private func interval(_ startHours: Double, _ endHours: Double) -> DateInterval {
        DateInterval(start: origin.addingTimeInterval(startHours * 3600), end: origin.addingTimeInterval(endHours * 3600))
    }
}

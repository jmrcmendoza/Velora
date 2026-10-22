import Foundation
import HealthKit

enum HealthKitServiceError: LocalizedError {
    case healthDataUnavailable
    case quantityTypeUnavailable(String)
    case authorizationFailed
    case writeAuthorizationDenied
    case nutritionWriteFailed(String)

    var errorDescription: String? {
        switch self {
        case .healthDataUnavailable:
            "Apple Health is not available on this device."
        case .quantityTypeUnavailable(let name):
            "Apple Health does not support \(name) on this device."
        case .authorizationFailed:
            "Velora could not connect to Apple Health."
        case .writeAuthorizationDenied:
            "Apple Health access is missing for these nutrition fields. Your meal can still be saved in Velora. You can review write access in Settings."
        case .nutritionWriteFailed(let message):
            "Apple Health could not save meal nutrition: \(message)"
        }
    }
}

@MainActor
final class HealthKitService: HealthServicing {
    private let healthStore = HKHealthStore()
    private let calendar: Calendar
    private let authorizationMemory: UserDefaults

    private enum AuthorizationMemoryKey {
        static let didRequestRead = "velora.healthkit.didRequestReadAuthorization"
        static let didRequestNutritionWrite = "velora.healthkit.didRequestNutritionWriteAuthorization"
        static let requestedNutritionWriteSignature = "velora.healthkit.requestedNutritionWriteSignature"
    }

    init(calendar: Calendar = .current, authorizationMemory: UserDefaults = .standard) {
        self.calendar = calendar
        self.authorizationMemory = authorizationMemory
    }

    func requestReadAuthorizationIfNeeded() async throws {
        guard HKHealthStore.isHealthDataAvailable() else {
            throw HealthKitServiceError.healthDataUnavailable
        }

        let readTypes = try healthReadTypes()
        let requestStatus = try await authorizationRequestStatus(toShare: [], read: readTypes)
        guard requestStatus != .unnecessary else {
            authorizationMemory.set(true, forKey: AuthorizationMemoryKey.didRequestRead)
            return
        }

        guard requestStatus == .shouldRequest || !authorizationMemory.bool(forKey: AuthorizationMemoryKey.didRequestRead) else {
            return
        }

        try await requestAuthorization(toShare: [], read: readTypes, deniedError: .authorizationFailed)
        authorizationMemory.set(true, forKey: AuthorizationMemoryKey.didRequestRead)
    }

    func requestNutritionWriteAuthorization() async throws {
        guard HKHealthStore.isHealthDataAvailable() else {
            throw HealthKitServiceError.healthDataUnavailable
        }

        let shareTypes = try nutritionShareTypes()
        let requestStatus = try await authorizationRequestStatus(toShare: shareTypes, read: [])
        if requestStatus != .unnecessary {
            try await requestAuthorization(toShare: shareTypes, read: [], deniedError: .writeAuthorizationDenied)
        }
        rememberNutritionWriteRequest(for: shareTypes)
    }

    func nutritionWriteAuthorizationStatus() async -> HealthNutritionWriteAuthorizationStatus {
        guard HKHealthStore.isHealthDataAvailable() else {
            return .unavailable(HealthKitServiceError.healthDataUnavailable.localizedDescription)
        }

        do {
            let shareTypes = try nutritionShareTypes()
            let authorized = nutritionWriteStatusItems(in: shareTypes, matching: .sharingAuthorized)
            let missing = nutritionWriteStatusItems(in: shareTypes) { status in
                status != .sharingAuthorized
            }

            if missing.isEmpty {
                return .authorized
            }

            if !authorized.isEmpty {
                return .partial(authorized: authorized, missing: missing)
            }

            return .deniedOrMissing(missing: missing)
        } catch {
            return .unavailable(error.localizedDescription)
        }
    }

    func fetchTodaySnapshot() async throws -> HealthSnapshot {
        guard HKHealthStore.isHealthDataAvailable() else {
            throw HealthKitServiceError.healthDataUnavailable
        }

        let now = Date()
        let startOfDay = calendar.startOfDay(for: now)
        let sleepStart = calendar.date(byAdding: .hour, value: -24, to: now) ?? startOfDay

        async let steps = read { try await self.cumulativeQuantity(.stepCount, unit: .count(), start: startOfDay, end: now) }
        async let activeEnergy = read { try await self.cumulativeQuantity(.activeEnergyBurned, unit: .kilocalorie(), start: startOfDay, end: now) }
        async let exercise = read { try await self.cumulativeQuantity(.appleExerciseTime, unit: .minute(), start: startOfDay, end: now) }
        async let calories = read { try await self.cumulativeQuantity(.dietaryEnergyConsumed, unit: .kilocalorie(), start: startOfDay, end: now) }
        async let protein = read { try await self.cumulativeQuantity(.dietaryProtein, unit: .gram(), start: startOfDay, end: now) }
        async let carbs = read { try await self.cumulativeQuantity(.dietaryCarbohydrates, unit: .gram(), start: startOfDay, end: now) }
        async let fat = read { try await self.cumulativeQuantity(.dietaryFatTotal, unit: .gram(), start: startOfDay, end: now) }
        async let fiber = read { try await self.cumulativeQuantity(.dietaryFiber, unit: .gram(), start: startOfDay, end: now) }
        async let sugar = read { try await self.cumulativeQuantity(.dietarySugar, unit: .gram(), start: startOfDay, end: now) }
        async let saturatedFat = read { try await self.cumulativeQuantity(.dietaryFatSaturated, unit: .gram(), start: startOfDay, end: now) }
        async let sodium = read { try await self.cumulativeQuantity(.dietarySodium, unit: .gramUnit(with: .milli), start: startOfDay, end: now) }
        async let bodyMass = read { try await self.latestQuantity(.bodyMass, unit: .gramUnit(with: .kilo)) }
        async let sleep = read { try await self.sleepHours(start: sleepStart, end: now) }
        async let workouts = read { let values = try await self.workouts(start: startOfDay, end: now); return values.isEmpty ? nil : values }

        let readings = await [HealthMetric.steps: steps, .activeEnergy: activeEnergy, .exercise: exercise,
                             .calories: calories, .protein: protein, .carbs: carbs, .fat: fat, .fiber: fiber,
                             .sugar: sugar, .saturatedFat: saturatedFat, .sodium: sodium, .bodyMass: bodyMass, .sleep: sleep]
        let workoutReading = await workouts
        var availability = Dictionary(uniqueKeysWithValues: readings.map { ($0.key.rawValue, $0.value.availability) })
        availability[HealthMetric.workouts.rawValue] = workoutReading.availability

        return HealthSnapshot(
            date: now,
            steps: Int((readings[.steps]?.value ?? 0).rounded()),
            activeEnergyKcal: readings[.activeEnergy]?.value ?? 0,
            exerciseMinutes: Int((readings[.exercise]?.value ?? 0).rounded()),
            sleepHours: readings[.sleep]?.value,
            workouts: workoutReading.value ?? [],
            bodyMassKg: readings[.bodyMass]?.value,
            dietaryTotals: DietaryTotals(
                caloriesKcal: readings[.calories]?.value ?? 0,
                proteinG: readings[.protein]?.value ?? 0,
                carbsG: readings[.carbs]?.value ?? 0,
                fatG: readings[.fat]?.value ?? 0,
                fiberG: readings[.fiber]?.value ?? 0,
                sugarG: readings[.sugar]?.value ?? 0,
                saturatedFatG: readings[.saturatedFat]?.value ?? 0,
                sodiumMg: readings[.sodium]?.value ?? 0
            ),
            metricAvailability: availability
        )
    }

    func fetchRecentTrends(days: Int) async throws -> HealthTrendSummary {
        guard HKHealthStore.isHealthDataAvailable() else {
            throw HealthKitServiceError.healthDataUnavailable
        }

        let dayCount = max(days, 2)
        let today = calendar.startOfDay(for: .now)
        let start = calendar.date(byAdding: .day, value: -(dayCount - 1), to: today) ?? today
        let end = Date()

        async let steps = readTrend { try await self.dailyCumulativeQuantities(.stepCount, unit: .count(), start: start, end: end) }
        async let activeEnergy = readTrend { try await self.dailyCumulativeQuantities(.activeEnergyBurned, unit: .kilocalorie(), start: start, end: end) }
        async let exercise = readTrend { try await self.dailyCumulativeQuantities(.appleExerciseTime, unit: .minute(), start: start, end: end) }
        async let sleep = readTrend { try await self.dailySleepHours(start: start, end: end) }
        let readings = await [HealthMetric.steps: steps, .activeEnergy: activeEnergy, .exercise: exercise, .sleep: sleep]

        return HealthTrendSummary(
            steps: readings[.steps]?.value ?? [],
            activeEnergy: readings[.activeEnergy]?.value ?? [],
            exercise: readings[.exercise]?.value ?? [],
            sleep: readings[.sleep]?.value ?? [],
            metricAvailability: Dictionary(uniqueKeysWithValues: readings.map { ($0.key.rawValue, $0.value.availability) })
        )
    }

    private func read<Value: Sendable>(_ operation: () async throws -> Value?) async -> HealthReadResult<Value> {
        do {
            let value = try await operation()
            return HealthReadResult(value: value, availability: value == nil ? .noData : .available)
        } catch {
            return HealthReadResult(value: nil, availability: .failed(error.localizedDescription))
        }
    }

    private func readTrend(_ operation: () async throws -> [HealthMetricTrendPoint]) async -> HealthReadResult<[HealthMetricTrendPoint]> {
        await read { let points = try await operation(); return points.isEmpty ? nil : points }
    }

    func writeMealNutrition(_ values: MealEstimateResult, at date: Date) async throws -> [String] {
        let result = try await writeMealNutrition(values, at: date, mealID: UUID(), version: 1)
        return result.sampleIDs
    }

    func writeMealNutrition(
        _ values: MealEstimateResult,
        at date: Date,
        mealID: UUID,
        version: Int,
        replacingSampleIDs: [String] = []
    ) async throws -> HealthMealWriteResult {
        guard HKHealthStore.isHealthDataAvailable() else {
            throw HealthKitServiceError.healthDataUnavailable
        }

        guard NutritionWriteIdentifier.allCases.allSatisfy({ $0.value(in: values).isFinite && $0.value(in: values) >= 0 }) else {
            throw HealthKitServiceError.nutritionWriteFailed("Nutrition values must be finite, nonnegative numbers.")
        }

        let shareTypes = try nutritionShareTypes()
        try await requestNutritionWriteAuthorizationIfNeeded(for: shareTypes)
        let authorizedShareTypes = shareTypes.filter { healthStore.authorizationStatus(for: $0) == .sharingAuthorized }
        let predicate = mealPredicate(mealID: mealID, sampleIDs: replacingSampleIDs)
        let existing = try await nutritionSamples(matching: predicate)
        let missingFields = NutritionWriteIdentifier.allCases.filter { identifier in
            let hasValue = identifier.value(in: values) > 0 || existing.contains { $0.quantityType.identifier == identifier.rawValue.rawValue }
            return hasValue && !authorizedShareTypes.contains { $0.identifier == identifier.rawValue.rawValue }
        }.map(\.displayName).sorted()

        let samples = try nutritionSamples(for: values, at: date, mealID: mealID, version: version)
            .filter { authorizedShareTypes.contains($0.sampleType) }
        if !samples.isEmpty {
            try await saveNutritionSamples(samples)
        }

        // A zero edit needs to remove the previous nonzero sample. Do not remove
        // a newer version if an earlier in-flight request finishes late.
        let obsolete = existing.filter { sample in
            guard authorizedShareTypes.contains(sample.sampleType),
                  let identifier = NutritionWriteIdentifier.allCases.first(where: { $0.rawValue.rawValue == sample.quantityType.identifier }) else { return false }
            let storedVersion = (sample.metadata?[HKMetadataKeySyncVersion] as? NSNumber)?.intValue ?? 0
            let isLegacy = sample.metadata?["VeloraMealID"] == nil
            return (identifier.value(in: values) == 0 || isLegacy) && storedVersion <= max(version, 1)
        }
        try await deleteNutritionSamples(obsolete)

        // A duplicate sync identifier/version may keep the original object's UUID.
        // Return the stored UUIDs rather than UUIDs of the attempted new samples.
        let stored = try await nutritionSamples(matching: predicate)
        let confirmed = stored.filter { authorizedShareTypes.contains($0.sampleType) }
        let matchesRequestedValues = samples.allSatisfy { expected in
            guard let identifier = NutritionWriteIdentifier.allCases.first(where: { $0.rawValue.rawValue == expected.quantityType.identifier }) else { return false }
            return confirmed.contains { actual in
                actual.quantityType == expected.quantityType &&
                    abs(actual.quantity.doubleValue(for: identifier.unit) - expected.quantity.doubleValue(for: identifier.unit)) < 0.000_001 &&
                    abs(actual.startDate.timeIntervalSince(expected.startDate)) < 1
            }
        }
        let retainedZeroValues = confirmed.contains { sample in
            NutritionWriteIdentifier.allCases.first { $0.rawValue.rawValue == sample.quantityType.identifier }?.value(in: values) == 0
        }
        if !matchesRequestedValues || retainedZeroValues {
            throw HealthKitServiceError.nutritionWriteFailed("Apple Health has a different saved version. Your Velora meal is safe; retry Apple Health sync from the meal journal.")
        }
        return HealthMealWriteResult(
            sampleIDs: stored.map { $0.uuid.uuidString }.sorted(),
            writtenFields: Array(Set(confirmed.map { NutritionWriteIdentifier.displayName(for: $0.quantityType.identifier) ?? $0.quantityType.identifier })).sorted(),
            missingFields: missingFields
        )
    }

    func deleteMealNutrition(mealID: UUID, sampleIDs: [String]) async throws {
        guard HKHealthStore.isHealthDataAvailable() else {
            throw HealthKitServiceError.healthDataUnavailable
        }
        // Deletion is an explicit user action; it must not show a new access prompt.
        let samples = try await nutritionSamples(matching: mealPredicate(mealID: mealID, sampleIDs: sampleIDs))
        try await deleteNutritionSamples(samples)
    }

    private func mealPredicate(mealID: UUID, sampleIDs: [String]) -> NSPredicate {
        var identities = [HKQuery.predicateForObjects(withMetadataKey: "VeloraMealID", allowedValues: [mealID.uuidString.lowercased()])]
        let legacyIDs = Set(sampleIDs.compactMap(UUID.init(uuidString:)))
        if !legacyIDs.isEmpty {
            identities.append(HKQuery.predicateForObjects(with: legacyIDs))
        }
        return NSCompoundPredicate(andPredicateWithSubpredicates: [
            HKQuery.predicateForObjects(from: HKSource.default()),
            NSCompoundPredicate(orPredicateWithSubpredicates: identities)
        ])
    }

    private func nutritionSamples(matching predicate: NSPredicate) async throws -> [HKQuantitySample] {
        var result: [HKQuantitySample] = []
        for type in try nutritionShareTypes() {
            let samples: [HKQuantitySample] = try await withCheckedThrowingContinuation { continuation in
                let query = HKSampleQuery(sampleType: type, predicate: predicate, limit: HKObjectQueryNoLimit, sortDescriptors: nil) { _, samples, error in
                    if let error { continuation.resume(throwing: error) }
                    else { continuation.resume(returning: samples as? [HKQuantitySample] ?? []) }
                }
                healthStore.execute(query)
            }
            result.append(contentsOf: samples)
        }
        return result
    }

    private func deleteNutritionSamples(_ samples: [HKQuantitySample]) async throws {
        guard !samples.isEmpty else { return }
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            healthStore.delete(samples) { success, error in
                if let error { continuation.resume(throwing: HealthKitServiceError.nutritionWriteFailed(error.localizedDescription)) }
                else if success { continuation.resume() }
                else { continuation.resume(throwing: HealthKitServiceError.nutritionWriteFailed("The nutrition samples could not be deleted.")) }
            }
        }
    }

    private func requestNutritionWriteAuthorizationIfNeeded(for shareTypes: Set<HKSampleType>) async throws {
        let requestStatus = try await authorizationRequestStatus(toShare: shareTypes, read: [])
        guard requestStatus != .unnecessary else {
            rememberNutritionWriteRequest(for: shareTypes)
            return
        }

        guard shouldRequestNutritionWriteAuthorization(for: shareTypes) else {
            return
        }

        try await requestAuthorization(toShare: shareTypes, read: [], deniedError: .writeAuthorizationDenied)
        rememberNutritionWriteRequest(for: shareTypes)
    }

    private func shouldRequestNutritionWriteAuthorization(for shareTypes: Set<HKSampleType>) -> Bool {
        guard authorizationMemory.bool(forKey: AuthorizationMemoryKey.didRequestNutritionWrite) else {
            return true
        }

        let previousSignature = authorizationMemory.string(forKey: AuthorizationMemoryKey.requestedNutritionWriteSignature)
        return previousSignature != nutritionWriteSignature(for: shareTypes)
    }

    private func rememberNutritionWriteRequest(for shareTypes: Set<HKSampleType>) {
        authorizationMemory.set(true, forKey: AuthorizationMemoryKey.didRequestNutritionWrite)
        authorizationMemory.set(
            nutritionWriteSignature(for: shareTypes),
            forKey: AuthorizationMemoryKey.requestedNutritionWriteSignature
        )
    }

    private func nutritionWriteSignature(for shareTypes: Set<HKSampleType>) -> String {
        shareTypes
            .map(\.identifier)
            .sorted()
            .joined(separator: "|")
    }

    private func nutritionWriteStatusItems(
        in shareTypes: Set<HKSampleType>,
        matching expectedStatus: HKAuthorizationStatus
    ) -> [String] {
        nutritionWriteStatusItems(in: shareTypes) { status in
            status == expectedStatus
        }
    }

    private func nutritionWriteStatusItems(
        in shareTypes: Set<HKSampleType>,
        matching shouldInclude: (HKAuthorizationStatus) -> Bool
    ) -> [String] {
        shareTypes
            .filter { shouldInclude(healthStore.authorizationStatus(for: $0)) }
            .map(nutritionWriteDisplayName)
            .sorted()
    }

    private func nutritionWriteDisplayName(for sampleType: HKSampleType) -> String {
        NutritionWriteIdentifier.displayName(for: sampleType.identifier) ?? sampleType.identifier
    }

    private func saveNutritionSamples(_ samples: [HKQuantitySample]) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            healthStore.save(samples) { success, error in
                if let error {
                    continuation.resume(throwing: HealthKitServiceError.nutritionWriteFailed(error.localizedDescription))
                } else if success {
                    continuation.resume()
                } else {
                    continuation.resume(throwing: HealthKitServiceError.nutritionWriteFailed("HealthKit returned an unsuccessful save."))
                }
            }
        }

    }

    private func authorizationRequestStatus(toShare shareTypes: Set<HKSampleType>, read readTypes: Set<HKObjectType>) async throws -> HKAuthorizationRequestStatus {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<HKAuthorizationRequestStatus, Error>) in
            healthStore.getRequestStatusForAuthorization(toShare: shareTypes, read: readTypes) { status, error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume(returning: status)
                }
            }
        }
    }

    private func requestAuthorization(
        toShare shareTypes: Set<HKSampleType>,
        read readTypes: Set<HKObjectType>,
        deniedError: HealthKitServiceError
    ) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            healthStore.requestAuthorization(toShare: shareTypes, read: readTypes) { success, error in
                if let error {
                    continuation.resume(throwing: error)
                } else if success {
                    continuation.resume()
                } else {
                    continuation.resume(throwing: deniedError)
                }
            }
        }
    }

    private func healthReadTypes() throws -> Set<HKObjectType> {
        var types = Set<HKObjectType>()

        for identifier in HealthQuantityIdentifier.allCases {
            guard let quantityType = HKObjectType.quantityType(forIdentifier: identifier.rawValue) else {
                throw HealthKitServiceError.quantityTypeUnavailable(identifier.displayName)
            }

            types.insert(quantityType)
        }

        types.insert(HKObjectType.categoryType(forIdentifier: .sleepAnalysis)!)
        types.insert(HKObjectType.workoutType())
        return types
    }

    private func nutritionShareTypes() throws -> Set<HKSampleType> {
        try Set(NutritionWriteIdentifier.allCases.map { identifier in
            guard let quantityType = HKObjectType.quantityType(forIdentifier: identifier.rawValue) else {
                throw HealthKitServiceError.quantityTypeUnavailable(identifier.displayName)
            }
            return quantityType
        })
    }

    private func nutritionSamples(for values: MealEstimateResult, at date: Date, mealID: UUID, version: Int) throws -> [HKQuantitySample] {
        try [
            nutritionSample(.dietaryEnergyConsumed, value: values.caloriesKcal, unit: .kilocalorie(), date: date, mealID: mealID, version: version),
            nutritionSample(.dietaryProtein, value: values.proteinG, unit: .gram(), date: date, mealID: mealID, version: version),
            nutritionSample(.dietaryCarbohydrates, value: values.carbsG, unit: .gram(), date: date, mealID: mealID, version: version),
            nutritionSample(.dietaryFatTotal, value: values.fatG, unit: .gram(), date: date, mealID: mealID, version: version),
            nutritionSample(.dietaryFiber, value: values.fiberG, unit: .gram(), date: date, mealID: mealID, version: version),
            nutritionSample(.dietarySugar, value: values.sugarG, unit: .gram(), date: date, mealID: mealID, version: version),
            nutritionSample(.dietaryFatSaturated, value: values.saturatedFatG, unit: .gram(), date: date, mealID: mealID, version: version),
            nutritionSample(.dietarySodium, value: values.sodiumMg, unit: .gramUnit(with: .milli), date: date, mealID: mealID, version: version)
        ].compactMap { $0 }
    }

    private func nutritionSample(
        _ identifier: HKQuantityTypeIdentifier,
        value: Double,
        unit: HKUnit,
        date: Date,
        mealID: UUID,
        version: Int
    ) throws -> HKQuantitySample? {
        guard value > 0 else {
            return nil
        }

        guard let quantityType = HKQuantityType.quantityType(forIdentifier: identifier) else {
            throw HealthKitServiceError.quantityTypeUnavailable(identifier.rawValue)
        }

        let metadata: [String: Any] = [
            "VeloraMealWriteback": true,
            "VeloraMealID": mealID.uuidString.lowercased(),
            HKMetadataKeySyncIdentifier: MealHealthIdentity.syncIdentifier(mealID: mealID, nutrientIdentifier: identifier.rawValue),
            HKMetadataKeySyncVersion: NSNumber(value: max(version, 1))
        ]

        let endDate = date.addingTimeInterval(1)

        return HKQuantitySample(
            type: quantityType,
            quantity: HKQuantity(unit: unit, doubleValue: value),
            start: date,
            end: endDate,
            metadata: metadata
        )
    }

    private func cumulativeQuantity(
        _ identifier: HKQuantityTypeIdentifier,
        unit: HKUnit,
        start: Date,
        end: Date
    ) async throws -> Double? {
        guard let quantityType = HKQuantityType.quantityType(forIdentifier: identifier) else {
            throw HealthKitServiceError.quantityTypeUnavailable(identifier.rawValue)
        }

        let predicate = HKQuery.predicateForSamples(withStart: start, end: end, options: .strictStartDate)

        return try await withCheckedThrowingContinuation { continuation in
            let query = HKStatisticsQuery(
                quantityType: quantityType,
                quantitySamplePredicate: predicate,
                options: .cumulativeSum
            ) { _, statistics, error in
                if let error {
                    continuation.resume(throwing: error)
                    return
                }

                let value = statistics?.sumQuantity()?.doubleValue(for: unit)
                continuation.resume(returning: value)
            }

            healthStore.execute(query)
        }
    }

    private func dailyCumulativeQuantities(
        _ identifier: HKQuantityTypeIdentifier,
        unit: HKUnit,
        start: Date,
        end: Date
    ) async throws -> [HealthMetricTrendPoint] {
        guard let quantityType = HKQuantityType.quantityType(forIdentifier: identifier) else {
            throw HealthKitServiceError.quantityTypeUnavailable(identifier.rawValue)
        }

        let predicate = HKQuery.predicateForSamples(withStart: start, end: end, options: .strictStartDate)
        let interval = DateComponents(day: 1)

        return try await withCheckedThrowingContinuation { continuation in
            let query = HKStatisticsCollectionQuery(
                quantityType: quantityType,
                quantitySamplePredicate: predicate,
                options: .cumulativeSum,
                anchorDate: start,
                intervalComponents: interval
            )

            query.initialResultsHandler = { _, collection, error in
                if let error {
                    continuation.resume(throwing: error)
                    return
                }

                var points: [HealthMetricTrendPoint] = []
                collection?.enumerateStatistics(from: start, to: end) { statistics, _ in
                    guard statistics.startDate < end,
                          let quantity = statistics.sumQuantity() else { return }
                    points.append(
                        HealthMetricTrendPoint(
                            date: statistics.startDate,
                            value: quantity.doubleValue(for: unit)
                        )
                    )
                }

                continuation.resume(returning: points)
            }

            healthStore.execute(query)
        }
    }

    private func latestQuantity(
        _ identifier: HKQuantityTypeIdentifier,
        unit: HKUnit
    ) async throws -> Double? {
        guard let quantityType = HKQuantityType.quantityType(forIdentifier: identifier) else {
            throw HealthKitServiceError.quantityTypeUnavailable(identifier.rawValue)
        }

        let sort = NSSortDescriptor(key: HKSampleSortIdentifierEndDate, ascending: false)

        return try await withCheckedThrowingContinuation { continuation in
            let query = HKSampleQuery(
                sampleType: quantityType,
                predicate: nil,
                limit: 1,
                sortDescriptors: [sort]
            ) { _, samples, error in
                if let error {
                    continuation.resume(throwing: error)
                    return
                }

                let value = (samples?.first as? HKQuantitySample)?.quantity.doubleValue(for: unit)
                continuation.resume(returning: value)
            }

            healthStore.execute(query)
        }
    }

    private func sleepHours(start: Date, end: Date) async throws -> Double? {
        guard let sleepType = HKObjectType.categoryType(forIdentifier: .sleepAnalysis) else {
            throw HealthKitServiceError.quantityTypeUnavailable("Sleep")
        }

        let predicate = HKQuery.predicateForSamples(withStart: start, end: end)
        let asleepValues: Set<Int> = [
            HKCategoryValueSleepAnalysis.asleepUnspecified.rawValue,
            HKCategoryValueSleepAnalysis.asleepCore.rawValue,
            HKCategoryValueSleepAnalysis.asleepDeep.rawValue,
            HKCategoryValueSleepAnalysis.asleepREM.rawValue
        ]

        return try await withCheckedThrowingContinuation { continuation in
            let query = HKSampleQuery(
                sampleType: sleepType,
                predicate: predicate,
                limit: HKObjectQueryNoLimit,
                sortDescriptors: nil
            ) { _, samples, error in
                if let error {
                    continuation.resume(throwing: error)
                    return
                }

                let intervals = (samples as? [HKCategorySample] ?? [])
                    .filter { asleepValues.contains($0.value) }
                    .map { DateInterval(start: $0.startDate, end: $0.endDate) }
                let totalSeconds = SleepIntervalUnion.totalSeconds(intervals, clippedTo: DateInterval(start: start, end: end))

                continuation.resume(returning: totalSeconds > 0 ? totalSeconds / 3600 : nil)
            }

            healthStore.execute(query)
        }
    }

    private func dailySleepHours(start: Date, end: Date) async throws -> [HealthMetricTrendPoint] {
        guard let sleepType = HKObjectType.categoryType(forIdentifier: .sleepAnalysis) else {
            throw HealthKitServiceError.quantityTypeUnavailable("Sleep")
        }

        let predicate = HKQuery.predicateForSamples(withStart: start, end: end)
        let asleepValues: Set<Int> = [
            HKCategoryValueSleepAnalysis.asleepUnspecified.rawValue,
            HKCategoryValueSleepAnalysis.asleepCore.rawValue,
            HKCategoryValueSleepAnalysis.asleepDeep.rawValue,
            HKCategoryValueSleepAnalysis.asleepREM.rawValue
        ]

        return try await withCheckedThrowingContinuation { continuation in
            let query = HKSampleQuery(
                sampleType: sleepType,
                predicate: predicate,
                limit: HKObjectQueryNoLimit,
                sortDescriptors: nil
            ) { [calendar] _, samples, error in
                if let error {
                    continuation.resume(throwing: error)
                    return
                }

                let intervals = (samples as? [HKCategorySample] ?? [])
                    .filter { asleepValues.contains($0.value) }
                    .map { DateInterval(start: $0.startDate, end: $0.endDate) }
                var points: [HealthMetricTrendPoint] = []
                var day = start

                while day < end {
                    let nextDay = calendar.date(byAdding: .day, value: 1, to: day) ?? end
                    let totalSeconds = SleepIntervalUnion.totalSeconds(intervals, clippedTo: DateInterval(start: day, end: min(nextDay, end)))
                    if totalSeconds > 0 {
                        points.append(HealthMetricTrendPoint(date: day, value: totalSeconds / 3600))
                    }
                    day = nextDay
                }

                continuation.resume(returning: points)
            }

            healthStore.execute(query)
        }
    }

    private func workouts(start: Date, end: Date) async throws -> [WorkoutSummary] {
        let predicate = HKQuery.predicateForSamples(withStart: start, end: end, options: .strictStartDate)
        let sort = NSSortDescriptor(key: HKSampleSortIdentifierStartDate, ascending: false)

        return try await withCheckedThrowingContinuation { continuation in
            let query = HKSampleQuery(
                sampleType: HKObjectType.workoutType(),
                predicate: predicate,
                limit: 12,
                sortDescriptors: [sort]
            ) { _, samples, error in
                if let error {
                    continuation.resume(throwing: error)
                    return
                }

                let workouts = (samples as? [HKWorkout] ?? []).map { workout in
                    WorkoutSummary(
                        id: workout.uuid.uuidString,
                        startedAt: workout.startDate,
                        endedAt: workout.endDate,
                        activityName: workout.workoutActivityType.veloraDisplayName,
                        durationMinutes: Int((workout.duration / 60).rounded()),
                        activeEnergyKcal: workout.totalEnergyBurned?.doubleValue(for: .kilocalorie())
                    )
                }

                continuation.resume(returning: workouts)
            }

            healthStore.execute(query)
        }
    }
}

private enum HealthQuantityIdentifier: CaseIterable {
    case stepCount
    case activeEnergyBurned
    case appleExerciseTime
    case dietaryEnergyConsumed
    case dietaryProtein
    case dietaryCarbohydrates
    case dietaryFatTotal
    case dietaryFiber
    case dietarySugar
    case dietaryFatSaturated
    case dietarySodium
    case bodyMass

    var rawValue: HKQuantityTypeIdentifier {
        switch self {
        case .stepCount:
            .stepCount
        case .activeEnergyBurned:
            .activeEnergyBurned
        case .appleExerciseTime:
            .appleExerciseTime
        case .dietaryEnergyConsumed:
            .dietaryEnergyConsumed
        case .dietaryProtein:
            .dietaryProtein
        case .dietaryCarbohydrates:
            .dietaryCarbohydrates
        case .dietaryFatTotal:
            .dietaryFatTotal
        case .dietaryFiber:
            .dietaryFiber
        case .dietarySugar:
            .dietarySugar
        case .dietaryFatSaturated:
            .dietaryFatSaturated
        case .dietarySodium:
            .dietarySodium
        case .bodyMass:
            .bodyMass
        }
    }

    var displayName: String {
        switch self {
        case .stepCount:
            "Steps"
        case .activeEnergyBurned:
            "Active Energy"
        case .appleExerciseTime:
            "Exercise Time"
        case .dietaryEnergyConsumed:
            "Dietary Energy"
        case .dietaryProtein:
            "Protein"
        case .dietaryCarbohydrates:
            "Carbohydrates"
        case .dietaryFatTotal:
            "Fat"
        case .dietaryFiber:
            "Fiber"
        case .dietarySugar:
            "Sugar"
        case .dietaryFatSaturated:
            "Saturated Fat"
        case .dietarySodium:
            "Sodium"
        case .bodyMass:
            "Body Mass"
        }
    }
}

private struct HealthReadResult<Value: Sendable>: Sendable {
    var value: Value?
    var availability: HealthMetricAvailability
}

private enum NutritionWriteIdentifier: CaseIterable {
    case dietaryEnergyConsumed
    case dietaryProtein
    case dietaryCarbohydrates
    case dietaryFatTotal
    case dietaryFiber
    case dietarySugar
    case dietaryFatSaturated
    case dietarySodium

    var rawValue: HKQuantityTypeIdentifier {
        switch self {
        case .dietaryEnergyConsumed:
            .dietaryEnergyConsumed
        case .dietaryProtein:
            .dietaryProtein
        case .dietaryCarbohydrates:
            .dietaryCarbohydrates
        case .dietaryFatTotal:
            .dietaryFatTotal
        case .dietaryFiber:
            .dietaryFiber
        case .dietarySugar:
            .dietarySugar
        case .dietaryFatSaturated:
            .dietaryFatSaturated
        case .dietarySodium:
            .dietarySodium
        }
    }

    var displayName: String {
        switch self {
        case .dietaryEnergyConsumed:
            "Dietary Energy"
        case .dietaryProtein:
            "Protein"
        case .dietaryCarbohydrates:
            "Carbohydrates"
        case .dietaryFatTotal:
            "Fat"
        case .dietaryFiber:
            "Fiber"
        case .dietarySugar:
            "Sugar"
        case .dietaryFatSaturated:
            "Saturated Fat"
        case .dietarySodium:
            "Sodium"
        }
    }

    static func displayName(for identifier: String) -> String? {
        allCases.first { $0.rawValue.rawValue == identifier }?.displayName
    }

    func value(in values: MealEstimateResult) -> Double {
        switch self {
        case .dietaryEnergyConsumed: values.caloriesKcal
        case .dietaryProtein: values.proteinG
        case .dietaryCarbohydrates: values.carbsG
        case .dietaryFatTotal: values.fatG
        case .dietaryFiber: values.fiberG
        case .dietarySugar: values.sugarG
        case .dietaryFatSaturated: values.saturatedFatG
        case .dietarySodium: values.sodiumMg
        }
    }

    var unit: HKUnit {
        switch self {
        case .dietaryEnergyConsumed: .kilocalorie()
        case .dietarySodium: .gramUnit(with: .milli)
        default: .gram()
        }
    }
}

private extension HKWorkoutActivityType {
    var veloraDisplayName: String {
        switch self {
        case .running:
            "Run"
        case .walking:
            "Walk"
        case .cycling:
            "Cycling"
        case .traditionalStrengthTraining:
            "Strength Training"
        case .functionalStrengthTraining:
            "Functional Strength"
        case .yoga:
            "Yoga"
        case .highIntensityIntervalTraining:
            "HIIT"
        case .swimming:
            "Swim"
        default:
            "Workout"
        }
    }
}

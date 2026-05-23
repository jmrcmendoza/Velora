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
            "Apple Health did not grant nutrition write access. Tap Request write access in Velora settings, then enable nutrition categories in the Health access sheet."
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

        async let steps = cumulativeQuantity(.stepCount, unit: .count(), start: startOfDay, end: now)
        async let activeEnergy = cumulativeQuantity(.activeEnergyBurned, unit: .kilocalorie(), start: startOfDay, end: now)
        async let exercise = cumulativeQuantity(.appleExerciseTime, unit: .minute(), start: startOfDay, end: now)
        async let calories = cumulativeQuantity(.dietaryEnergyConsumed, unit: .kilocalorie(), start: startOfDay, end: now)
        async let protein = cumulativeQuantity(.dietaryProtein, unit: .gram(), start: startOfDay, end: now)
        async let carbs = cumulativeQuantity(.dietaryCarbohydrates, unit: .gram(), start: startOfDay, end: now)
        async let fat = cumulativeQuantity(.dietaryFatTotal, unit: .gram(), start: startOfDay, end: now)
        async let fiber = cumulativeQuantity(.dietaryFiber, unit: .gram(), start: startOfDay, end: now)
        async let sugar = cumulativeQuantity(.dietarySugar, unit: .gram(), start: startOfDay, end: now)
        async let saturatedFat = cumulativeQuantity(.dietaryFatSaturated, unit: .gram(), start: startOfDay, end: now)
        async let sodium = cumulativeQuantity(.dietarySodium, unit: .gramUnit(with: .milli), start: startOfDay, end: now)
        async let bodyMass = latestQuantity(.bodyMass, unit: .gramUnit(with: .kilo))
        async let sleep = sleepHours(start: sleepStart, end: now)
        async let workouts = workouts(start: startOfDay, end: now)

        let stepCount = (try? await steps) ?? 0
        let activeEnergyKcal = (try? await activeEnergy) ?? 0
        let exerciseMinutes = (try? await exercise) ?? 0
        let caloriesKcal = (try? await calories) ?? 0
        let proteinG = (try? await protein) ?? 0
        let carbsG = (try? await carbs) ?? 0
        let fatG = (try? await fat) ?? 0
        let fiberG = (try? await fiber) ?? 0
        let sugarG = (try? await sugar) ?? 0
        let saturatedFatG = (try? await saturatedFat) ?? 0
        let sodiumMg = (try? await sodium) ?? 0
        let bodyMassKg = try? await bodyMass
        let sleepHours = try? await sleep
        let workoutSummaries = (try? await workouts) ?? []

        return HealthSnapshot(
            date: now,
            steps: Int(stepCount.rounded()),
            activeEnergyKcal: activeEnergyKcal,
            exerciseMinutes: Int(exerciseMinutes.rounded()),
            sleepHours: sleepHours,
            workouts: workoutSummaries,
            bodyMassKg: bodyMassKg,
            dietaryTotals: DietaryTotals(
                caloriesKcal: caloriesKcal,
                proteinG: proteinG,
                carbsG: carbsG,
                fatG: fatG,
                fiberG: fiberG,
                sugarG: sugarG,
                saturatedFatG: saturatedFatG,
                sodiumMg: sodiumMg
            )
        )
    }

    func fetchRecentTrends(days: Int) async throws -> HealthTrendSummary {
        guard HKHealthStore.isHealthDataAvailable() else {
            throw HealthKitServiceError.healthDataUnavailable
        }

        let dayCount = max(days, 2)
        let today = calendar.startOfDay(for: .now)
        let start = calendar.date(byAdding: .day, value: -(dayCount - 1), to: today) ?? today
        let end = calendar.date(byAdding: .day, value: 1, to: today) ?? .now

        async let steps = dailyCumulativeQuantities(.stepCount, unit: .count(), start: start, end: end)
        async let activeEnergy = dailyCumulativeQuantities(.activeEnergyBurned, unit: .kilocalorie(), start: start, end: end)
        async let exercise = dailyCumulativeQuantities(.appleExerciseTime, unit: .minute(), start: start, end: end)
        async let sleep = dailySleepHours(start: start, end: end)

        return HealthTrendSummary(
            steps: (try? await steps) ?? Self.emptyTrendPoints(days: dayCount, calendar: calendar),
            activeEnergy: (try? await activeEnergy) ?? Self.emptyTrendPoints(days: dayCount, calendar: calendar),
            exercise: (try? await exercise) ?? Self.emptyTrendPoints(days: dayCount, calendar: calendar),
            sleep: (try? await sleep) ?? Self.emptyTrendPoints(days: dayCount, calendar: calendar)
        )
    }

    private static func emptyTrendPoints(days: Int, calendar: Calendar) -> [HealthMetricTrendPoint] {
        let today = calendar.startOfDay(for: .now)
        return (0..<days).map { index in
            let date = calendar.date(byAdding: .day, value: index - days + 1, to: today) ?? today
            return HealthMetricTrendPoint(date: date, value: 0)
        }
    }

    func writeMealNutrition(_ values: MealEstimateResult, at date: Date) async throws -> [String] {
        guard HKHealthStore.isHealthDataAvailable() else {
            throw HealthKitServiceError.healthDataUnavailable
        }

        let shareTypes = try nutritionShareTypes()
        try await requestNutritionWriteAuthorizationIfNeeded(for: shareTypes)

        let authorizedShareTypes = shareTypes.filter { healthStore.authorizationStatus(for: $0) == .sharingAuthorized }
        guard !authorizedShareTypes.isEmpty else {
            throw HealthKitServiceError.writeAuthorizationDenied
        }

        return try await saveNutritionSamples(for: values, at: date, authorizedShareTypes: authorizedShareTypes)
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

    private func saveNutritionSamples(
        for values: MealEstimateResult,
        at date: Date,
        authorizedShareTypes: Set<HKSampleType>
    ) async throws -> [String] {
        let samples = try nutritionSamples(for: values, at: date)
            .filter { authorizedShareTypes.contains($0.sampleType) }
        guard !samples.isEmpty else {
            throw HealthKitServiceError.writeAuthorizationDenied
        }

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

        return samples.map { $0.uuid.uuidString }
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

    private func nutritionSamples(for values: MealEstimateResult, at date: Date) throws -> [HKQuantitySample] {
        try [
            nutritionSample(.dietaryEnergyConsumed, value: values.caloriesKcal, unit: .kilocalorie(), date: date),
            nutritionSample(.dietaryProtein, value: values.proteinG, unit: .gram(), date: date),
            nutritionSample(.dietaryCarbohydrates, value: values.carbsG, unit: .gram(), date: date),
            nutritionSample(.dietaryFatTotal, value: values.fatG, unit: .gram(), date: date),
            nutritionSample(.dietaryFiber, value: values.fiberG, unit: .gram(), date: date),
            nutritionSample(.dietarySugar, value: values.sugarG, unit: .gram(), date: date),
            nutritionSample(.dietaryFatSaturated, value: values.saturatedFatG, unit: .gram(), date: date),
            nutritionSample(.dietarySodium, value: values.sodiumMg, unit: .gramUnit(with: .milli), date: date)
        ].compactMap { $0 }
    }

    private func nutritionSample(
        _ identifier: HKQuantityTypeIdentifier,
        value: Double,
        unit: HKUnit,
        date: Date
    ) throws -> HKQuantitySample? {
        guard value > 0 else {
            return nil
        }

        guard let quantityType = HKQuantityType.quantityType(forIdentifier: identifier) else {
            throw HealthKitServiceError.quantityTypeUnavailable(identifier.rawValue)
        }

        let metadata: [String: Any] = [
            "VeloraMealWriteback": true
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
    ) async throws -> Double {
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

                let value = statistics?.sumQuantity()?.doubleValue(for: unit) ?? 0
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
                    points.append(
                        HealthMetricTrendPoint(
                            date: statistics.startDate,
                            value: statistics.sumQuantity()?.doubleValue(for: unit) ?? 0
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

                let totalSeconds = (samples as? [HKCategorySample])?.reduce(0.0) { total, sample in
                    guard asleepValues.contains(sample.value) else {
                        return total
                    }

                    let intervalStart = max(sample.startDate, start)
                    let intervalEnd = min(sample.endDate, end)
                    return total + max(intervalEnd.timeIntervalSince(intervalStart), 0)
                } ?? 0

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

                let sleepSamples = samples as? [HKCategorySample] ?? []
                var points: [HealthMetricTrendPoint] = []
                var day = start

                while day < end {
                    let nextDay = calendar.date(byAdding: .day, value: 1, to: day) ?? end
                    let totalSeconds = sleepSamples.reduce(0.0) { total, sample in
                        guard asleepValues.contains(sample.value) else {
                            return total
                        }

                        let intervalStart = max(sample.startDate, day)
                        let intervalEnd = min(sample.endDate, nextDay)
                        return total + max(intervalEnd.timeIntervalSince(intervalStart), 0)
                    }

                    points.append(HealthMetricTrendPoint(date: day, value: totalSeconds / 3600))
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

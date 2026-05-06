import Foundation
import HealthKit

enum HealthKitServiceError: LocalizedError {
    case healthDataUnavailable
    case quantityTypeUnavailable(String)
    case authorizationFailed

    var errorDescription: String? {
        switch self {
        case .healthDataUnavailable:
            "Apple Health is not available on this device."
        case .quantityTypeUnavailable(let name):
            "Apple Health does not support \(name) on this device."
        case .authorizationFailed:
            "Velora could not connect to Apple Health."
        }
    }
}

@MainActor
final class HealthKitService: HealthServicing {
    private let healthStore = HKHealthStore()
    private let calendar: Calendar

    init(calendar: Calendar = .current) {
        self.calendar = calendar
    }

    func requestAuthorization() async throws {
        guard HKHealthStore.isHealthDataAvailable() else {
            throw HealthKitServiceError.healthDataUnavailable
        }

        let readTypes = try healthReadTypes()

        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            healthStore.requestAuthorization(toShare: [], read: readTypes) { success, error in
                if let error {
                    continuation.resume(throwing: error)
                } else if success {
                    continuation.resume()
                } else {
                    continuation.resume(throwing: HealthKitServiceError.authorizationFailed)
                }
            }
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
        async let bodyMass = latestQuantity(.bodyMass, unit: .gramUnit(with: .kilo))
        async let sleep = sleepHours(start: sleepStart, end: now)

        return try await HealthSnapshot(
            date: now,
            steps: Int(steps.rounded()),
            activeEnergyKcal: activeEnergy,
            exerciseMinutes: Int(exercise.rounded()),
            sleepHours: sleep,
            bodyMassKg: bodyMass,
            dietaryTotals: DietaryTotals(
                caloriesKcal: calories,
                proteinG: protein,
                carbsG: carbs,
                fatG: fat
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

        return try await HealthTrendSummary(
            steps: steps,
            activeEnergy: activeEnergy,
            exercise: exercise,
            sleep: sleep
        )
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
}

private enum HealthQuantityIdentifier: CaseIterable {
    case stepCount
    case activeEnergyBurned
    case appleExerciseTime
    case dietaryEnergyConsumed
    case dietaryProtein
    case dietaryCarbohydrates
    case dietaryFatTotal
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
        case .bodyMass:
            "Body Mass"
        }
    }
}

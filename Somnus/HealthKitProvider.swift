import Foundation
import HealthKit

/// Reads from HealthKit. Read-only: Somnus never writes health data.
nonisolated struct HealthKitProvider: HealthDataProviding {
    private let store = HKHealthStore()
    private let calendar = Calendar.current

    private static let quantityTypes: [HKQuantityTypeIdentifier] = [
        .heartRate, .heartRateVariabilitySDNN, .restingHeartRate, .stepCount,
        .activeEnergyBurned, .appleExerciseTime,
    ]

    func requestAuthorization() async throws {
        guard HKHealthStore.isHealthDataAvailable() else { throw HealthError.unavailable }
        // Date of birth is only used to estimate maximum heart rate for strain.
        var types: Set<HKObjectType> = [HKCategoryType(.sleepAnalysis), HKCharacteristicType(.dateOfBirth)]
        for identifier in Self.quantityTypes {
            types.insert(HKQuantityType(identifier))
        }
        try await store.requestAuthorization(toShare: [], read: types)
    }

    func sleepNights(days: Int) async throws -> [SleepNight] {
        let days = NightBuilder.days(count: days, endingAt: Date(), calendar: calendar)
        guard let first = days.first else { return [] }
        let start = NightBuilder.window(for: first, calendar: calendar).start
        let descriptor = HKSampleQueryDescriptor(
            predicates: [.categorySample(
                type: HKCategoryType(.sleepAnalysis),
                predicate: HKQuery.predicateForSamples(withStart: start, end: nil)
            )],
            sortDescriptors: [SortDescriptor(\.startDate)]
        )
        let segments = try await descriptor.result(for: store).compactMap { sample -> SleepSegment? in
            guard let stage = Self.stage(for: sample.value) else { return nil }
            return SleepSegment(
                stage: stage,
                start: sample.startDate,
                end: sample.endDate,
                source: sample.sourceRevision.source.bundleIdentifier
            )
        }
        return NightBuilder.nights(from: segments, days: days, calendar: calendar)
    }

    func dailyMetrics(days: Int) async throws -> [DailyMetric] {
        let days = NightBuilder.days(count: days, endingAt: Date(), calendar: calendar)
        guard let first = days.first else { return [] }
        let perMinute = HKUnit.count().unitDivided(by: .minute())
        let resting = try await dailyValues(.restingHeartRate, unit: perMinute, from: first)
        let hrv = try await dailyValues(.heartRateVariabilitySDNN, unit: .secondUnit(with: .milli), from: first)
        let heartRate = try await dailyValues(.heartRate, unit: perMinute, from: first)
        let steps = try await dailyValues(.stepCount, unit: .count(), from: first, sum: true)
        let energy = try await dailyValues(.activeEnergyBurned, unit: .kilocalorie(), from: first, sum: true)
        let exercise = try await dailyValues(.appleExerciseTime, unit: .minute(), from: first, sum: true)
        let strain = try await dailyStrain(from: first)
        return days.map {
            DailyMetric(
                day: $0,
                restingHeartRate: resting[$0],
                hrv: hrv[$0],
                heartRate: heartRate[$0],
                steps: steps[$0],
                activeEnergy: energy[$0],
                exerciseMinutes: exercise[$0],
                strain: strain[$0]
            )
        }
    }

    /// Strain per day, from 5-minute heart-rate averages. Empty when Health has no date of
    /// birth (or it was not shared): without age there is no maximum heart rate to score against.
    private func dailyStrain(from start: Date) async throws -> [Date: Double] {
        guard let birthday = try? store.dateOfBirthComponents(),
              let birthDate = birthday.date ?? calendar.date(from: birthday),
              let age = calendar.dateComponents([.year], from: birthDate, to: Date()).year
        else { return [:] }
        let descriptor = HKStatisticsCollectionQueryDescriptor(
            predicate: .quantitySample(
                type: HKQuantityType(.heartRate),
                predicate: HKQuery.predicateForSamples(withStart: start, end: nil)
            ),
            options: .discreteAverage,
            anchorDate: start,
            intervalComponents: DateComponents(minute: Strain.bucketMinutes)
        )
        let perMinute = HKUnit.count().unitDivided(by: .minute())
        var buckets: [Date: [Double]] = [:]
        for statistics in try await descriptor.result(for: store).statistics() {
            guard let average = statistics.averageQuantity() else { continue }
            buckets[calendar.startOfDay(for: statistics.startDate), default: []]
                .append(average.doubleValue(for: perMinute))
        }
        let maxHeartRate = Strain.maxHeartRate(age: age)
        return buckets.mapValues { Strain.points(heartRates: $0, maxHeartRate: maxHeartRate) }
    }

    /// Stage samples map one to one. `inBed` is not sleep, so it is dropped;
    /// `asleepUnspecified` is the fallback from sources that do not track stages.
    private static func stage(for value: Int) -> SleepStage? {
        switch HKCategoryValueSleepAnalysis(rawValue: value) {
        case .asleepCore: .core
        case .asleepDeep: .deep
        case .asleepREM: .rem
        case .awake: .awake
        case .asleepUnspecified: .unspecified
        default: nil
        }
    }

    /// Daily average (or sum) keyed by start of day. HealthKit merges overlapping sources itself here.
    private func dailyValues(
        _ identifier: HKQuantityTypeIdentifier,
        unit: HKUnit,
        from start: Date,
        sum: Bool = false
    ) async throws -> [Date: Double] {
        let descriptor = HKStatisticsCollectionQueryDescriptor(
            predicate: .quantitySample(
                type: HKQuantityType(identifier),
                predicate: HKQuery.predicateForSamples(withStart: start, end: nil)
            ),
            options: sum ? .cumulativeSum : .discreteAverage,
            anchorDate: start,
            intervalComponents: DateComponents(day: 1)
        )
        var values: [Date: Double] = [:]
        for statistics in try await descriptor.result(for: store).statistics() {
            let quantity = sum ? statistics.sumQuantity() : statistics.averageQuantity()
            values[statistics.startDate] = quantity?.doubleValue(for: unit)
        }
        return values
    }
}

import Foundation
import HealthKit

struct HealthSnapshot {
    var steps: Int = 0
    var activeKcal: Int = 0
    var restingHeartRate: Int = 0
    var sleepHours: Double = 0
    var weightKg: Double = 0
}

@MainActor
final class HealthKitManager: ObservableObject {
    private let store = HKHealthStore()
    @Published var authorized = false
    @Published var snapshot = HealthSnapshot()
    @Published var statusMessage = "未授权"

    static var isAvailable: Bool { HKHealthStore.isHealthDataAvailable() }

    private var writeTypes: Set<HKSampleType> {
        var types: Set<HKSampleType> = []
        for id: HKQuantityTypeIdentifier in [.dietaryEnergyConsumed, .dietaryProtein,
                                             .dietaryCarbohydrates, .dietaryFatTotal, .bodyMass] {
            if let t = HKObjectType.quantityType(forIdentifier: id) { types.insert(t) }
        }
        return types
    }

    private var readTypes: Set<HKObjectType> {
        var types: Set<HKObjectType> = []
        for id: HKQuantityTypeIdentifier in [.stepCount, .activeEnergyBurned,
                                             .restingHeartRate, .bodyMass] {
            if let t = HKObjectType.quantityType(forIdentifier: id) { types.insert(t) }
        }
        if let sleep = HKObjectType.categoryType(forIdentifier: .sleepAnalysis) {
            types.insert(sleep)
        }
        return types
    }

    func requestAuthorization() async {
        guard Self.isAvailable else {
            statusMessage = "此设备不支持 HealthKit"
            return
        }
        do {
            try await store.requestAuthorization(toShare: writeTypes, read: readTypes)
            authorized = true
            statusMessage = "已授权"
            await refresh()
        } catch {
            statusMessage = "授权失败：\(error.localizedDescription)"
        }
    }

    /// 把一餐写入苹果健康：膳食能量/蛋白质/碳水/脂肪。
    /// 用 HKMetadataKeySyncIdentifier 标记来源记录 UUID（借鉴 fud-ai 的做法），
    /// 避免重复写入、便于日后同步去重。
    func writeMeal(_ meal: MealEntry) async throws {
        let items: [(HKQuantityTypeIdentifier, Double, HKUnit)] = [
            (.dietaryEnergyConsumed, Double(meal.kcal), .kilocalorie()),
            (.dietaryProtein, meal.proteinG, .gram()),
            (.dietaryCarbohydrates, meal.carbsG, .gram()),
            (.dietaryFatTotal, meal.fatG, .gram())
        ]
        let metadata: [String: Any] = [
            HKMetadataKeySyncIdentifier: meal.id.uuidString,
            HKMetadataKeySyncVersion: 1
        ]
        var samples: [HKQuantitySample] = []
        for (id, value, unit) in items where value > 0 {
            guard let type = HKObjectType.quantityType(forIdentifier: id) else { continue }
            let quantity = HKQuantity(unit: unit, doubleValue: value)
            samples.append(HKQuantitySample(type: type, quantity: quantity,
                                            start: meal.date, end: meal.date,
                                            metadata: metadata))
        }
        try await store.save(samples)
    }

    func writeWeight(kg: Double, date: Date = Date()) async throws {
        guard let type = HKObjectType.quantityType(forIdentifier: .bodyMass) else { return }
        let sample = HKQuantitySample(type: type,
                                      quantity: HKQuantity(unit: .gramUnit(with: .kilo), doubleValue: kg),
                                      start: date, end: date)
        try await store.save(sample)
    }

    func refresh() async {
        guard Self.isAvailable else { return }
        let cal = Calendar.current
        let start = cal.startOfDay(for: Date())
        let end = Date()

        async let steps = sum(.stepCount, unit: .count(), start: start, end: end)
        async let active = sum(.activeEnergyBurned, unit: .kilocalorie(), start: start, end: end)
        async let rhr = latest(.restingHeartRate, unit: HKUnit.count().unitDivided(by: .minute()))
        async let weight = latest(.bodyMass, unit: .gramUnit(with: .kilo))
        async let sleep = sleepHours()

        snapshot = HealthSnapshot(steps: Int(await steps),
                                  activeKcal: Int(await active),
                                  restingHeartRate: Int(await rhr),
                                  sleepHours: await sleep,
                                  weightKg: await weight)
    }

    private func sum(_ id: HKQuantityTypeIdentifier, unit: HKUnit, start: Date, end: Date) async -> Double {
        guard let type = HKObjectType.quantityType(forIdentifier: id) else { return 0 }
        let predicate = HKQuery.predicateForSamples(withStart: start, end: end)
        return await withCheckedContinuation { cont in
            let query = HKStatisticsQuery(quantityType: type, quantitySamplePredicate: predicate,
                                          options: .cumulativeSum) { _, stats, _ in
                cont.resume(returning: stats?.sumQuantity()?.doubleValue(for: unit) ?? 0)
            }
            store.execute(query)
        }
    }

    private func latest(_ id: HKQuantityTypeIdentifier, unit: HKUnit) async -> Double {
        guard let type = HKObjectType.quantityType(forIdentifier: id) else { return 0 }
        let sort = NSSortDescriptor(key: HKSampleSortIdentifierEndDate, ascending: false)
        return await withCheckedContinuation { cont in
            let query = HKSampleQuery(sampleType: type, predicate: nil, limit: 1, sortDescriptors: [sort]) { _, samples, _ in
                let value = (samples?.first as? HKQuantitySample)?.quantity.doubleValue(for: unit) ?? 0
                cont.resume(returning: value)
            }
            store.execute(query)
        }
    }

    private func sleepHours() async -> Double {
        guard let type = HKObjectType.categoryType(forIdentifier: .sleepAnalysis) else { return 0 }
        let end = Date()
        let start = Calendar.current.date(byAdding: .hour, value: -24, to: end) ?? end
        let predicate = HKQuery.predicateForSamples(withStart: start, end: end)
        return await withCheckedContinuation { cont in
            let query = HKSampleQuery(sampleType: type, predicate: predicate,
                                      limit: HKObjectQueryNoLimit, sortDescriptors: nil) { _, samples, _ in
                var seconds: TimeInterval = 0
                for sample in samples ?? [] {
                    guard let s = sample as? HKCategorySample else { continue }
                    if s.value == HKCategoryValueSleepAnalysis.asleepUnspecified.rawValue
                        || s.value == HKCategoryValueSleepAnalysis.asleepCore.rawValue
                        || s.value == HKCategoryValueSleepAnalysis.asleepDeep.rawValue
                        || s.value == HKCategoryValueSleepAnalysis.asleepREM.rawValue {
                        seconds += s.endDate.timeIntervalSince(s.startDate)
                    }
                }
                cont.resume(returning: seconds / 3600)
            }
            store.execute(query)
        }
    }
}

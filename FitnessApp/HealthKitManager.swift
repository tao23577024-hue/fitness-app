import Foundation
import HealthKit

/// 今日一次锻炼（来自苹果健康 HKWorkout，含手表/健身 app/其他 app 记录的）
struct TodayWorkout: Identifiable {
    var id = UUID()
    var name: String
    var durationMin: Int
    var kcal: Int
    var startDate: Date = Date()
}

struct HealthSnapshot {
    var steps: Int = 0
    var activeKcal: Int = 0
    var restingHeartRate: Int = 0
    var sleepHours: Double = 0
    var weightKg: Double = 0
    /// 今日锻炼分钟（appleExerciseTime 累计）
    var exerciseMinutes: Int = 0
    /// 今日站立小时（优先 appleStandHour 达标小时数，无数据时按 appleStandTime 分钟/60 估）
    var standHours: Int = 0
    /// 今日锻炼列表（按开始时间升序）
    var todayWorkouts: [TodayWorkout] = []
    /// 近似判断：最近 30 分钟内有刚结束（或疑似进行中）的锻炼。
    /// HealthKit 没有「实时进行中锻炼」API：手表上正在进行的锻炼要等结束并同步后
    /// 才以 HKWorkout 出现，所以这里只能用 endDate 接近现在来近似（见 refresh 注释）。
    var isWorkoutActive: Bool = false

    // MARK: 活动圆环（苹果健身三环）
    /// 活动能量目标（千卡），可调常量：改这里即改圆环目标
    var moveGoalKcal: Int = 600
    /// 锻炼分钟目标，可调常量
    var exerciseGoalMin: Int = 30
    /// 站立小时目标，可调常量
    var standGoalH: Int = 12

    var moveKcal: Int { activeKcal }
    var exerciseMin: Int { exerciseMinutes }
    var standH: Int { standHours }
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
        // activeEnergyBurned：HKWorkoutBuilder 写入锻炼热量样本必需的分享权限，
        // 缺了它锻炼能写进去但没有千卡、活动圆环也不动。
        for id: HKQuantityTypeIdentifier in [.dietaryEnergyConsumed, .dietaryProtein,
                                             .dietaryCarbohydrates, .dietaryFatTotal, .bodyMass,
                                             .activeEnergyBurned] {
            if let t = HKObjectType.quantityType(forIdentifier: id) { types.insert(t) }
        }
        // 锻炼本身（健身 app 可见）
        types.insert(HKObjectType.workoutType())
        return types
    }

    private var readTypes: Set<HKObjectType> {
        var types: Set<HKObjectType> = []
        for id: HKQuantityTypeIdentifier in [.stepCount, .activeEnergyBurned,
                                             .restingHeartRate, .bodyMass,
                                             .appleExerciseTime, .appleStandTime] {
            if let t = HKObjectType.quantityType(forIdentifier: id) { types.insert(t) }
        }
        if let sleep = HKObjectType.categoryType(forIdentifier: .sleepAnalysis) {
            types.insert(sleep)
        }
        // 站立圆环的真实口径是「达标小时数」（appleStandHour），
        // appleStandTime 只是站立总分钟数；两者都读，前者优先、后者兜底。
        if let standHour = HKObjectType.categoryType(forIdentifier: .appleStandHour) {
            types.insert(standHour)
        }
        types.insert(HKObjectType.workoutType())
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

    /// 把一次训练写入苹果健康（健身 app / 活动圆环可见）。
    /// 用 HKWorkoutBuilder（iOS 17 起 HKWorkout 直接初始化已弃用）：
    /// begin → 加入活动能量样本 → end → finish，热量才会计入锻炼总消耗与活动环。
    /// 带 sync identifier 元数据，便于日后同步去重（与 writeMeal 同一做法）。
    /// - energyKcal 为调用方估算值（无心率数据时只能粗算），<= 0 时只写时长不写热量。
    func writeWorkout(start: Date, end: Date,
                      activityType: HKWorkoutActivityType,
                      energyKcal: Double) async throws {
        guard end > start else { return }
        let configuration = HKWorkoutConfiguration()
        configuration.activityType = activityType
        configuration.locationType = .indoor

        let builder = HKWorkoutBuilder(healthStore: store,
                                       configuration: configuration,
                                       device: .local())
        do {
            // HKWorkoutBuilder 各步只有 completion 版，无 async 版，逐个桥接
            try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, Error>) in
                builder.beginCollection(withStart: start) { ok, error in
                    if let error { cont.resume(throwing: error) }
                    else if ok { cont.resume() }
                    else { cont.resume(throwing: NSError(domain: "HealthKit", code: -1)) }
                }
            }
            try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, Error>) in
                builder.addMetadata([
                    HKMetadataKeySyncIdentifier: UUID().uuidString,
                    HKMetadataKeySyncVersion: 1
                ]) { ok, error in
                    if let error { cont.resume(throwing: error) }
                    else if ok { cont.resume() }
                    else { cont.resume(throwing: NSError(domain: "HealthKit", code: -1)) }
                }
            }
            if energyKcal > 0,
               let energyType = HKObjectType.quantityType(forIdentifier: .activeEnergyBurned) {
                let sample = HKQuantitySample(
                    type: energyType,
                    quantity: HKQuantity(unit: .kilocalorie(), doubleValue: energyKcal),
                    start: start, end: end)
                try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, Error>) in
                    builder.add([sample]) { ok, error in
                        if let error { cont.resume(throwing: error) }
                        else if ok { cont.resume() }
                        else { cont.resume(throwing: NSError(domain: "HealthKit", code: -1)) }
                    }
                }
            }
            try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, Error>) in
                builder.endCollection(withEnd: end) { ok, error in
                    if let error { cont.resume(throwing: error) }
                    else if ok { cont.resume() }
                    else { cont.resume(throwing: NSError(domain: "HealthKit", code: -1)) }
                }
            }
            _ = try await withCheckedThrowingContinuation { (cont: CheckedContinuation<HKWorkout?, Error>) in
                builder.finishWorkout { workout, error in
                    if let error { cont.resume(throwing: error) }
                    else { cont.resume(returning: workout) }
                }
            }
        } catch {
            builder.discardWorkout()
            throw error
        }
        // 写完立刻刷新，今日页圆环/锻炼列表/isWorkoutActive 马上跟上
        await refresh()
    }

    func refresh() async {
        guard Self.isAvailable else { return }
        // authorized 是会话内标志，重启后会丢；用「锻炼」分享授权状态恢复它
        // （读取授权状态系统不暴露，只能以分享状态近似）。
        // 旧版本用户没授过 workoutType，状态为 notDetermined，会继续显示授权引导，
        // 点一次即可把新增的锻炼/圆环类型一并授上。
        if store.authorizationStatus(for: HKObjectType.workoutType()) == .sharingAuthorized {
            authorized = true
            statusMessage = "已授权"
        }
        let cal = Calendar.current
        let start = cal.startOfDay(for: Date())
        let end = Date()

        // 不用 async let：@MainActor 类里 async let 捕获 self 不被支持，顺序 await
        let steps = await sum(.stepCount, unit: .count(), start: start, end: end)
        let active = await sum(.activeEnergyBurned, unit: .kilocalorie(), start: start, end: end)
        let rhr = await latest(.restingHeartRate, unit: HKUnit.count().unitDivided(by: .minute()))
        let weight = await latest(.bodyMass, unit: .gramUnit(with: .kilo))
        let sleep = await sleepHours()
        // 锻炼分钟 / 站立分钟的单位都是 minute
        let exercise = await sum(.appleExerciseTime, unit: .minute(), start: start, end: end)
        let standMinutes = await sum(.appleStandTime, unit: .minute(), start: start, end: end)
        let standHoursValue = await standHoursToday(start: start, end: end)
        let workoutInfo = await recentWorkouts(dayStart: start, now: end)

        snapshot = HealthSnapshot(
            steps: Int(steps),
            activeKcal: Int(active),
            restingHeartRate: Int(rhr),
            sleepHours: sleep,
            weightKg: weight,
            exerciseMinutes: Int(exercise.rounded()),
            // 优先站立达标小时数；没有 appleStandHour 数据（如没戴手表）
            // 时退回站立总分钟/60 的近似值，口径不同但聊胜于无。
            standHours: standHoursValue ?? Int(standMinutes / 60),
            todayWorkouts: workoutInfo.today,
            isWorkoutActive: workoutInfo.isActive)
    }

    /// 今日站立达标小时数（appleStandHour 中 value == stood 的样本数，每样本代表 1 小时）。
    /// 无任何样本返回 nil，调用方再用 appleStandTime 兜底。
    private func standHoursToday(start: Date, end: Date) async -> Int? {
        guard let type = HKObjectType.categoryType(forIdentifier: .appleStandHour) else { return nil }
        let predicate = HKQuery.predicateForSamples(withStart: start, end: end)
        return await withCheckedContinuation { cont in
            let query = HKSampleQuery(sampleType: type, predicate: predicate,
                                      limit: HKObjectQueryNoLimit, sortDescriptors: nil) { _, samples, _ in
                guard let samples, !samples.isEmpty else {
                    cont.resume(returning: nil)
                    return
                }
                let stood = samples.compactMap { $0 as? HKCategorySample }
                    .filter { $0.value == HKCategoryValueAppleStandHour.stood.rawValue }
                    .count
                cont.resume(returning: stood)
            }
            store.execute(query)
        }
    }

    /// 今日锻炼列表 + isWorkoutActive 近似判断。
    /// HealthKit 无实时进行中 API：进行中的锻炼（手表/健身 app）结束并同步前
    /// 查不到，HKWorkout 永远带 endDate、不存在「无结束」的样本。所以近似口径：
    /// 最近 30 分钟内刚结束、或开始在近 2 小时内且结束时间已逼近现在
    /// （endDate >= 现在-30 分钟，含时钟偏差导致的 endDate 略超现在），都算「锻炼中/刚练完」。
    private func recentWorkouts(dayStart: Date, now: Date) async
        -> (today: [TodayWorkout], isActive: Bool) {
        // 查询窗口取「今日零点」与「2 小时前」中更早者，跨天夜练也能判 active
        let windowStart = min(dayStart, now.addingTimeInterval(-2 * 3600))
        let predicate = HKQuery.predicateForSamples(withStart: windowStart, end: now)
        let sort = NSSortDescriptor(key: HKSampleSortIdentifierStartDate, ascending: true)
        let workouts: [HKWorkout] = await withCheckedContinuation { cont in
            let query = HKSampleQuery(sampleType: HKObjectType.workoutType(),
                                      predicate: predicate, limit: 50,
                                      sortDescriptors: [sort]) { _, samples, _ in
                cont.resume(returning: (samples as? [HKWorkout]) ?? [])
            }
            store.execute(query)
        }

        let today = workouts
            .filter { $0.startDate >= dayStart }
            .map { workout in
                TodayWorkout(name: Self.activityName(workout.workoutActivityType),
                             durationMin: max(1, Int((workout.duration / 60).rounded())),
                             kcal: Int(energyKcal(of: workout).rounded()),
                             startDate: workout.startDate)
            }
        let isActive = workouts.contains { workout in
            let endedRecently = workout.endDate >= now.addingTimeInterval(-30 * 60)
            let startedRecently = workout.startDate >= now.addingTimeInterval(-2 * 3600)
                && workout.startDate <= now
            return endedRecently && (startedRecently || workout.endDate <= now)
        }
        return (today, isActive)
    }

    private func energyKcal(of workout: HKWorkout) -> Double {
        if let type = HKObjectType.quantityType(forIdentifier: .activeEnergyBurned),
           let sum = workout.statistics(for: type)?.sumQuantity() {
            return sum.doubleValue(for: .kilocalorie())
        }
        return workout.totalEnergyBurned?.doubleValue(for: .kilocalorie()) ?? 0
    }

    /// HKWorkoutActivityType -> 中文名（常见项，其余归「锻炼」）
    static func activityName(_ type: HKWorkoutActivityType) -> String {
        switch type {
        case .traditionalStrengthTraining: return "力量训练"
        case .functionalStrengthTraining: return "功能性力量"
        case .running: return "跑步"
        case .walking: return "步行"
        case .cycling: return "骑行"
        case .swimming: return "游泳"
        case .yoga: return "瑜伽"
        case .highIntensityIntervalTraining: return "高强度间歇"
        case .coreTraining: return "核心训练"
        case .flexibility: return "拉伸灵活性"
        case .crossTraining: return "交叉训练"
        case .elliptical: return "椭圆机"
        case .rowing: return "划船"
        case .stairClimbing, .stairs: return "爬楼"
        case .jumpRope: return "跳绳"
        case .pilates: return "普拉提"
        case .mixedCardio: return "混合有氧"
        case .other: return "其他锻炼"
        default: return "锻炼"
        }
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

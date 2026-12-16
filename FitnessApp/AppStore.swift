import Foundation
import Combine

@MainActor
final class AppStore: ObservableObject {
    @Published var profile = Profile() { didSet { save() } }
    @Published var meals: [MealEntry] = [] { didSet { save() } }
    @Published var weights: [WeightEntry] = [] { didSet { save() } }
    @Published var foods: [FoodItem] = DefaultFoods.items { didSet { save() } }
    @Published var plan: [PlanDay] = DefaultPlans.plan(for: .pushPullLegs) { didSet { save() } }
    /// 已完成动作 key："yyyy-MM-dd|exerciseUUID"
    @Published var doneExercises: Set<String> = [] { didSet { save() } }
    @Published var waterMlToday: Int = 0 { didSet { save() } }
    @Published var customization = AppCustomization() { didSet { save(); syncUIKeys() } }
    /// 底部选项栏状态（滚动收起 / 键盘弹出隐藏），不持久化
    @Published var tabBarMinimized = false
    @Published var keyboardUp = false
    /// 运动模式：训练计时器进行中自动开；也可手动开关。
    /// 小人运动动作（跑步/举哑铃等）只在此模式或检测到苹果健身锻炼时显示。
    @Published var workoutModeOn = false
    /// 手动开启的运动模式（与计时器自动开启区分，关计时器不误关手动）
    @Published var manualSportMode = false

    private let key = "fitnessapp.store.v1"
    private var loading = false

    init() { load() }

    private struct Snapshot: Codable {
        var profile: Profile
        var meals: [MealEntry]
        var weights: [WeightEntry]
        var foods: [FoodItem]
        var plan: [PlanDay]
        var doneExercises: Set<String>
        var waterMlToday: Int
        var waterDate: Date
        var customization: AppCustomization?
    }

    private func load() {
        loading = true
        defer { loading = false }
        guard let data = UserDefaults.standard.data(forKey: key),
              let snap = try? JSONDecoder().decode(Snapshot.self, from: data) else { return }
        profile = snap.profile
        meals = snap.meals
        weights = snap.weights
        foods = snap.foods
        plan = snap.plan
        doneExercises = snap.doneExercises
        waterMlToday = Calendar.current.isDateInToday(snap.waterDate) ? snap.waterMlToday : 0
        if let c = snap.customization { customization = c }
        syncUIKeys()
    }

    /// 主题/玻璃透明度同步到 UserDefaults，供设计系统静态调色板实时读取
    private func syncUIKeys() {
        UserDefaults.standard.set(customization.theme, forKey: "ui.theme")
        UserDefaults.standard.set(customization.glassEnabled, forKey: "ui.glassEnabled")
        UserDefaults.standard.set(customization.glassOpacity, forKey: "ui.glassOpacity")
    }

    private func save() {
        guard !loading else { return }
        let snap = Snapshot(profile: profile, meals: meals, weights: weights,
                            foods: foods, plan: plan, doneExercises: doneExercises,
                            waterMlToday: waterMlToday, waterDate: Date(),
                            customization: customization)
        if let data = try? JSONEncoder().encode(snap) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }

    // MARK: 饮食
    func meals(on date: Date) -> [MealEntry] {
        meals.filter { Calendar.current.isDate($0.date, inSameDayAs: date) }
            .sorted { $0.date < $1.date }
    }

    func totals(on date: Date) -> (kcal: Int, protein: Double, carbs: Double, fat: Double) {
        let list = meals(on: date)
        return (list.reduce(0) { $0 + $1.kcal },
                list.reduce(0) { $0 + $1.proteinG },
                list.reduce(0) { $0 + $1.carbsG },
                list.reduce(0) { $0 + $1.fatG })
    }

    func addMeal(_ meal: MealEntry) { meals.append(meal) }
    func deleteMeal(id: UUID) { meals.removeAll { $0.id == id } }
    func markSynced(id: UUID) {
        if let idx = meals.firstIndex(where: { $0.id == id }) {
            meals[idx].syncedToHealth = true
        }
    }

    // MARK: 体重
    var latestWeightKg: Double {
        weights.sorted { $0.date < $1.date }.last?.kg ?? profile.startKg
    }
    func addWeight(kg: Double, bodyFat: Double?) {
        weights.append(WeightEntry(date: Date(), kg: kg, bodyFatPercent: bodyFat))
        // 当前体重同步到档案，目标公式随之更新
        profile.startKg = kg
    }
    func deleteWeight(id: UUID) { weights.removeAll { $0.id == id } }

    // MARK: 训练
    func applySplit(_ split: TrainingSplit) {
        profile.split = split
        plan = DefaultPlans.plan(for: split)
    }
    func doneKey(exerciseId: UUID, date: Date = Date()) -> String {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        return "\(f.string(from: date))|\(exerciseId.uuidString)"
    }
    func isDone(_ exercise: Exercise) -> Bool { doneExercises.contains(doneKey(exerciseId: exercise.id)) }
    func toggleDone(_ exercise: Exercise) {
        let k = doneKey(exerciseId: exercise.id)
        if doneExercises.contains(k) { doneExercises.remove(k) } else { doneExercises.insert(k) }
    }
    func updateExercise(dayId: UUID, exercise: Exercise) {
        guard let d = plan.firstIndex(where: { $0.id == dayId }),
              let e = plan[d].exercises.firstIndex(where: { $0.id == exercise.id }) else { return }
        plan[d].exercises[e] = exercise
    }
    func deleteExercise(dayId: UUID, exerciseId: UUID) {
        guard let d = plan.firstIndex(where: { $0.id == dayId }) else { return }
        plan[d].exercises.removeAll { $0.id == exerciseId }
    }
    func addExercise(dayId: UUID, exercise: Exercise) {
        guard let d = plan.firstIndex(where: { $0.id == dayId }) else { return }
        plan[d].exercises.append(exercise)
    }

    /// 教练整周计划写入日程：按周一=0…周日=6 覆盖对应日期的标题与动作
    func applyWeekPlan(_ days: [(index: Int, title: String, exercises: [Exercise])]) {
        for d in days where plan.indices.contains(d.index) {
            plan[d.index].title = d.title
            plan[d.index].exercises = d.exercises
        }
    }
    /// 教练调整某日某个动作的组数/次数（按名匹配，找不到返回 false）
    @discardableResult
    func adjustExercise(dayIndex: Int, name: String, sets: Int?, reps: Int?) -> Bool {
        guard plan.indices.contains(dayIndex),
              let e = plan[dayIndex].exercises.firstIndex(where: {
                  $0.name == name || $0.name.contains(name) || name.contains($0.name)
              }) else { return false }
        if let sets { plan[dayIndex].exercises[e].sets = max(1, sets) }
        if let reps { plan[dayIndex].exercises[e].reps = max(1, reps) }
        return true
    }
    /// 整周日程文本摘要（供教练读取后再调整）
    var weekScheduleSummary: String {
        plan.enumerated().map { idx, day in
            let ex = day.exercises.isEmpty ? "休息"
                : day.exercises.map { "\($0.name)\($0.sets)x\($0.reps)" }.joined(separator: "、")
            return "\(day.weekday)(dayIndex=\(idx))·\(day.title)：\(ex)"
        }.joined(separator: "\n")
    }

    /// 今天是计划里的第几天（周一=0）
    var todayPlanIndex: Int {
        let weekday = Calendar.current.component(.weekday, from: Date()) // 1=周日
        return (weekday + 5) % 7
    }
}

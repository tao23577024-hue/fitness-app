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
    }

    private func save() {
        guard !loading else { return }
        let snap = Snapshot(profile: profile, meals: meals, weights: weights,
                            foods: foods, plan: plan, doneExercises: doneExercises,
                            waterMlToday: waterMlToday, waterDate: Date())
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

    /// 今天是计划里的第几天（周一=0）
    var todayPlanIndex: Int {
        let weekday = Calendar.current.component(.weekday, from: Date()) // 1=周日
        return (weekday + 5) % 7
    }
}

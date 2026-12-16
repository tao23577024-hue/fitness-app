import SwiftUI

struct TodayView: View {
    @EnvironmentObject var store: AppStore
    @EnvironmentObject var health: HealthKitManager
    @EnvironmentObject var ai: AIService
    @State private var showAddMeal = false
    @State private var advice = ""
    @State private var loadingAdvice = false

    private var totals: (kcal: Int, protein: Double, carbs: Double, fat: Double) {
        store.totals(on: Date())
    }
    private var remain: Int { store.profile.calorieTarget - totals.kcal }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    // 预算环
                    HStack(spacing: 20) {
                        ZStack {
                            Circle().stroke(.secondary.opacity(0.2), lineWidth: 14)
                            Circle()
                                .trim(from: 0, to: min(1, Double(totals.kcal) / Double(max(1, store.profile.calorieTarget))))
                                .stroke(remain >= 0 ? store.profile.accent.color : Color.red,
                                        style: StrokeStyle(lineWidth: 14, lineCap: .round))
                                .rotationEffect(.degrees(-90))
                            VStack {
                                Text("\(abs(remain))").font(.title.bold())
                                Text(remain >= 0 ? "剩余千卡" : "超出千卡")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                        }.frame(width: 130, height: 130)
                        VStack(alignment: .leading, spacing: 8) {
                            Text("\(store.profile.goal.rawValue) · 预算 \(store.profile.calorieTarget) 千卡")
                                .font(.headline)
                            Text("已吃 \(totals.kcal) 千卡").foregroundStyle(.secondary)
                            Text("当前 \(store.profile.displayWeight(store.latestWeightKg)) → 目标 \(store.profile.displayWeight(store.profile.targetKg))")
                                .foregroundStyle(.secondary)
                        }
                    }.glassCard()

                    VStack(alignment: .leading, spacing: 12) {
                        MacroBar(title: "蛋白质", value: totals.protein,
                                 target: Double(store.profile.proteinTargetG), color: .green)
                        MacroBar(title: "碳水", value: totals.carbs,
                                 target: Double(store.profile.carbsTargetG), color: .orange)
                        MacroBar(title: "脂肪", value: totals.fat,
                                 target: Double(store.profile.fatTargetG), color: .purple)
                    }.glassCard()

                    // 喝水
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("喝水 \(store.waterMlToday) / \(store.profile.waterGoalMl) ml").font(.headline)
                            ProgressView(value: min(1, Double(store.waterMlToday) / Double(max(1, store.profile.waterGoalMl))))
                                .tint(.blue)
                        }
                        Spacer()
                        Button("−250") { store.waterMlToday = max(0, store.waterMlToday - 250) }
                            .buttonStyle(.bordered)
                        Button("+250") { store.waterMlToday += 250 }
                            .buttonStyle(.borderedProminent)
                    }.glassCard()

                    // AI 每日建议
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Label(ai.isConfigured ? "AI 今日建议" : "今日建议（本地规则）",
                                  systemImage: "sparkles").font(.headline)
                            Spacer()
                            Button(loadingAdvice ? "生成中…" : "刷新") { Task { await loadAdvice() } }
                                .disabled(loadingAdvice)
                        }
                        Text(advice.isEmpty ? "点刷新生成建议；未配置 AI 接口时用本地规则，不联网。" : advice)
                            .foregroundStyle(.secondary)
                    }.glassCard()

                    // 健康数据
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Label("苹果健康", systemImage: "heart.fill").font(.headline)
                            Spacer()
                            if !health.authorized {
                                Button("授权同步") { Task { await health.requestAuthorization() } }
                            } else {
                                Button("刷新") { Task { await health.refresh() } }
                            }
                        }
                        if health.authorized {
                            Text("步数 \(health.snapshot.steps) / \(store.profile.stepGoal) · 活动消耗 \(health.snapshot.activeKcal) 千卡")
                            Text("静息心率 \(health.snapshot.restingHeartRate) 次/分 · 睡眠 \(String(format: "%.1f", health.snapshot.sleepHours)) 小时")
                                .foregroundStyle(.secondary)
                        } else {
                            Text("授权后读取步数/活动/心率/睡眠，并把饮食与体重写回苹果健康。\(health.statusMessage)")
                                .foregroundStyle(.secondary).font(.subheadline)
                        }
                    }.glassCard()

                    // 今日餐食
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text("今日餐食").font(.headline)
                            Spacer()
                            Button { showAddMeal = true } label: {
                                Label("记一餐", systemImage: "plus.circle.fill")
                            }
                        }
                        let meals = store.meals(on: Date())
                        if meals.isEmpty {
                            Text("还没记录，点「记一餐」开始：手动、食物库、文字或拍照估算都可以。")
                                .foregroundStyle(.secondary)
                        }
                        ForEach(meals) { meal in
                            HStack(spacing: 12) {
                                if let data = meal.photoData, let img = UIImage(data: data) {
                                    Image(uiImage: img).resizable().scaledToFill()
                                        .frame(width: 52, height: 52)
                                        .clipShape(RoundedRectangle(cornerRadius: 12))
                                }
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("\(meal.type.rawValue) · \(meal.name)").font(.subheadline.bold())
                                    Text("蛋白 \(Int(meal.proteinG.rounded()))g · 碳水 \(Int(meal.carbsG.rounded()))g · 脂肪 \(Int(meal.fatG.rounded()))g")
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Text("\(meal.kcal) 千卡").font(.subheadline)
                                Button(role: .destructive) { store.deleteMeal(id: meal.id) } label: {
                                    Image(systemName: "trash")
                                }
                            }
                            if meal.id != meals.last?.id { Divider() }
                        }
                    }.glassCard()
                }.padding()
            }
            .appBackground(accent: store.profile.accent.color)
            .navigationTitle("今日")
            .sheet(isPresented: $showAddMeal) { AddMealView() }
            .task { if advice.isEmpty { await loadAdvice() } }
        }
    }

    private func loadAdvice() async {
        loadingAdvice = true
        advice = await ai.dailyAdvice(profile: store.profile, eatenKcal: totals.kcal,
                                      proteinG: totals.protein, waterMl: store.waterMlToday,
                                      steps: health.snapshot.steps)
        loadingAdvice = false
    }
}

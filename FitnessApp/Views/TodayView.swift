import SwiftUI

struct TodayView: View {
    @Binding var selectedTab: Int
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

    private var greetingEyebrow: String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "M月d日 EEEE"
        return f.string(from: Date())
    }
    private var greetingTitle: String {
        switch Calendar.current.component(.hour, from: Date()) {
        case 5..<11: return "早上好，\n今天也要燃。"
        case 11..<14: return "中午好，\n吃好再练。"
        case 14..<18: return "下午好，\n状态正热。"
        case 18..<23: return "晚上好，\n收个好尾。"
        default: return "夜深了，\n早点休息。"
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    PageHeader(eyebrow: greetingEyebrow,
                               title: greetingTitle,
                               subtitle: "\(store.profile.goal.rawValue)进行中 · 当前 \(store.profile.displayWeight(store.latestWeightKg))，目标 \(store.profile.displayWeight(store.profile.targetKg))",
                               accent: store.profile.accent.color)
                        .appearIn(0)

                    // Hero：剩余热量大数字 + 进度环
                    HStack(spacing: 22) {
                        ZStack {
                            ProgressRing(progress: Double(totals.kcal) / Double(max(1, store.profile.calorieTarget)),
                                         color: remain >= 0 ? store.profile.accent.color : Color.red)
                            VStack(spacing: 2) {
                                Text("\(abs(remain))")
                                    .font(.system(size: 40, weight: .bold, design: .rounded))
                                    .kerning(-1).monospacedDigit()
                                Text(remain >= 0 ? "剩余千卡" : "超出千卡")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                        }.frame(width: 150, height: 150)
                        VStack(alignment: .leading, spacing: 14) {
                            StatTile(value: "\(store.profile.calorieTarget)", label: "今日预算（千卡）")
                            StatTile(value: "\(totals.kcal)", label: "已摄入（千卡）")
                            StatTile(value: "\(max(0, store.profile.proteinTargetG - Int(totals.protein)))g",
                                     label: "蛋白质还差", accent: store.profile.accent.color)
                        }
                    }.glassCard(cornerRadius: 32, padding: 22).appearIn(1)

                    // AI 教练入口
                    Button { selectedTab = 1 } label: {
                        HStack(spacing: 14) {
                            CoachAvatarView(size: 52)
                            VStack(alignment: .leading, spacing: 3) {
                                Text("问问瑞安教练").font(.headline).foregroundStyle(.primary)
                                Text("吃什么、练什么，或者让我帮你记一餐")
                                    .font(.subheadline).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.subheadline.bold()).foregroundStyle(.secondary)
                        }
                    }.buttonStyle(.plain)
                    .glassCard(cornerRadius: 28, padding: 18).appearIn(2)

                    VStack(alignment: .leading, spacing: 12) {
                        MacroBar(title: "蛋白质", value: totals.protein,
                                 target: Double(store.profile.proteinTargetG), color: .green)
                        MacroBar(title: "碳水", value: totals.carbs,
                                 target: Double(store.profile.carbsTargetG), color: .orange)
                        MacroBar(title: "脂肪", value: totals.fat,
                                 target: Double(store.profile.fatTargetG), color: .purple)
                    }.glassCard().appearIn(3)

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
                    }.glassCard().appearIn(4)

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
                    }.glassCard().appearIn(5)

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
                    }.glassCard().appearIn(6)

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
                    }.glassCard().appearIn(7)
                }.padding(.horizontal, 20).padding(.bottom, 24)
            }
            .appBackground(accent: store.profile.accent.color)
            .navigationTitle("今日")
            .navigationBarTitleDisplayMode(.inline)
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

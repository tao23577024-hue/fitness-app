import SwiftUI

struct TodayView: View {
    @Binding var selectedTab: Int
    @EnvironmentObject var store: AppStore
    @EnvironmentObject var health: HealthKitManager
    @EnvironmentObject var ai: AIService
    @State private var showAddMeal = false
    @State private var showTimer = false
    @State private var openTile: TileKind? = nil

    /// Loopr 式数据瓷砖种类，点开进对应详情
    enum TileKind: String, Identifiable {
        case calories, protein, steps, sleep, recovery, weight
        var id: String { rawValue }
    }
    @State private var advice = ""
    @State private var loadingAdvice = false

    private var totals: (kcal: Int, protein: Double, carbs: Double, fat: Double) {
        store.totals(on: Date())
    }
    private var remain: Int { store.profile.calorieTarget - totals.kcal }

    /// 近 7 天（含今天）真实记录趋势，无记录日为 0，不编造
    private func last7(_ pick: ((kcal: Int, protein: Double, carbs: Double, fat: Double)) -> Double) -> [Double] {
        (0..<7).reversed().map { back in
            let day = Calendar.current.date(byAdding: .day, value: -back, to: Date()) ?? Date()
            return pick(store.totals(on: day))
        }
    }
    private var weightSpark: [Double] {
        store.weights.sorted { $0.date < $1.date }.suffix(14).map { $0.kg }
    }
    /// 恢复分（估算）：睡眠 50 + 静息心率 30 + 活动 20；无健康数据返回 nil
    private var recoveryScore: Int? {
        let h = health.snapshot
        guard health.authorized, h.sleepHours > 0 || h.restingHeartRate > 0 else { return nil }
        var score = min(h.sleepHours / 8, 1) * 50
        if h.restingHeartRate > 0 {
            score += max(0, min(1, (85 - Double(h.restingHeartRate)) / 35)) * 30
        } else { score += 15 }
        score += min(Double(h.steps) / Double(max(1, store.profile.stepGoal)), 1) * 20
        return Int(score.rounded())
    }
    private func status(ratio: Double, good: Double = 0.85, warn: Double = 0.5) -> TileStatus {
        ratio >= good ? .good : (ratio >= warn ? .warn : .bad)
    }

    private var greetingEyebrow: String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "M月d日 EEEE"
        return f.string(from: Date())
    }
    private var greetingTitle: String {
        switch Calendar.current.component(.hour, from: Date()) {
        case 5..<11: return "早上好，今天也要燃。"
        case 11..<14: return "中午好，吃好再练。"
        case 14..<18: return "下午好，状态正热。"
        case 18..<23: return "晚上好，收个好尾。"
        default: return "夜深了，早点休息。"
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: DS.Space.section) {
                    PageHeader(eyebrow: greetingEyebrow,
                               title: "今日",
                               subtitle: "\(greetingTitle) \(store.profile.goal.rawValue)进行中 · 当前 \(store.profile.displayWeight(store.latestWeightKg))，目标 \(store.profile.displayWeight(store.profile.targetKg))",
                               accent: store.profile.accent.color)
                        .appearIn(0)

                    // 定制化卡片：顺序/显隐/尺寸在设置里调，本地持久化
                    ForEach(visibleCardKeys, id: \.self) { key in
                        cardView(key)
                    }
                }.padding(.horizontal, DS.Space.pageH).padding(.bottom, DS.Space.xxl)
            }
            .appBackground(accent: store.profile.accent.color)
            .navigationTitle("今日")
            .navigationBarTitleDisplayMode(.inline)
            .sheet(isPresented: $showAddMeal) { AddMealView() }
            .sheet(isPresented: $showTimer) { WorkoutTimerView(dayIndex: store.todayPlanIndex) }
            .sheet(item: $openTile) { kind in tileDetail(kind) }
            .task { if advice.isEmpty { await loadAdvice() } }
        }
    }



    /// 今日页卡片 key -> 中文名（设置里排序/显隐用）
    static let cardNames: [(key: String, name: String)] = [
        ("buddy", "拟人小人"), ("workout", "今日训练"), ("calories", "热量与宏量"), ("tiles", "数据瓷砖"),
        ("coach", "AI 教练入口"), ("water", "喝水"), ("advice", "AI 每日建议"),
        ("health", "苹果健康"), ("meals", "今日餐食")
    ]
    private var visibleCardKeys: [String] {
        let order = store.customization.cardOrder
        let known = Self.cardNames.map { $0.key }
        let merged = order.filter { known.contains($0) } + known.filter { !order.contains($0) }
        return merged.filter { !store.customization.hiddenCards.contains($0) }
    }

    @ViewBuilder
    private func cardView(_ key: String) -> some View {
        switch key {
        case "buddy":
                    // 拟人小人：体型随体重阶段变化，想法气泡 + 随机动作
                    AvatarBuddyCard().appearIn(1)
        case "workout":
                    // GYM Paper 式墨卡：今日训练（视觉锚点）+ 青柠主按钮
                    if store.plan.indices.contains(store.todayPlanIndex) {
                        let day = store.plan[store.todayPlanIndex]
                        let totalSets = day.exercises.reduce(0) { $0 + $1.sets }
                        let doneCount = day.exercises.filter { store.isDone($0) }.count
                        VStack(alignment: .leading, spacing: 16) {
                            HStack {
                                Text("今日训练").font(.subheadline)
                                    .foregroundStyle(Color.white.opacity(0.55))
                                Spacer()
                                Text(day.weekday).font(.subheadline)
                                    .foregroundStyle(Color.white.opacity(0.55))
                            }
                            Text(day.title)
                                .font(DS.TypeScale.cardTitle).kerning(-0.5)
                            HStack(alignment: .top, spacing: 18) {
                                StatTile(value: "\(day.exercises.count)", label: "动作", onInk: true)
                                StatTile(value: "\(totalSets)", label: "总组数", onInk: true)
                                StatTile(value: "\(doneCount)/\(day.exercises.count)", label: "已完成", onInk: true)
                            }
                            if !day.exercises.isEmpty {
                                HStack(spacing: 8) {
                                    ForEach(Array(day.exercises.prefix(3))) { ex in
                                        InkChip(title: ex.name)
                                    }
                                }
                            }
                            Button { selectedTab = 2 } label: {
                                HStack(spacing: 8) {
                                    Text(day.exercises.isEmpty ? "休息日，去看看计划" : "开始训练")
                                    Image(systemName: "play.fill").font(.subheadline)
                                }.frame(maxWidth: .infinity)
                            }.buttonStyle(PrimaryButtonStyle())
                            if !day.exercises.isEmpty {
                                Button { showTimer = true } label: {
                                    HStack(spacing: 8) {
                                        Image(systemName: "timer")
                                        Text("训练计时（动作/休息安排）")
                                    }.frame(maxWidth: .infinity)
                                }.buttonStyle(SecondaryButtonStyle())
                            }
                        }.inkCard().appearIn(1)
                    }
        case "calories":
                    // GYM Paper 式白卡：剩余热量大数字 + 宏量三列 + 记一餐
                    VStack(alignment: .leading, spacing: 16) {
                        HStack(alignment: .top) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(remain >= 0 ? "还剩" : "已超出")
                                    .font(.subheadline).foregroundStyle(.secondary)
                                HStack(alignment: .firstTextBaseline, spacing: 6) {
                                    Text("\(abs(remain))")
                                        .font(DS.TypeScale.heroNumber)
                                        .kerning(-1).monospacedDigit()
                                    Text("千卡").font(.subheadline).foregroundStyle(.secondary)
                                }
                            }
                            Spacer()
                            VStack(alignment: .trailing, spacing: 2) {
                                Text("已摄入 \(totals.kcal)")
                                    .font(.subheadline.weight(.medium)).monospacedDigit()
                                Text("预算 \(store.profile.calorieTarget)")
                                    .font(.subheadline).foregroundStyle(.secondary).monospacedDigit()
                            }
                        }
                        PaperBar(ratio: Double(totals.kcal) / Double(max(1, store.profile.calorieTarget)),
                                 color: remain >= 0 ? Color.primary : DS.Semantic.bad, height: 8)
                        HStack(alignment: .top, spacing: 18) {
                            MacroBar(title: "蛋白质", value: totals.protein,
                                     target: Double(store.profile.proteinTargetG), color: DS.Semantic.protein)
                            MacroBar(title: "碳水", value: totals.carbs,
                                     target: Double(store.profile.carbsTargetG), color: DS.Semantic.carbs)
                            MacroBar(title: "脂肪", value: totals.fat,
                                     target: Double(store.profile.fatTargetG), color: DS.Semantic.fat)
                        }
                        Button { showAddMeal = true } label: {
                            Text("记一餐").frame(maxWidth: .infinity)
                        }.buttonStyle(PrimaryButtonStyle())
                    }.glassCard(cornerRadius: DS.Radius.hero, padding: store.customization.cardPadding + 2).appearIn(1)
        case "tiles":
                    // Loopr 式数据瓷砖：状态色 + 小趋势，点开进详情
                    VStack(alignment: .leading, spacing: DS.Space.m) {
                        SectionTitle(title: "今日数据", systemImage: "square.grid.2x2.fill")
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: DS.Space.m),
                                                 count: store.customization.tileColumns),
                                  spacing: DS.Space.m) {
                            DataTile(title: "热量", systemImage: "flame.fill",
                                     value: remain >= 0 ? "剩 \(remain)" : "超 \(-remain)",
                                     subtitle: "已摄入 \(totals.kcal) / 预算 \(store.profile.calorieTarget) 千卡",
                                     color: DS.Semantic.calories,
                                     status: remain < 0 ? .bad
                                         : status(ratio: Double(totals.kcal) / Double(max(1, store.profile.calorieTarget)), good: 0.6, warn: 0.25),
                                     spark: last7 { Double($0.kcal) }, minHeight: store.customization.tileMinHeight) { openTile = .calories }
                            DataTile(title: "蛋白质", systemImage: "fish.fill",
                                     value: "\(Int(totals.protein.rounded()))g",
                                     subtitle: "目标 \(store.profile.proteinTargetG)g，还差 \(max(0, store.profile.proteinTargetG - Int(totals.protein)))g",
                                     color: DS.Semantic.protein,
                                     status: status(ratio: totals.protein / Double(max(1, store.profile.proteinTargetG))),
                                     spark: last7 { $0.protein }, minHeight: store.customization.tileMinHeight) { openTile = .protein }
                            DataTile(title: "步数", systemImage: "figure.walk",
                                     value: health.authorized ? "\(health.snapshot.steps)" : "--",
                                     subtitle: health.authorized
                                         ? "目标 \(store.profile.stepGoal) 步 · 活动消耗 \(health.snapshot.activeKcal) 千卡"
                                         : "授权苹果健康后显示",
                                     color: DS.Semantic.steps,
                                     status: health.authorized
                                         ? status(ratio: Double(health.snapshot.steps) / Double(max(1, store.profile.stepGoal)))
                                         : .neutral,
                                     progress: health.authorized
                                         ? Double(health.snapshot.steps) / Double(max(1, store.profile.stepGoal)) : nil,
                                     minHeight: store.customization.tileMinHeight) { openTile = .steps }
                            DataTile(title: "睡眠", systemImage: "moon.zzz.fill",
                                     value: health.authorized && health.snapshot.sleepHours > 0
                                         ? String(format: "%.1f 小时", health.snapshot.sleepHours) : "--",
                                     subtitle: health.authorized ? "目标 7.5 小时，规律比时长更重要" : "授权苹果健康后显示",
                                     color: DS.Semantic.sleep,
                                     status: health.snapshot.sleepHours >= 7 ? .good
                                         : (health.snapshot.sleepHours >= 6 ? .warn
                                            : (health.snapshot.sleepHours > 0 ? .bad : .neutral)),
                                     progress: health.snapshot.sleepHours > 0 ? health.snapshot.sleepHours / 7.5 : nil,
                                     minHeight: store.customization.tileMinHeight) { openTile = .sleep }
                            DataTile(title: "恢复", systemImage: "heart.fill",
                                     value: recoveryScore.map { "\($0) 分" } ?? "--",
                                     subtitle: recoveryScore == nil
                                         ? "授权苹果健康后按睡眠/心率/活动估算"
                                         : "估算 · 静息心率 \(health.snapshot.restingHeartRate) 次/分",
                                     color: DS.Semantic.recovery,
                                     status: recoveryScore.map { $0 >= 75 ? TileStatus.good : ($0 >= 55 ? .warn : .bad) } ?? .neutral,
                                     progress: recoveryScore.map { Double($0) / 100 },
                                     minHeight: store.customization.tileMinHeight) { openTile = .recovery }
                            DataTile(title: "体重", systemImage: "scalemass.fill",
                                     value: store.profile.displayWeight(store.latestWeightKg),
                                     subtitle: "目标 \(store.profile.displayWeight(store.profile.targetKg))，还差 \(store.profile.displayWeight(abs(store.latestWeightKg - store.profile.targetKg)))",
                                     color: DS.Semantic.weight,
                                     status: weightSpark.count >= 2 ? .good : .neutral,
                                     spark: weightSpark, minHeight: store.customization.tileMinHeight) { openTile = .weight }
                        }
                    }.appearIn(2)
        case "coach":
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
                    .glassCard(cornerRadius: 28, padding: store.customization.cardPadding).appearIn(2)
        case "water":
                    // 喝水
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("喝水 \(store.waterMlToday) / \(store.profile.waterGoalMl) ml").font(.headline)
                            ProgressView(value: min(1, Double(store.waterMlToday) / Double(max(1, store.profile.waterGoalMl))))
                                .tint(DS.Semantic.fat)
                        }
                        Spacer()
                        Button("−250") { store.waterMlToday = max(0, store.waterMlToday - 250) }
                            .buttonStyle(SecondaryButtonStyle())
                        Button("+250") { store.waterMlToday += 250 }
                            .buttonStyle(SecondaryButtonStyle())
                    }.glassCard(padding: store.customization.cardPadding).appearIn(4)
        case "advice":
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
                    }.glassCard(padding: store.customization.cardPadding).appearIn(5)
        case "health":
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
                    }.glassCard(padding: store.customization.cardPadding).appearIn(6)
        case "meals":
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
                    }.glassCard(padding: store.customization.cardPadding).appearIn(7)
        default:
            EmptyView()
        }
    }

    /// 瓷砖详情：大数字 + 趋势 + 说明 + 直达动作
    @ViewBuilder
    private func tileDetail(_ kind: TileKind) -> some View {
        let accent = store.profile.accent.color
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: DS.Space.section) {
                    switch kind {
                    case .calories:
                        PageHeader(eyebrow: "Calories", title: remain >= 0 ? "还剩 \(remain) 千卡" : "已超出 \(-remain) 千卡",
                                   subtitle: "已摄入 \(totals.kcal) / 预算 \(store.profile.calorieTarget) 千卡（近 7 天摄入趋势）",
                                   accent: DS.Semantic.calories)
                        Sparkline(values: last7 { Double($0.kcal) }, color: DS.Semantic.calories, height: 90)
                            .glassCard()
                        Text("预算按你的目标公式计算，可在设置里手动覆盖。剩得太多也别硬饿，蛋白先吃够。")
                            .foregroundStyle(.secondary)
                        Button("记一餐") { openTile = nil; showAddMeal = true }
                            .buttonStyle(PrimaryButtonStyle(accent: accent))
                    case .protein:
                        PageHeader(eyebrow: "Protein", title: "已吃 \(Int(totals.protein.rounded()))g 蛋白",
                                   subtitle: "目标 \(store.profile.proteinTargetG)g，还差 \(max(0, store.profile.proteinTargetG - Int(totals.protein)))g（近 7 天趋势）",
                                   accent: DS.Semantic.protein)
                        Sparkline(values: last7 { $0.protein }, color: DS.Semantic.protein, height: 90)
                            .glassCard()
                        MacroBar(title: "蛋白质", value: totals.protein,
                                 target: Double(store.profile.proteinTargetG), color: DS.Semantic.protein)
                            .glassCard()
                        Button("记一餐补蛋白") { openTile = nil; showAddMeal = true }
                            .buttonStyle(PrimaryButtonStyle(accent: accent))
                    case .steps:
                        PageHeader(eyebrow: "Steps", title: health.authorized ? "\(health.snapshot.steps) 步" : "还没授权",
                                   subtitle: "目标 \(store.profile.stepGoal) 步 · 活动消耗 \(health.snapshot.activeKcal) 千卡",
                                   accent: DS.Semantic.steps)
                        MacroBar(title: "步数进度", value: Double(health.snapshot.steps),
                                 target: Double(store.profile.stepGoal), unit: "步", color: DS.Semantic.steps)
                            .glassCard()
                        Text("步数来自苹果健康。饭后走 10 分钟，是最便宜的燃脂。")
                            .foregroundStyle(.secondary)
                        if health.authorized {
                            Button("刷新健康数据") { Task { await health.refresh() } }
                                .buttonStyle(PrimaryButtonStyle(accent: accent))
                        } else {
                            Button("授权苹果健康") { Task { await health.requestAuthorization() } }
                                .buttonStyle(PrimaryButtonStyle(accent: accent))
                        }
                    case .sleep:
                        PageHeader(eyebrow: "Sleep", title: health.snapshot.sleepHours > 0
                                       ? String(format: "睡了 %.1f 小时", health.snapshot.sleepHours) : "暂无睡眠数据",
                                   subtitle: "目标 7.5 小时 · 静息心率 \(health.snapshot.restingHeartRate) 次/分",
                                   accent: DS.Semantic.sleep)
                        MacroBar(title: "睡眠进度", value: health.snapshot.sleepHours,
                                 target: 7.5, unit: "小时", color: DS.Semantic.sleep)
                            .glassCard()
                        Text("睡眠不足会放大食欲、拖慢恢复。固定起床时间，比补觉更管用。")
                            .foregroundStyle(.secondary)
                        Button("问问瑞安教练") { openTile = nil; selectedTab = 1 }
                            .buttonStyle(PrimaryButtonStyle(accent: accent))
                    case .recovery:
                        PageHeader(eyebrow: "Recovery", title: recoveryScore.map { "恢复 \($0) 分" } ?? "暂无恢复数据",
                                   subtitle: "按睡眠（50）+ 静息心率（30）+ 活动（20）估算，仅供参考，不是医疗结论",
                                   accent: DS.Semantic.recovery)
                        VStack(alignment: .leading, spacing: DS.Space.m) {
                            StatTile(value: String(format: "%.1f 小时", health.snapshot.sleepHours), label: "睡眠")
                            StatTile(value: "\(health.snapshot.restingHeartRate) 次/分", label: "静息心率")
                            StatTile(value: "\(health.snapshot.steps) 步", label: "今日步数")
                        }.glassCard()
                        Text(recoveryScore.map { $0 >= 75 ? "状态不错，今天可以正常练，强度照计划走。"
                                                 : ($0 >= 55 ? "状态一般，训练降一档重量或少一组。" : "状态偏低，今天以散步拉伸为主，早点睡。") }
                             ?? "授权苹果健康后，这里会给出恢复估算。")
                            .foregroundStyle(.secondary)
                        Button("去看今日训练") { openTile = nil; selectedTab = 2 }
                            .buttonStyle(PrimaryButtonStyle(accent: accent))
                    case .weight:
                        PageHeader(eyebrow: "Weight", title: store.profile.displayWeight(store.latestWeightKg),
                                   subtitle: "目标 \(store.profile.displayWeight(store.profile.targetKg))，看周平均别盯单日波动",
                                   accent: DS.Semantic.weight)
                        Sparkline(values: weightSpark, color: DS.Semantic.weight, height: 90)
                            .glassCard()
                        if weightSpark.count < 2 {
                            Text("记录两次以上体重后，这里会画出趋势线。").foregroundStyle(.secondary)
                        }
                        Button("去记录体重") { openTile = nil; selectedTab = 4 }
                            .buttonStyle(PrimaryButtonStyle(accent: accent))
                    }
                }
                .padding(.horizontal, DS.Space.pageH).padding(.bottom, DS.Space.xxl)
            }
            .appBackground(accent: accent)
            .navigationTitle("详情")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { openTile = nil }
                }
            }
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

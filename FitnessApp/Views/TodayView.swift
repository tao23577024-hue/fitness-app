import SwiftUI

struct TodayView: View {
    @Binding var selectedTab: Int
    @EnvironmentObject var store: AppStore
    @EnvironmentObject var health: HealthKitManager
    @EnvironmentObject var ai: AIService
    @State private var showAddMeal = false
    @State private var showTimer = false
    @State private var openTile: TileKind? = nil
    /// 点 GO 弹窗确认
    @State private var showGoConfirm = false
    /// 确认后小人先播 19 跑道加速起步，随后整框向右跑出屏幕，再跳训练页待命
    @State private var buddyGoRunning = false
    @State private var buddyRunAway = false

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
            ZStack(alignment: .top) {
                // 背景为主题粉彩渐变（appBackground）；小人不再当全屏背景，
                // 限定在首页左上专属舞台区内完整显示
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        PageHeader(eyebrow: greetingEyebrow,
                                   title: "今日",
                                   subtitle: "\(greetingTitle) 当前 \(store.profile.displayWeight(store.latestWeightKg))，目标 \(store.profile.displayWeight(store.profile.targetKg))",
                                   accent: store.profile.accent.color)
                            .appearIn(0)

                        // 全宽小人框：灰白/夜间深灰圆角描边，22 支动画视频循环，
                        // 顶部城市天气 + 右上角铃铛，碎碎念云朵气泡叠加；
                        // 点小人换动作，大字 GO 在框下方热量卡上方
                        if !store.customization.hiddenCards.contains("buddy") {
                            AvatarBuddyBackdrop(goRunning: buddyGoRunning,
                                                runAway: buddyRunAway,
                                                isActive: selectedTab == 0)
                                .frame(maxWidth: .infinity)
                                .zIndex(5) // 跑出屏幕时压过 GO 与下方模块
                                .appearIn(1)
                        }
                        // 热量卡被隐藏时 GO 仍要在舞台下方出现
                        if !visibleCardKeys.contains("calories") {
                            goRow
                        }

                        // 液态玻璃模块三尺寸：一行一个大卡 / 一行两个中卡 /
                        // 一行三个小卡（数据瓷砖），顺序/显隐仍由设置驱动
                        ForEach(moduleRows, id: \.self) { row in
                            // 夸张大字 GO：今日热量卡正上方右侧
                            if row.contains("calories") {
                                goRow
                            }
                            if row.count == 2 {
                                HStack(alignment: .top, spacing: 14) {
                                    cardView(row[0]).frame(maxWidth: .infinity)
                                    cardView(row[1]).frame(maxWidth: .infinity)
                                }
                            } else {
                                cardView(row[0])
                            }
                        }
                    }
                    .padding(.horizontal, DS.Space.pageH)
                    .padding(.bottom, DS.Space.xxl)
                }
            }
            .appBackground(accent: store.profile.accent.color)
            .overlay(alignment: .topTrailing) { fitnessCircleButton }
            .navigationTitle("今日")
            .navigationBarTitleDisplayMode(.inline)
            .sheet(isPresented: $showAddMeal) { AddMealView() }
            .sheet(isPresented: $showTimer) { WorkoutTimerView(dayIndex: store.todayPlanIndex) }
            .sheet(item: $openTile) { kind in tileDetail(kind) }
            .alert("是否进入训练？", isPresented: $showGoConfirm) {
                Button("取消", role: .cancel) { }
                Button("进入训练") { confirmGo() }
            } message: {
                Text("小人会沿跑道跑进训练页待命陪你练，不会自动开始计时。")
            }
            .onChange(of: selectedTab) { _, tab in
                // 返回今日页：小人原路跑回舞台
                if tab == 0 && (buddyRunAway || buddyGoRunning) {
                    withAnimation(.spring(response: 0.85, dampingFraction: 0.8)) {
                        buddyRunAway = false
                        buddyGoRunning = false
                    }
                }
            }
            .task { if advice.isEmpty { await loadAdvice() } }
        }
    }

    /// 模块尺寸分级：中卡（coach/water/health）相邻两两成行，其余整行大卡
    private var moduleRows: [[String]] {
        let medium: Set<String> = ["coach", "water", "health"]
        var rows: [[String]] = []
        var pending: String? = nil
        for key in visibleCardKeys where key != "buddy" {
            if medium.contains(key) {
                if let p = pending { rows.append([p, key]); pending = nil }
                else { pending = key }
            } else {
                if let p = pending { rows.append([p]); pending = nil }
                rows.append([key])
            }
        }
        if let p = pending { rows.append([p]) }
        return rows
    }

    /// 夸张扁平大字 GO 行（右对齐，无按钮框）：点一下弹窗确认；
    /// 轻微上叠小人框右下角，框跑出时从 GO 上方掠过
    private var goRow: some View {
        HStack {
            Spacer()
            BigGoButton { showGoConfirm = true }
        }
        .padding(.top, -52)
        .padding(.bottom, -6)
        .zIndex(1)
        .appearIn(1)
    }

    /// 确认进入：小人切 19 跑道加速，整框向右加速跑出屏幕，
    /// 跑出后跳训练页待命（20 待命热身）。不开启 manualSportMode、
    /// 不自动开始计时——计时由用户在训练页手动开始。
    private func confirmGo() {
        guard !buddyGoRunning, !buddyRunAway else { return }
        // 第一段：切到 19 跑道加速，原地起步约 0.35 秒
        buddyGoRunning = true
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(350))
            // 第二段：整框向右加速跑出屏幕（easeIn 越跑越快）
            withAnimation(.easeIn(duration: 0.85)) {
                buddyRunAway = true
            }
            try? await Task.sleep(for: .milliseconds(900))
            selectedTab = 2
        }
    }

    /// 右上角圆形悬浮健身入口：点开训练板块，长按开计时器
    private var fitnessCircleButton: some View {
        Button { selectedTab = 2 } label: {
            ZStack {
                Circle().fill(DS.Palette.card)
                if let img = BuddyAssets.image("dumbbell") {
                    Image(uiImage: img).resizable().scaledToFill()
                        .frame(width: 54, height: 54)
                        .clipShape(Circle())
                } else {
                    Image(systemName: "dumbbell.fill")
                        .font(.title3.weight(.bold))
                        .foregroundStyle(.primary)
                }
            }
            .frame(width: 54, height: 54)
            .overlay(Circle().strokeBorder(DS.Palette.ink, lineWidth: 2.5))
            .overlay(alignment: .topTrailing) {
                Circle().fill(DS.Palette.accent).frame(width: 13, height: 13)
                    .overlay(Circle().strokeBorder(Color.white, lineWidth: 2))
                    .offset(x: 1, y: -1)
            }
            .shadow(color: DS.Palette.softShadow, radius: 14, y: 6)
        }
        .buttonStyle(.plain)
        .padding(.trailing, 16).padding(.top, 6)
        .contextMenu {
            Button { showTimer = true } label: { Label("训练计时", systemImage: "timer") }
            Button { selectedTab = 2 } label: { Label("今日训练", systemImage: "dumbbell.fill") }
        }
        .accessibilityLabel("健身入口，点开训练，长按计时器")
    }

    /// 今日页卡片 key -> 中文名（设置里排序/显隐用）
    static let cardNames: [(key: String, name: String)] = [
        ("buddy", "拟人小人"), ("workout", "今日训练"), ("calories", "热量与宏量"), ("tiles", "数据瓷砖"),
        ("rings", "活动圆环"),
        ("coach", "AI 教练入口"), ("water", "喝水"), ("advice", "AI 每日建议"),
        ("health", "苹果健康"), ("meals", "今日餐食")
    ]
    private var visibleCardKeys: [String] {
        let known = Self.cardNames.map { $0.key }
        var merged = store.customization.cardOrder.filter { known.contains($0) }
        // 新增卡片（如活动圆环）不在旧存档顺序里：插到它在 cardNames 中的前一张卡之后，
        // 而不是甩到页尾；用户之后在设置里拖动排序即以其顺序为准。
        for (index, key) in known.enumerated() where !merged.contains(key) {
            if index > 0, let prev = merged.firstIndex(of: known[index - 1]) {
                merged.insert(key, at: prev + 1)
            } else {
                merged.append(key)
            }
        }
        return merged.filter { !store.customization.hiddenCards.contains($0) }
    }

    @ViewBuilder
    private func cardView(_ key: String) -> some View {
        switch key {
        case "buddy":
                    EmptyView() // 小人在顶部全宽框，见 AvatarBuddyBackdrop
        case "workout":
                    // 粉彩紫卡：今日训练（视觉锚点）+ 黑胶囊主按钮
                    if store.plan.indices.contains(store.todayPlanIndex) {
                        let day = store.plan[store.todayPlanIndex]
                        let totalSets = day.exercises.reduce(0) { $0 + $1.sets }
                        let doneCount = day.exercises.filter { store.isDone($0) }.count
                        VStack(alignment: .leading, spacing: 14) {
                            HStack {
                                Text("今日训练")
                                    .font(.caption.weight(.bold)).foregroundStyle(DS.Palette.onInk)
                                    .padding(.horizontal, 12).padding(.vertical, 6)
                                    .background(Capsule().fill(DS.Palette.ink))
                                Spacer()
                                InkChip(title: day.weekday)
                            }
                            Text(day.title)
                                .font(DS.TypeScale.cardTitle).kerning(-0.5)
                            Text(day.exercises.isEmpty ? "今天休息，散散步也很好"
                                 : "\(day.exercises.count) 个动作 · \(totalSets) 组 · 已完成 \(doneCount)/\(day.exercises.count)")
                                .font(.subheadline).foregroundStyle(.secondary)
                            HStack(spacing: 10) {
                                Button { selectedTab = 2 } label: {
                                    HStack(spacing: 8) {
                                        Text(day.exercises.isEmpty ? "看计划" : "开始训练")
                                        Image(systemName: "play.fill").font(.subheadline)
                                    }.frame(maxWidth: .infinity)
                                }.buttonStyle(PrimaryButtonStyle())
                                if !day.exercises.isEmpty {
                                    Button { showTimer = true } label: {
                                        Image(systemName: "timer")
                                            .font(.headline.weight(.bold))
                                            .frame(width: 52, height: 52)
                                            .background(Circle().fill(Color.white.opacity(0.55)))
                                            .overlay(Circle().strokeBorder(
                                                Color.white.opacity(0.8), lineWidth: 1))
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityLabel("训练计时")
                                }
                            }
                        }.pastelCard(tint: DS.Palette.lavender,
                                     padding: store.customization.cardPadding + 2).appearIn(1)
                    }
        case "calories":
                    // 奶油粉彩卡：剩余热量大数字 + 进度环 + 宏量三列 + 近7天柱状图
                    VStack(alignment: .leading, spacing: 16) {
                        HStack(alignment: .center, spacing: 14) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(remain >= 0 ? "还剩" : "已超出")
                                    .font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                                HStack(alignment: .firstTextBaseline, spacing: 6) {
                                    Text("\(abs(remain))")
                                        .font(DS.TypeScale.heroNumber)
                                        .kerning(-1).monospacedDigit()
                                    Text("千卡").font(.subheadline).foregroundStyle(.secondary)
                                }
                                Text("已摄入 \(totals.kcal) / 预算 \(store.profile.calorieTarget)")
                                    .font(.subheadline).foregroundStyle(.secondary).monospacedDigit()
                            }
                            Spacer()
                            ZStack {
                                ProgressRing(
                                    progress: Double(totals.kcal)
                                        / Double(max(1, store.profile.calorieTarget)),
                                    color: remain >= 0 ? DS.Palette.peachDeep : DS.Semantic.bad,
                                    lineWidth: 11,
                                    trackColor: DS.Palette.track)
                                    .frame(width: 96, height: 96)
                                VStack(spacing: 0) {
                                    Text("\(Int((Double(totals.kcal) / Double(max(1, store.profile.calorieTarget)) * 100).rounded()))%")
                                        .font(.system(size: 20, weight: .heavy, design: .rounded))
                                        .monospacedDigit()
                                    Text("已摄入").font(.caption2).foregroundStyle(.secondary)
                                }
                            }
                        }
                        HStack(alignment: .top, spacing: 18) {
                            MacroBar(title: "蛋白质", value: totals.protein,
                                     target: Double(store.profile.proteinTargetG), color: DS.Semantic.protein)
                            MacroBar(title: "碳水", value: totals.carbs,
                                     target: Double(store.profile.carbsTargetG), color: DS.Semantic.carbs)
                            MacroBar(title: "脂肪", value: totals.fat,
                                     target: Double(store.profile.fatTargetG), color: DS.Semantic.fat)
                        }
                        Button { showAddMeal = true } label: {
                            HStack(spacing: 8) {
                                Image(systemName: "plus").font(.subheadline.weight(.bold))
                                Text("记一餐")
                            }.frame(maxWidth: .infinity)
                        }.buttonStyle(PrimaryButtonStyle())
                    }.pastelCard(tint: DS.Palette.cream,
                                 padding: store.customization.cardPadding + 2).appearIn(1)
        case "tiles":
                    // 小卡尺寸：一行三个液态玻璃数据小卡，点开详情
                    VStack(alignment: .leading, spacing: 12) {
                        SectionTitle(title: "今日数据", systemImage: "square.grid.2x2.fill",
                                     tint: DS.Palette.pink, iconColor: DS.Palette.pinkDeep)
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12),
                                                 count: 3), spacing: 12) {
                            smallTile(.calories, "热量", "flame.fill",
                                      remain >= 0 ? "剩\(remain)" : "超\(-remain)",
                                      DS.Semantic.calories)
                            smallTile(.protein, "蛋白", "fish.fill",
                                      "\(Int(totals.protein.rounded()))g",
                                      DS.Semantic.protein)
                            smallTile(.steps, "步数", "figure.walk",
                                      health.authorized ? "\(health.snapshot.steps)" : "--",
                                      DS.Semantic.steps)
                            smallTile(.sleep, "睡眠", "moon.zzz.fill",
                                      health.authorized && health.snapshot.sleepHours > 0
                                        ? String(format: "%.1fh", health.snapshot.sleepHours) : "--",
                                      DS.Semantic.sleep)
                            smallTile(.recovery, "恢复", "heart.fill",
                                      recoveryScore.map { "\($0)分" } ?? "--",
                                      DS.Semantic.recovery)
                            smallTile(.weight, "体重", "scalemass.fill",
                                      store.profile.displayWeight(store.latestWeightKg),
                                      DS.Semantic.weight)
                        }
                    }.appearIn(2)
        case "rings":
                    // 苹果健身活动圆环：活动能量 / 锻炼分钟 / 站立小时 + 今日锻炼记录
                    activityRingsCard.appearIn(2)
        case "coach":
                    // 中卡：AI 教练入口（与喝水/健康两两成行）
                    Button { selectedTab = 1 } label: {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                CoachAvatarView(size: 46)
                                    .overlay(Circle().strokeBorder(Color.white, lineWidth: 2.5))
                                    .shadow(color: DS.Palette.softShadow, radius: 10, y: 4)
                                Spacer()
                                Image(systemName: "arrow.up.right")
                                    .font(.caption.weight(.bold)).foregroundStyle(DS.Palette.onInk)
                                    .frame(width: 34, height: 34)
                                    .background(Circle().fill(DS.Palette.ink))
                            }
                            Text("问问\(store.customization.displayCoachName)教练")
                                .font(.system(size: 18, weight: .heavy, design: .rounded))
                                .foregroundStyle(.primary)
                            Text("吃什么、练什么，或帮你记一餐")
                                .font(.caption).foregroundStyle(.secondary)
                                .multilineTextAlignment(.leading)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }.buttonStyle(.plain)
                    .pastelCard(tint: DS.Palette.pink, padding: 18).appearIn(2)
        case "water":
                    // 中卡：喝水
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 6) {
                            Image(systemName: "drop.fill")
                                .foregroundStyle(DS.Palette.skyDeep)
                            Text("喝水").font(.headline)
                            Spacer()
                            Text("\(store.waterMlToday)/\(store.profile.waterGoalMl)ml")
                                .font(.caption).foregroundStyle(.secondary)
                                .monospacedDigit()
                        }
                        PaperBar(ratio: Double(store.waterMlToday)
                                    / Double(max(1, store.profile.waterGoalMl)),
                                 color: DS.Palette.skyDeep, height: 9,
                                 trackColor: Color.white.opacity(0.45))
                        HStack(spacing: 10) {
                            CircleIconButton(systemImage: "minus",
                                             background: Color.white.opacity(0.55),
                                             foreground: .primary, size: 40) {
                                store.waterMlToday = max(0, store.waterMlToday - 250)
                            }
                            .accessibilityLabel("少喝 250 毫升")
                            CircleIconButton(systemImage: "plus",
                                             background: DS.Palette.ink,
                                             foreground: .white, size: 40) {
                                store.waterMlToday += 250
                            }
                            .accessibilityLabel("喝水加 250 毫升")
                            Text("+250ml").font(.caption).foregroundStyle(.secondary)
                        }
                    }.pastelCard(tint: DS.Palette.sky, padding: 18).appearIn(4)
        case "advice":
                    // AI 每日建议
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            SectionTitle(title: ai.isConfigured ? "AI 今日建议" : "今日建议（本地规则）",
                                         systemImage: "sparkles",
                                         tint: DS.Palette.cream,
                                         iconColor: DS.Palette.creamDeep)
                            Spacer()
                            if loadingAdvice {
                                Text("生成中…").font(.subheadline).foregroundStyle(.secondary)
                            }
                            CircleIconButton(systemImage: "arrow.clockwise",
                                             background: DS.Palette.card,
                                             foreground: .primary,
                                             size: 40) { Task { await loadAdvice() } }
                                .disabled(loadingAdvice)
                                .accessibilityLabel("刷新建议")
                        }
                        Text(advice.isEmpty ? "点刷新生成建议；未配置 AI 接口时用本地规则，不联网。" : advice)
                            .foregroundStyle(.secondary)
                    }.pastelCard(tint: DS.Palette.peach,
                                 padding: store.customization.cardPadding).appearIn(5)
        case "health":
                    // 健康数据
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            SectionTitle(title: "苹果健康", systemImage: "heart.fill",
                                         tint: DS.Palette.mint,
                                         iconColor: DS.Palette.mintDeep)
                            Spacer()
                            if !health.authorized {
                                ChipButton(title: "授权同步", systemImage: "heart.fill",
                                           accent: DS.Palette.mint, selected: true) {
                                    Task { await health.requestAuthorization() }
                                }
                            } else {
                                CircleIconButton(systemImage: "arrow.clockwise",
                                                 background: DS.Palette.card,
                                                 foreground: .primary,
                                                 size: 40) { Task { await health.refresh() } }
                                    .accessibilityLabel("刷新健康数据")
                            }
                        }
                        if health.authorized {
                            Text("步数 \(health.snapshot.steps)/\(store.profile.stepGoal) · 消耗 \(health.snapshot.activeKcal) 千卡").font(.subheadline)
                            Text("静息心率 \(health.snapshot.restingHeartRate) · 睡眠 \(String(format: "%.1f", health.snapshot.sleepHours))h").font(.subheadline)
                                .foregroundStyle(.secondary)
                        } else {
                            Text("授权后读取步数/活动/心率/睡眠，并把饮食与体重写回苹果健康。\(health.statusMessage)")
                                .foregroundStyle(.secondary).font(.subheadline)
                        }
                    }.pastelCard(tint: DS.Palette.mint,
                                 padding: store.customization.cardPadding).appearIn(6)
        case "meals":
                    // 今日餐食
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            SectionTitle(title: "今日餐食", systemImage: "fork.knife",
                                         tint: DS.Palette.peach,
                                         iconColor: DS.Palette.peachDeep)
                            Spacer()
                            ChipButton(title: "记一餐", systemImage: "plus",
                                       accent: DS.Palette.peach, selected: true) {
                                showAddMeal = true
                            }
                        }
                        let meals = store.meals(on: Date())
                        if meals.isEmpty {
                            Text("还没记录，点「记一餐」开始：手动、食物库、文字或拍照估算都可以。")
                                .foregroundStyle(.secondary)
                        }
                        ForEach(Array(meals.enumerated()), id: \.element.id) { idx, meal in
                            HStack(spacing: 12) {
                                if let data = meal.photoData, let img = UIImage(data: data) {
                                    Image(uiImage: img).resizable().scaledToFill()
                                        .frame(width: 52, height: 52)
                                        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                                } else {
                                    Image(systemName: "fork.knife")
                                        .font(.headline.weight(.bold))
                                        .foregroundStyle(DS.Palette.pastelDeepCycle[idx % DS.Palette.pastelDeepCycle.count])
                                        .frame(width: 52, height: 52)
                                        .background(RoundedRectangle(cornerRadius: 18, style: .continuous)
                                            .fill(DS.Palette.pastelCycle[idx % DS.Palette.pastelCycle.count]))
                                }
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("\(meal.type.rawValue) · \(meal.name)")
                                        .font(.subheadline.weight(.bold))
                                    Text("蛋白 \(Int(meal.proteinG.rounded()))g · 碳水 \(Int(meal.carbsG.rounded()))g · 脂肪 \(Int(meal.fatG.rounded()))g")
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Text("\(meal.kcal) 千卡")
                                    .font(.caption.weight(.bold)).monospacedDigit()
                                    .padding(.horizontal, 10).padding(.vertical, 5)
                                    .background(Capsule().fill(DS.Palette.cream))
                                CircleIconButton(systemImage: "trash",
                                                 background: DS.Palette.fill,
                                                 foreground: DS.Semantic.bad,
                                                 size: 36) { store.deleteMeal(id: meal.id) }
                                    .accessibilityLabel("删除这餐")
                            }
                            if meal.id != meals.last?.id { Divider().opacity(0.5) }
                        }
                    }.glassCard(padding: store.customization.cardPadding).appearIn(7)
        default:
            EmptyView()
        }
    }


    /// 小卡（一行三个）：图标 + 大数字 + 标签，液态玻璃
    private func smallTile(_ kind: TileKind, _ title: String, _ icon: String,
                           _ value: String, _ color: Color) -> some View {
        Button { openTile = kind } label: {
            VStack(alignment: .leading, spacing: 7) {
                Image(systemName: icon)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(color)
                    .frame(width: 34, height: 34)
                    .background(Circle().fill(Color.white.opacity(0.5)))
                    .overlay(Circle().strokeBorder(Color.white.opacity(0.7), lineWidth: 1))
                Text(value)
                    .font(.system(size: 19, weight: .heavy, design: .rounded))
                    .kerning(-0.4).monospacedDigit()
                    .foregroundStyle(.primary)
                    .lineLimit(1).minimumScaleFactor(0.6)
                Text(title).font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .buttonStyle(.plain)
        .liquidGlassCard(tint: color.opacity(0.55), cornerRadius: 24, padding: 14)
        .accessibilityLabel("\(title) \(value)，点开详情")
    }

    // MARK: - 活动圆环卡片

    /// 活动三环粉彩配色：活动珊瑚粉 / 锻炼薄荷绿 / 站立天蓝
    private enum RingColor {
        static let move = Color(red: 1.00, green: 0.42, blue: 0.55)
        static let exercise = Color(red: 0.25, green: 0.85, blue: 0.55)
        static let stand = Color(red: 0.25, green: 0.70, blue: 1.00)
    }

    private var activityRingsCard: some View {
        let snap = health.snapshot
        return VStack(alignment: .leading, spacing: 14) {
            HStack {
                SectionTitle(title: "活动圆环", systemImage: "circle.circle.fill",
                             tint: DS.Palette.sky, iconColor: DS.Palette.skyDeep)
                Spacer()
                if health.authorized {
                    if snap.isWorkoutActive {
                        Label("锻炼中/刚练完", systemImage: "flame.fill")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 10).padding(.vertical, 5)
                            .background(Capsule().fill(RingColor.move))
                    }
                    CircleIconButton(systemImage: "arrow.clockwise",
                                     background: DS.Palette.card,
                                     foreground: .primary,
                                     size: 40) { Task { await health.refresh() } }
                        .accessibilityLabel("刷新活动圆环")
                }
            }

            if health.authorized {
                HStack(alignment: .center, spacing: 18) {
                    ZStack {
                        ProgressRing(progress: Double(snap.moveKcal) / Double(max(1, snap.moveGoalKcal)),
                                     color: RingColor.move, lineWidth: 13,
                                     trackColor: DS.Palette.track)
                            .frame(width: 132, height: 132)
                        ProgressRing(progress: Double(snap.exerciseMin) / Double(max(1, snap.exerciseGoalMin)),
                                     color: RingColor.exercise, lineWidth: 13,
                                     trackColor: DS.Palette.track)
                            .frame(width: 102, height: 102)
                        ProgressRing(progress: Double(snap.standH) / Double(max(1, snap.standGoalH)),
                                     color: RingColor.stand, lineWidth: 13,
                                     trackColor: DS.Palette.track)
                            .frame(width: 72, height: 72)
                    }
                    VStack(alignment: .leading, spacing: 12) {
                        ringRow(title: "活动能量", value: snap.moveKcal,
                                goal: snap.moveGoalKcal, unit: "千卡", color: RingColor.move)
                        ringRow(title: "锻炼分钟", value: snap.exerciseMin,
                                goal: snap.exerciseGoalMin, unit: "分钟", color: RingColor.exercise)
                        ringRow(title: "站立小时", value: snap.standH,
                                goal: snap.standGoalH, unit: "小时", color: RingColor.stand)
                    }
                    Spacer(minLength: 0)
                }

                Divider().opacity(0.5)
                if snap.todayWorkouts.isEmpty {
                    Text("今日暂无锻炼记录。用训练计时器练完会自动写入苹果健康，手表/健身 app 的锻炼也会出现在这里。")
                        .font(.subheadline).foregroundStyle(.secondary)
                } else {
                    ForEach(snap.todayWorkouts) { workout in
                        HStack(spacing: 10) {
                            Image(systemName: "figure.strengthtraining.traditional")
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(DS.Palette.mintDeep)
                                .frame(width: 38, height: 38)
                                .background(Circle().fill(DS.Palette.mint))
                            VStack(alignment: .leading, spacing: 1) {
                                Text(workout.name).font(.subheadline.weight(.semibold))
                                Text("\(timeText(workout.startDate)) 开始")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text("\(workout.durationMin) 分钟")
                                .font(.subheadline).monospacedDigit()
                            Text(workout.kcal > 0 ? "\(workout.kcal) 千卡" : "— 千卡")
                                .font(.subheadline).foregroundStyle(.secondary)
                                .monospacedDigit()
                        }
                    }
                }
            } else {
                HStack(alignment: .center, spacing: 18) {
                    ZStack {
                        ProgressRing(progress: 0, color: Color.secondary.opacity(0.4),
                                     lineWidth: 13, trackColor: Color.secondary.opacity(0.15))
                            .frame(width: 132, height: 132)
                        ProgressRing(progress: 0, color: Color.secondary.opacity(0.4),
                                     lineWidth: 13, trackColor: Color.secondary.opacity(0.15))
                            .frame(width: 102, height: 102)
                        ProgressRing(progress: 0, color: Color.secondary.opacity(0.4),
                                     lineWidth: 13, trackColor: Color.secondary.opacity(0.15))
                            .frame(width: 72, height: 72)
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        Text("授权苹果健康后，这里显示活动/锻炼/站立三环和今日锻炼记录。")
                            .font(.subheadline).foregroundStyle(.secondary)
                        Button("授权同步") { Task { await health.requestAuthorization() } }
                            .buttonStyle(PrimaryButtonStyle())
                    }
                    Spacer(minLength: 0)
                }
            }
        }
        .pastelCard(tint: DS.Palette.sky, padding: store.customization.cardPadding + 2)
    }

    private func ringRow(title: String, value: Int, goal: Int,
                         unit: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(title).font(.caption.weight(.bold)).foregroundStyle(color)
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text("\(value)")
                    .font(.system(size: 24, weight: .heavy, design: .rounded))
                    .monospacedDigit()
                Text("/ \(goal) \(unit)")
                    .font(.caption).foregroundStyle(.secondary).monospacedDigit()
            }
        }
    }

    private func timeText(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "HH:mm"
        return f.string(from: date)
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
                        VStack(alignment: .leading, spacing: 8) {
                            Text("近 7 天摄入（千卡）").font(.caption.weight(.bold))
                                .foregroundStyle(.secondary)
                            PastelBarChart(values: last7 { Double($0.kcal) },
                                           color: DS.Semantic.calories, height: 110)
                        }
                        .pastelCard(tint: DS.Palette.cream, padding: 18)
                        Text("预算按你的目标公式计算，可在设置里手动覆盖。剩得太多也别硬饿，蛋白先吃够。")
                            .foregroundStyle(.secondary)
                        Button("记一餐") { openTile = nil; showAddMeal = true }
                            .buttonStyle(PrimaryButtonStyle(accent: accent))
                    case .protein:
                        PageHeader(eyebrow: "Protein", title: "已吃 \(Int(totals.protein.rounded()))g 蛋白",
                                   subtitle: "目标 \(store.profile.proteinTargetG)g，还差 \(max(0, store.profile.proteinTargetG - Int(totals.protein)))g（近 7 天趋势）",
                                   accent: DS.Semantic.protein)
                        VStack(alignment: .leading, spacing: 8) {
                            Text("近 7 天蛋白（克）").font(.caption.weight(.bold))
                                .foregroundStyle(.secondary)
                            PastelBarChart(values: last7 { $0.protein },
                                           color: DS.Semantic.protein, height: 110)
                        }
                        .pastelCard(tint: DS.Palette.pink, padding: 18)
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
                            .pastelCard(tint: DS.Palette.mint, padding: 18)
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
                            .pastelCard(tint: DS.Palette.lavender, padding: 18)
                        Text("睡眠不足会放大食欲、拖慢恢复。固定起床时间，比补觉更管用。")
                            .foregroundStyle(.secondary)
                        Button("问问\(store.customization.displayCoachName)教练") { openTile = nil; selectedTab = 1 }
                            .buttonStyle(PrimaryButtonStyle(accent: accent))
                    case .recovery:
                        PageHeader(eyebrow: "Recovery", title: recoveryScore.map { "恢复 \($0) 分" } ?? "暂无恢复数据",
                                   subtitle: "按睡眠（50）+ 静息心率（30）+ 活动（20）估算，仅供参考，不是医疗结论",
                                   accent: DS.Semantic.recovery)
                        HStack(alignment: .top, spacing: 10) {
                            StatTile(value: String(format: "%.1f 小时", health.snapshot.sleepHours),
                                     label: "睡眠", accent: DS.Palette.lavenderDeep)
                                .padding(12)
                                .background(RoundedRectangle(cornerRadius: 20, style: .continuous)
                                    .fill(DS.Palette.lavender))
                            StatTile(value: "\(health.snapshot.restingHeartRate) 次/分",
                                     label: "静息心率", accent: DS.Palette.pinkDeep)
                                .padding(12)
                                .background(RoundedRectangle(cornerRadius: 20, style: .continuous)
                                    .fill(DS.Palette.pink))
                            StatTile(value: "\(health.snapshot.steps) 步",
                                     label: "今日步数", accent: DS.Palette.mintDeep)
                                .padding(12)
                                .background(RoundedRectangle(cornerRadius: 20, style: .continuous)
                                    .fill(DS.Palette.mint))
                        }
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
                            .pastelCard(tint: DS.Palette.lavender, padding: 18)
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

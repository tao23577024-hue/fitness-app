import SwiftUI
import UIKit
import AudioToolbox
import UserNotifications
import HealthKit

/// 训练计时器：安排（载入某天计划、可调组数/时长/次数模式/休息/轮数）
/// → 计时（阶段队列、墙钟 endDate、震动+音效+本地通知）→ 完成结算（自动勾选今日计划）。
/// 以 sheet 呈现：`WorkoutTimerView(dayIndex: store.todayPlanIndex)`，自带 NavigationStack 与关闭按钮。
struct WorkoutTimerView: View {
    /// 计划第几天，周一 = 0 … 周日 = 6
    var dayIndex: Int
    /// 手表点「开始」自动打开时为 true：载入计划后直接开练（TrainingView 传入）
    var autoStart: Bool = false

    @EnvironmentObject private var store: AppStore
    @EnvironmentObject private var health: HealthKitManager
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase

    // MARK: - 内部模型

    private enum Stage { case setup, running, finished }
    private enum Mode: String, Hashable { case timed = "计时", reps = "次数" }

    /// 安排阶段的一项动作（计划动作带 sourceId，结算时据此勾选；临时添加的为 nil）
    private struct Item: Identifiable {
        var id = UUID()
        var sourceId: UUID?
        var name: String
        var libraryId: String?
        var weightKg: Double = 0
        var sets: Int
        var reps: Int
        var seconds: Int
        var mode: Mode = .timed
    }

    /// 计时队列中的一个阶段（动作组或休息）
    private struct Phase: Identifiable {
        var id = UUID()
        var isRest: Bool
        var itemId: UUID
        var sourceId: UUID?
        var name: String
        var libraryId: String?
        var weightKg: Double = 0
        var setIndex: Int          // 第几组（休息时为刚完成的那组）
        var totalSets: Int
        var round: Int
        var totalRounds: Int
        var reps: Int
        var mode: Mode
        /// 实际倒计时秒数；次数模式为 0（手动点完成）
        var durationSec: Int
        /// 预估秒数（次数模式按 reps×3 估）
        var estimatedSec: Int
        var restLabel: String = "" // 组间休息 / 动作间休息
    }

    // MARK: - 状态

    @State private var stage: Stage = .setup
    @State private var items: [Item] = []
    @State private var loaded = false
    @State private var setRestSec = 60
    @State private var exerciseRestSec = 90
    @State private var rounds = 1
    @State private var showLibrary = false
    @State private var starting = false

    @State private var queue: [Phase] = []
    @State private var currentIndex = 0
    @State private var endDate: Date?
    @State private var pausedRemaining: TimeInterval?
    @State private var isPaused = false
    @State private var pauseStartedAt: Date?
    @State private var totalPaused: TimeInterval = 0
    @State private var startedAt: Date?
    @State private var finishedAt: Date?
    @State private var completedAll = false
    @State private var now = Date()
    @State private var lastTickSecond: Int?
    @State private var notificationDenied = false
    @State private var showEndConfirm = false
    @State private var showCloseConfirm = false
    /// 已处理的手表指令序号（去重：通知与待消费信号可能重复送达同一指令）
    @State private var lastRemoteSeq = 0
    @State private var didAutoStart = false

    @State private var completedSets = 0
    @State private var completedBySource: [UUID: Int] = [:]
    @State private var requiredBySource: [UUID: Int] = [:]
    @State private var fullyCompletedNames: [String] = []
    @State private var checkedNames: [String] = []
    @State private var didApplyChecks = false
    @State private var wasTodayAtFinish = false
    @State private var didSyncHealth = false
    @State private var healthSyncNote = ""

    private let tickTimer = Timer.publish(every: 0.2, on: .main, in: .common).autoconnect()
    private let notificationId = "workout-timer-phase"

    // MARK: - 派生数据

    private var planDay: PlanDay? {
        store.plan.indices.contains(dayIndex) ? store.plan[dayIndex] : nil
    }

    /// 小人胖瘦 0…1：优先最近体脂率，否则按 BMI 映射
    private var fatness: Double {
        if let bf = store.weights.sorted(by: { $0.date < $1.date }).last?.bodyFatPercent {
            return min(1, max(0, bf / 40))
        }
        let h = max(1.0, store.profile.heightCm / 100)
        let bmi = store.latestWeightKg / (h * h)
        return min(1, max(0, (bmi - 18) / 14))
    }

    private var totalWorkSets: Int { items.reduce(0) { $0 + $1.sets } * rounds }
    private var estimatedSec: Int { buildQueue().reduce(0) { $0 + $1.estimatedSec } }

    private var currentPhase: Phase? {
        queue.indices.contains(currentIndex) ? queue[currentIndex] : nil
    }
    private var nextPhase: Phase? {
        queue.indices.contains(currentIndex + 1) ? queue[currentIndex + 1] : nil
    }

    private var remaining: TimeInterval {
        if isPaused { return pausedRemaining ?? 0 }
        guard let endDate else { return 0 }
        return max(0, endDate.timeIntervalSince(now))
    }

    private var elapsedSec: Int {
        guard let startedAt else { return 0 }
        let endPoint = finishedAt ?? (isPaused ? (pauseStartedAt ?? now) : now)
        return max(0, Int(endPoint.timeIntervalSince(startedAt) - totalPaused))
    }

    // MARK: - Body

    var body: some View {
        NavigationStack {
            Group {
                switch stage {
                case .setup: setupView
                case .running: runningView
                case .finished: finishedView
                }
            }
            .appBackground(accent: store.profile.accent.color)
            .navigationTitle("训练计时")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button {
                        if stage == .running { showCloseConfirm = true }
                        else {
                            cancelNotification()
                            WorkoutLiveActivityManager.shared.end()
                            dismiss()
                        }
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.title3).foregroundStyle(.secondary)
                    }
                    .accessibilityLabel("关闭")
                }
            }
            .sheet(isPresented: $showLibrary) {
                ExerciseLibraryView(onPick: { picked in
                    items.append(Item(sourceId: nil, name: picked.nameZh, libraryId: picked.id,
                                      sets: 4, reps: 12, seconds: 36))
                })
            }
            .confirmationDialog("提前结束本次训练？已完成的组会保留结算。",
                                isPresented: $showEndConfirm, titleVisibility: .visible) {
                Button("结束并结算", role: .destructive) { finishWorkout(completedAll: false) }
                Button("继续训练", role: .cancel) {}
            }
            .confirmationDialog("训练还在进行中，要结束并关闭吗？",
                                isPresented: $showCloseConfirm, titleVisibility: .visible) {
                Button("结束并看结算") { finishWorkout(completedAll: false) }
                Button("结束并直接关闭", role: .destructive) {
                    applyDoneChecks()
                    endWorkoutModeAndSyncHealth(end: Date())
                    cancelNotification()
                    endExternalSync()
                    dismiss()
                }
                Button("继续训练", role: .cancel) {}
            }
            .interactiveDismissDisabled(stage == .running)
            .onAppear {
                if !loaded { loaded = true; reloadFromPlan() }
                now = Date()
                // 视图重现时若训练还在进行，恢复运动模式（与 onDisappear 配对）
                if stage == .running { store.workoutModeOn = true }
                // 手表点「开始」自动打开：计划载入后直接开练（无动作时停在安排页）
                if autoStart, !didAutoStart, stage == .setup, !items.isEmpty {
                    didAutoStart = true
                    requestPermissionAndStart()
                }
            }
            .onDisappear {
                // 兜底：无论以何种方式关闭，计时器的运动模式都不能悬着开
                // （手动运动模式 manualSportMode 独立，不受影响）
                store.workoutModeOn = false
                // 计时中被关闭（状态随视图销毁）：灵动岛与手表不能悬着「训练中」
                if stage == .running { endExternalSync() }
            }
            .onReceive(NotificationCenter.default
                .publisher(for: .fitnessRemoteTimerCommand)) { note in
                guard let action = note.userInfo?["action"] as? String,
                      let seq = note.userInfo?["seq"] as? Int,
                      seq > lastRemoteSeq else { return }
                lastRemoteSeq = seq
                WatchTimerSignal.markConsumed(seq: seq)
                handleRemoteTimer(action)
            }
            .onReceive(tickTimer) { date in
                now = date
                guard stage == .running, !isPaused,
                      let phase = currentPhase, phase.durationSec > 0,
                      let endDate else { return }
                let rem = endDate.timeIntervalSince(date)
                if rem <= 0 {
                    advanceOverdue()
                } else {
                    let sec = Int(ceil(rem))
                    if sec <= 3, sec != lastTickSecond {
                        lastTickSecond = sec
                        tickFeedback()
                    }
                }
            }
            .onChange(of: scenePhase) { _, phase in
                // 切后台回来：按墙钟 endDate 补齐已过期的阶段，时间不漂移
                if phase == .active {
                    now = Date()
                    if stage == .running, !isPaused { advanceOverdue() }
                }
            }
        }
    }

    // MARK: - 安排阶段

    private var setupView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                PageHeader(eyebrow: planDay.map { "\($0.weekday) · \($0.title)" } ?? "Workout Timer",
                           title: "训练计时",
                           subtitle: dayIndex == store.todayPlanIndex
                               ? "今天的计划已载入，调好节奏就开始；练完会自动勾选今日动作。"
                               : "已载入这一天的计划；不是今天练，结算时不会勾选今日动作。",
                           accent: store.profile.accent.color).appearIn(0)

                // 预计总时长（墨卡锚点）+ 小人
                HStack(alignment: .center, spacing: 14) {
                    VStack(alignment: .leading, spacing: 12) {
                        StatTile(value: durationText(estimatedSec), label: "预计总时长", onInk: true)
                        HStack(spacing: 14) {
                            StatTile(value: "\(items.count)", label: "动作", onInk: true)
                            StatTile(value: "\(totalWorkSets)", label: "总组数", onInk: true)
                            StatTile(value: "\(rounds)", label: "轮", onInk: true)
                        }
                    }
                    BuddyFigure(scene: .wave, fatness: fatness,
                                gender: store.profile.gender, height: 104)
                }
                .inkCard()
                .appearIn(1)

                // 全局节奏
                VStack(alignment: .leading, spacing: 14) {
                    SectionTitle(title: "节奏", systemImage: "metronome")
                    stepperRow(title: "组间休息", value: $setRestSec, range: 0...300, step: 15, unit: "秒")
                    stepperRow(title: "动作间休息", value: $exerciseRestSec, range: 0...600, step: 15, unit: "秒")
                    stepperRow(title: "整套循环轮数", value: $rounds, range: 1...5, step: 1, unit: "轮")
                    Text("轮数 > 1 即间歇循环：整套动作（含各自组数）重复多轮，轮间按动作间休息。")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                .glassCard()
                .appearIn(2)

                // 动作序列
                HStack {
                    SectionTitle(title: "动作序列", systemImage: "list.number")
                    Spacer()
                    Button("恢复计划动作") { reloadFromPlan() }
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(DS.Palette.limeDeep)
                }
                .appearIn(2)

                if items.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("这一天还没有动作（休息日？）").font(.headline)
                        Text("从动作库加几个，或者换一天再练。")
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                    .glassCard()
                }

                ForEach($items) { $item in
                    itemRow(item: $item)
                }

                Button { showLibrary = true } label: {
                    Label("从动作库添加", systemImage: "books.vertical.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(SecondaryButtonStyle())

                Button { requestPermissionAndStart() } label: {
                    Label(starting ? "准备中…" : "开始训练", systemImage: "play.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(items.isEmpty || starting)
                .opacity(items.isEmpty ? 0.5 : 1)

                Text("计时模式按每组秒数倒数；次数模式只显示次数，做完手动点「完成本组」（预估按每组 3 秒/次）。阶段切换会震动+响铃，切到后台会用本地通知提醒。")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            .padding(.horizontal, DS.Space.pageH)
            .padding(.bottom, 24)
        }
    }

    private func itemRow(item: Binding<Item>) -> some View {
        let value = item.wrappedValue
        let index = items.firstIndex(where: { $0.id == value.id }) ?? 0
        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Text("#\(index + 1)").font(.subheadline)
                    .foregroundStyle(.secondary).monospacedDigit()
                VStack(alignment: .leading, spacing: 2) {
                    Text(value.name)
                        .font(.system(size: 19, weight: .bold).italic())
                        .lineLimit(1)
                    Text(value.sourceId != nil ? "计划动作 · 练完自动勾选（仅当天）" : "临时添加 · 不勾选计划")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                iconButton("chevron.up", label: "上移", disabled: index == 0) {
                    items.swapAt(index, index - 1)
                }
                iconButton("chevron.down", label: "下移", disabled: index >= items.count - 1) {
                    items.swapAt(index, index + 1)
                }
                iconButton("trash", label: "删除", disabled: false) {
                    items.removeAll { $0.id == value.id }
                }
            }

            Picker("模式", selection: item.mode) {
                ForEach([Mode.timed, Mode.reps], id: \.self) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)

            stepperRow(title: "组数", value: item.sets, range: 1...12, step: 1, unit: "组")
            if value.mode == .timed {
                stepperRow(title: "每组时长", value: item.seconds, range: 5...3600, step: 5, unit: "秒")
                Text("参考：\(value.reps) 次/组\(value.weightKg > 0 ? " · \(store.profile.displayWeight(value.weightKg))" : "")")
                    .font(.caption).foregroundStyle(.secondary).monospacedDigit()
            } else {
                stepperRow(title: "每组次数", value: item.reps, range: 1...200, step: 1, unit: "次")
            }
        }
        .glassCard(cornerRadius: DS.Radius.tile, padding: 18)
    }

    private func iconButton(_ systemImage: String, label: String, disabled: Bool,
                            action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(disabled ? Color.secondary.opacity(0.35) : Color.secondary)
                .frame(width: 34, height: 34)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(DS.Palette.fill))
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .accessibilityLabel(label)
    }

    private func stepperRow(title: String, value: Binding<Int>,
                            range: ClosedRange<Int>, step: Int, unit: String) -> some View {
        HStack(spacing: 12) {
            Text(title).font(.subheadline.weight(.medium))
            Spacer()
            Button {
                value.wrappedValue = max(range.lowerBound, value.wrappedValue - step)
            } label: {
                Image(systemName: "minus")
                    .frame(width: 34, height: 34)
                    .background(Capsule().fill(DS.Palette.fill))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(title)减少")
            Text("\(value.wrappedValue) \(unit)")
                .font(.system(size: 18, weight: .heavy).italic())
                .monospacedDigit()
                .frame(minWidth: 76)
            Button {
                value.wrappedValue = min(range.upperBound, value.wrappedValue + step)
            } label: {
                Image(systemName: "plus")
                    .frame(width: 34, height: 34)
                    .background(Capsule().fill(DS.Palette.fill))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(title)增加")
        }
    }

    // MARK: - 计时阶段

    private var runningView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if let phase = currentPhase {
                    HStack(spacing: 8) {
                        ChipButton(title: phase.isRest ? phase.restLabel : "训练中",
                                   systemImage: phase.isRest ? "cup.and.saucer.fill" : "flame.fill",
                                   selected: !phase.isRest) {}
                        ChipButton(title: "第 \(phase.round)/\(phase.totalRounds) 轮") {}
                        ChipButton(title: "已完成 \(completedSets) 组") {}
                        Spacer()
                    }
                    .appearIn(0)

                    // 演示图 + 小人 + 当前动作
                    HStack(alignment: .center, spacing: 14) {
                        demoImage(for: phase)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(phase.isRest ? "休息一下" : phase.name)
                                .font(DS.TypeScale.cardTitle).kerning(-0.5)
                                .lineLimit(2)
                            Text(phase.isRest
                                 ? "下一组：\(nextWorkDescription ?? "—")"
                                 : "第 \(phase.setIndex)/\(phase.totalSets) 组 · \(phase.reps) 次\(phase.weightKg > 0 ? " · \(store.profile.displayWeight(phase.weightKg))" : "")")
                                .font(.subheadline).foregroundStyle(.secondary)
                                .monospacedDigit()
                        }
                        Spacer(minLength: 0)
                        BuddyFigure(scene: buddyScene(for: phase), fatness: fatness,
                                    gender: store.profile.gender, height: 96)
                    }
                    .glassCard(cornerRadius: DS.Radius.tile, padding: 16)
                    .appearIn(1)

                    // 进度环 + 大倒计时（墨卡）
                    VStack(spacing: 14) {
                        ZStack {
                            ProgressRing(progress: ringProgress(for: phase),
                                         color: phase.isRest ? DS.Semantic.fat : DS.Palette.lime,
                                         lineWidth: 14,
                                         trackColor: DS.Palette.onInk.opacity(0.15))
                                .frame(width: 238, height: 238)
                            VStack(spacing: 2) {
                                Text(phase.isRest ? "REST" : (phase.mode == .reps ? "REPS" : "WORK"))
                                    .font(.subheadline.weight(.bold))
                                    .foregroundStyle(DS.Palette.onInk.opacity(0.55))
                                if phase.mode == .reps && !phase.isRest {
                                    Text("\(phase.reps)")
                                        .font(.system(size: 76, weight: .heavy).italic())
                                        .monospacedDigit().foregroundStyle(DS.Palette.onInk)
                                    Text("次 · 做完点完成")
                                        .font(.subheadline)
                                        .foregroundStyle(DS.Palette.onInk.opacity(0.6))
                                } else {
                                    Text(clockText(Int(ceil(remaining))))
                                        .font(.system(size: 68, weight: .heavy).italic())
                                        .monospacedDigit()
                                        .foregroundStyle(remaining <= 3.5 && !isPaused
                                                         ? DS.Semantic.bad : DS.Palette.onInk)
                                    Text(isPaused ? "已暂停" : "剩余")
                                        .font(.subheadline)
                                        .foregroundStyle(DS.Palette.onInk.opacity(0.6))
                                }
                            }
                        }
                        .frame(maxWidth: .infinity)

                        VStack(alignment: .leading, spacing: 6) {
                            PaperBar(ratio: queue.isEmpty ? 0
                                     : Double(currentIndex) / Double(queue.count),
                                     color: DS.Palette.lime,
                                     trackColor: DS.Palette.onInk.opacity(0.15))
                            HStack {
                                Text("阶段 \(min(currentIndex + 1, queue.count))/\(queue.count)")
                                Spacer()
                                Text("已用 \(clockText(elapsedSec))")
                            }
                            .font(.footnote).foregroundStyle(DS.Palette.onInk.opacity(0.6))
                            .monospacedDigit()
                        }
                    }
                    .inkCard()
                    .appearIn(2)

                    // 下一阶段预告
                    HStack(spacing: 10) {
                        Image(systemName: "arrow.turn.down.right")
                            .foregroundStyle(DS.Palette.limeDeep)
                        Text(nextDescription)
                            .font(.subheadline.weight(.medium))
                        Spacer()
                    }
                    .glassCard(cornerRadius: DS.Radius.tile, padding: 16)

                    if notificationDenied {
                        Text("本地通知未开启：切到后台可能错过阶段提醒，可在系统设置里为本 app 打开通知。")
                            .font(.footnote).foregroundStyle(DS.Semantic.warn)
                    }

                    // 控制
                    if phase.mode == .reps && !phase.isRest {
                        Button { advance(completedCurrent: true) } label: {
                            Label("完成本组", systemImage: "checkmark.circle.fill")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(PrimaryButtonStyle())
                        .disabled(isPaused)
                        .opacity(isPaused ? 0.5 : 1)
                    }

                    HStack(spacing: 12) {
                        if phase.mode == .reps && !phase.isRest {
                            Button { isPaused ? resume() : pause() } label: {
                                Label(isPaused ? "继续" : "暂停",
                                      systemImage: isPaused ? "play.fill" : "pause.fill")
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(SecondaryButtonStyle())
                        } else {
                            Button { isPaused ? resume() : pause() } label: {
                                Label(isPaused ? "继续" : "暂停",
                                      systemImage: isPaused ? "play.fill" : "pause.fill")
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(PrimaryButtonStyle())
                        }

                        Button { advance(completedCurrent: false) } label: {
                            Label(phase.isRest ? "跳过休息" : "跳过本组",
                                  systemImage: "forward.fill")
                        }
                        .buttonStyle(SecondaryButtonStyle())
                    }

                    if !phase.isRest && phase.mode == .timed {
                        Button("本组已做完，提前进入休息") { advance(completedCurrent: true) }
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(DS.Palette.limeDeep)
                            .frame(maxWidth: .infinity)
                    }

                    Button(role: .destructive) { showEndConfirm = true } label: {
                        Label("提前结束", systemImage: "stop.circle.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(SecondaryButtonStyle())
                    .foregroundStyle(DS.Semantic.bad)
                } else {
                    Text("没有可计时的阶段。").foregroundStyle(.secondary).glassCard()
                }
            }
            .padding(.horizontal, DS.Space.pageH)
            .padding(.bottom, 24)
        }
    }

    private func demoImage(for phase: Phase) -> some View {
        let lib = ExerciseLibrary.byId(phase.libraryId)
            ?? ExerciseLibrary.match(name: phase.name)
        return AsyncImage(url: lib?.imageURLs.first) { imagePhase in
            switch imagePhase {
            case .success(let image):
                image.resizable().scaledToFill()
            default:
                ZStack {
                    DS.Palette.fill
                    Image(systemName: phase.isRest
                          ? "cup.and.saucer.fill"
                          : "figure.strengthtraining.traditional")
                        .font(.title2).foregroundStyle(.secondary)
                }
            }
        }
        .frame(width: 92, height: 92)
        .clipShape(RoundedRectangle(cornerRadius: DS.Radius.inner, style: .continuous))
    }

    private func ringProgress(for phase: Phase) -> Double {
        if phase.mode == .reps && !phase.isRest {
            return queue.isEmpty ? 0 : Double(currentIndex) / Double(queue.count)
        }
        guard phase.durationSec > 0 else { return 0 }
        return min(1, max(0, 1 - remaining / Double(phase.durationSec)))
    }

    private func buddyScene(for phase: Phase) -> BuddyScene {
        if phase.isRest { return .rest }
        let cardioKeys = ["跑", "走", "有氧", "跳"]
        return cardioKeys.contains(where: { phase.name.contains($0) }) ? .running : .dumbbell
    }

    /// 下一个动作组描述（跳过中间的休息）
    private var nextWorkDescription: String? {
        guard queue.indices.contains(currentIndex + 1) else { return nil }
        for phase in queue[(currentIndex + 1)...] where !phase.isRest {
            return "\(phase.name) 第 \(phase.setIndex)/\(phase.totalSets) 组"
        }
        return nil
    }

    private var nextDescription: String {
        guard let next = nextPhase else { return "下一个：没有了，这是最后一个阶段，坚持住！" }
        if next.isRest {
            let after = nextWorkDescription.map { "，然后 \($0)" } ?? ""
            return "下一个：\(next.restLabel) \(next.durationSec) 秒\(after)"
        }
        return "下一个：\(next.name) 第 \(next.setIndex)/\(next.totalSets) 组"
            + (next.mode == .reps ? "（\(next.reps) 次）" : "（\(next.durationSec) 秒）")
    }

    // MARK: - 完成阶段

    private var finishedView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack(alignment: .center, spacing: 14) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(completedAll ? "训练完成！" : "已提前结束")
                            .font(DS.TypeScale.pageTitle).kerning(-0.5)
                        Text(completedAll ? "整套都练完了，干得漂亮。" : "已完成的组都记下了，下次继续。")
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                    Spacer()
                    BuddyFigure(scene: .cheer, fatness: fatness,
                                gender: store.profile.gender, height: 118)
                }
                .appearIn(0)

                HStack(spacing: 12) {
                    StatTile(value: "\(completedSets)", label: "完成组数", onInk: true)
                    StatTile(value: durationText(elapsedSec), label: "总时长", onInk: true)
                    StatTile(value: "\(fullyCompletedNames.count)", label: "练完动作", onInk: true)
                }
                .inkCard()
                .appearIn(1)

                VStack(alignment: .leading, spacing: 10) {
                    SectionTitle(title: "计划勾选", systemImage: "checkmark.square.fill")
                    Text(checkNote).font(.subheadline).foregroundStyle(.secondary)
                    if !fullyCompletedNames.isEmpty {
                        ForEach(fullyCompletedNames, id: \.self) { name in
                            HStack(spacing: 8) {
                                Image(systemName: checkedNames.contains(name)
                                      ? "checkmark.circle.fill" : "circle")
                                    .foregroundStyle(checkedNames.contains(name)
                                                     ? DS.Semantic.good : Color.secondary)
                                Text(name).font(.subheadline.weight(.medium))
                                Spacer()
                            }
                        }
                    }
                }
                .glassCard()
                .appearIn(2)

                if !healthSyncNote.isEmpty {
                    HStack(spacing: 8) {
                        Image(systemName: "heart.fill").foregroundStyle(DS.Semantic.bad)
                        Text(healthSyncNote).font(.subheadline).foregroundStyle(.secondary)
                        Spacer()
                    }
                    .glassCard(cornerRadius: DS.Radius.tile, padding: 16)
                }

                Button {
                    cancelNotification()
                    WorkoutLiveActivityManager.shared.end()
                    dismiss()
                } label: {
                    Label("完成", systemImage: "checkmark")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(PrimaryButtonStyle())

                Button { resetToSetup() } label: {
                    Text("回到安排，再来一套").frame(maxWidth: .infinity)
                }
                .buttonStyle(SecondaryButtonStyle())
            }
            .padding(.horizontal, DS.Space.pageH)
            .padding(.bottom, 24)
        }
    }

    private var checkNote: String {
        if !wasTodayAtFinish {
            return "本次练的不是今日计划，所以没有勾选；只有在训练当天用计时器练完，才会自动勾选今日动作。"
        }
        if checkedNames.isEmpty {
            return "没有动作完整练完所有组，今日计划暂未勾选；练满一个动作的全部组数后会自动勾上。"
        }
        return "已自动勾选今日计划中的 \(checkedNames.count) 个动作：\(checkedNames.joined(separator: "、"))。"
    }

    // MARK: - 队列构建

    private func buildQueue() -> [Phase] {
        var result: [Phase] = []
        for round in 1...max(1, rounds) {
            for (itemIndex, item) in items.enumerated() {
                for set in 1...max(1, item.sets) {
                    result.append(Phase(
                        isRest: false, itemId: item.id, sourceId: item.sourceId,
                        name: item.name, libraryId: item.libraryId, weightKg: item.weightKg,
                        setIndex: set, totalSets: item.sets,
                        round: round, totalRounds: rounds,
                        reps: item.reps, mode: item.mode,
                        durationSec: item.mode == .timed ? item.seconds : 0,
                        estimatedSec: item.mode == .timed ? item.seconds : item.reps * 3))

                    let isLastSetOfItem = set == item.sets
                    let isLastItem = itemIndex == items.count - 1
                    let isLastOverall = isLastSetOfItem && isLastItem && round == rounds
                    guard !isLastOverall else { continue }
                    let restSec = isLastSetOfItem ? exerciseRestSec : setRestSec
                    guard restSec > 0 else { continue }
                    result.append(Phase(
                        isRest: true, itemId: item.id, sourceId: item.sourceId,
                        name: item.name, libraryId: item.libraryId,
                        setIndex: set, totalSets: item.sets,
                        round: round, totalRounds: rounds,
                        reps: item.reps, mode: .timed,
                        durationSec: restSec, estimatedSec: restSec,
                        restLabel: isLastSetOfItem ? "动作间休息" : "组间休息"))
                }
            }
        }
        return result
    }

    private func reloadFromPlan() {
        guard let day = planDay else { items = []; return }
        items = day.exercises.map { ex in
            Item(sourceId: ex.id, name: ex.name, libraryId: ex.libraryId,
                 weightKg: ex.weightKg, sets: max(1, ex.sets), reps: max(1, ex.reps),
                 seconds: defaultSeconds(for: ex))
        }
    }

    /// 每组默认秒数：reps×3 夹取 20–90 秒；名称带「（秒）/（分钟）」的按其单位换算
    private func defaultSeconds(for ex: Exercise) -> Int {
        if ex.name.contains("分钟") { return min(3600, max(60, ex.reps * 60)) }
        if ex.name.contains("秒") { return min(600, max(5, ex.reps)) }
        return min(90, max(20, ex.reps * 3))
    }

    // MARK: - 计时控制

    private func requestPermissionAndStart() {
        guard !items.isEmpty, !starting else { return }
        starting = true
        UNUserNotificationCenter.current()
            .requestAuthorization(options: [.alert, .sound]) { granted, _ in
                DispatchQueue.main.async {
                    notificationDenied = !granted
                    starting = false
                    beginWorkout()
                }
            }
    }

    private func beginWorkout() {
        queue = buildQueue()
        guard !queue.isEmpty else { return }
        requiredBySource = [:]
        for item in items {
            if let sourceId = item.sourceId {
                requiredBySource[sourceId, default: 0] += item.sets * rounds
            }
        }
        currentIndex = 0
        completedSets = 0
        completedBySource = [:]
        fullyCompletedNames = []
        checkedNames = []
        didApplyChecks = false
        wasTodayAtFinish = false
        completedAll = false
        isPaused = false
        pauseStartedAt = nil
        totalPaused = 0
        finishedAt = nil
        didSyncHealth = false
        healthSyncNote = ""
        startedAt = Date()
        store.workoutModeOn = true
        now = Date()
        stage = .running
        startPhase(base: Date(), feedback: true)
    }

    /// 进入当前阶段：以 base 为起点按墙钟设 endDate（切后台回来仍准确）
    private func startPhase(base: Date, feedback: Bool, schedule: Bool = true) {
        lastTickSecond = nil
        guard let phase = currentPhase else { return }
        if phase.durationSec > 0 {
            if isPaused {
                pausedRemaining = TimeInterval(phase.durationSec)
                endDate = nil
            } else {
                endDate = base.addingTimeInterval(TimeInterval(phase.durationSec))
                pausedRemaining = nil
            }
        } else {
            endDate = nil
            pausedRemaining = nil
        }
        if feedback { switchFeedback(isRest: phase.isRest) }
        if schedule, !isPaused { scheduleNotification() }
        if schedule { publishExternalState() }
    }

    private func recordCompletion(of phase: Phase) {
        guard !phase.isRest else { return }
        completedSets += 1
        if let sourceId = phase.sourceId {
            completedBySource[sourceId, default: 0] += 1
        }
    }

    /// 手动推进（完成本组 / 跳过）：下一阶段从现在开始计时
    private func advance(completedCurrent: Bool) {
        guard stage == .running, let phase = currentPhase else { return }
        if completedCurrent { recordCompletion(of: phase) }
        if currentIndex + 1 >= queue.count {
            finishWorkout(completedAll: true)
            return
        }
        currentIndex += 1
        now = Date()
        startPhase(base: now, feedback: true)
    }

    /// 倒计时到期推进：可连环补齐后台期间过期的多个阶段（次数模式阶段停住等手动完成）
    private func advanceOverdue() {
        var landed = false
        while stage == .running, !isPaused,
              let phase = currentPhase, phase.durationSec > 0,
              let end = endDate, end <= Date() {
            recordCompletion(of: phase)
            if currentIndex + 1 >= queue.count {
                finishWorkout(completedAll: true)
                return
            }
            currentIndex += 1
            startPhase(base: end, feedback: false, schedule: false)
            landed = true
        }
        if landed {
            now = Date()
            if let phase = currentPhase { switchFeedback(isRest: phase.isRest) }
            scheduleNotification()
            publishExternalState()
        }
    }

    private func pause() {
        guard stage == .running, !isPaused else { return }
        if let endDate { pausedRemaining = max(0, endDate.timeIntervalSinceNow) }
        isPaused = true
        pauseStartedAt = Date()
        cancelNotification()
        publishExternalState()
    }

    private func resume() {
        guard stage == .running, isPaused else { return }
        if let pauseStartedAt { totalPaused += Date().timeIntervalSince(pauseStartedAt) }
        pauseStartedAt = nil
        isPaused = false
        if let pausedRemaining, pausedRemaining > 0 {
            endDate = Date().addingTimeInterval(pausedRemaining)
        }
        pausedRemaining = nil
        now = Date()
        scheduleNotification()
        publishExternalState()
    }

    private func finishWorkout(completedAll all: Bool) {
        guard stage == .running else { return }
        completedAll = all
        if isPaused, let pauseStartedAt {
            totalPaused += Date().timeIntervalSince(pauseStartedAt)
            self.pauseStartedAt = nil
            isPaused = false
        }
        finishedAt = Date()
        now = Date()
        stage = .finished
        cancelNotification()
        WorkoutLiveActivityManager.shared.end(
            finalState: activityState(kindOverride: "finished",
                                      titleOverride: completedAll ? "训练完成" : "训练结束"),
            dismissAfter: 15)
        WatchSync.sendPhoneTimer(action: "reset", phaseTitle: "",
                                 setText: "", elapsedSec: elapsedSec,
                                 endDate: nil)
        applyDoneChecks()
        endWorkoutModeAndSyncHealth(end: finishedAt ?? Date())
        let generator = UINotificationFeedbackGenerator()
        generator.prepare()
        generator.notificationOccurred(.success)
        AudioServicesPlaySystemSound(all ? 1025 : 1057)
    }

    /// 完整练完（全部组数）的计划动作：仅当练的是今日计划时写入 doneExercises 勾选
    private func applyDoneChecks() {
        guard !didApplyChecks else { return }
        didApplyChecks = true
        wasTodayAtFinish = dayIndex == store.todayPlanIndex

        var seen = Set<String>()
        fullyCompletedNames = items.compactMap { item in
            guard let sourceId = item.sourceId,
                  let required = requiredBySource[sourceId],
                  (completedBySource[sourceId] ?? 0) >= required,
                  !seen.contains(item.name) else { return nil }
            seen.insert(item.name)
            return item.name
        }

        guard wasTodayAtFinish else { checkedNames = []; return }
        var keys = Set<String>()
        var names: [String] = []
        for item in items {
            guard let sourceId = item.sourceId,
                  let required = requiredBySource[sourceId],
                  (completedBySource[sourceId] ?? 0) >= required else { continue }
            keys.insert(store.doneKey(exerciseId: sourceId))
            if !names.contains(item.name) { names.append(item.name) }
        }
        if !keys.isEmpty { store.doneExercises.formUnion(keys) }
        checkedNames = names
    }

    /// 结束运动模式并把本次训练写入苹果健康（健身 app 可见、计入活动圆环）。
    /// 热量为粗算：MET≈5（力量训练含组间休息的常用取值）× 体重(kg) × 有效时长(小时，
    /// 已扣暂停)；没有心率数据时只能估到这个程度，结算页会注明「估算」。
    /// 时长不足 1 分钟视为误触，不写入，避免健康里堆垃圾记录。
    private func endWorkoutModeAndSyncHealth(end: Date) {
        store.workoutModeOn = false
        guard !didSyncHealth, let start = startedAt else { return }
        didSyncHealth = true
        let activeSec = elapsedSec
        guard activeSec >= 60 else {
            healthSyncNote = "本次不足 1 分钟，未写入苹果健康。"
            return
        }
        guard health.authorized else {
            healthSyncNote = "未授权苹果健康，本次训练未同步；去今日页「苹果健康」授权后，下次练完会自动写入。"
            return
        }
        let kcal = 5.0 * max(30, store.latestWeightKg) * Double(activeSec) / 3600
        let activityType = inferredActivityType
        Task {
            do {
                try await health.writeWorkout(start: start, end: end,
                                              activityType: activityType,
                                              energyKcal: kcal)
                await MainActor.run {
                    healthSyncNote = "已同步到苹果健康：\(HealthKitManager.activityName(activityType)) \(durationText(activeSec))，估算约 \(Int(kcal.rounded())) 千卡。"
                }
            } catch {
                await MainActor.run {
                    healthSyncNote = "同步苹果健康失败：\(error.localizedDescription)"
                }
            }
        }
    }

    /// 按动作名粗分锻炼类型，默认力量训练（本计时器的主要场景）
    private var inferredActivityType: HKWorkoutActivityType {
        let names = items.map(\.name).joined()
        if names.contains("跑") { return .running }
        if names.contains("骑行") || names.contains("单车") { return .cycling }
        if names.contains("游泳") { return .swimming }
        if names.contains("瑜伽") { return .yoga }
        if names.contains("跳绳") { return .jumpRope }
        if names.contains("椭圆") { return .elliptical }
        if names.contains("划船") { return .rowing }
        if names.contains("走") || names.contains("散步") { return .walking }
        return .traditionalStrengthTraining
    }

    private func resetToSetup() {
        store.workoutModeOn = false
        cancelNotification()
        endExternalSync()
        queue = []
        currentIndex = 0
        endDate = nil
        pausedRemaining = nil
        isPaused = false
        startedAt = nil
        finishedAt = nil
        completedSets = 0
        stage = .setup
    }

    // MARK: - 手表远程指令 / 灵动岛与手表状态发布

    /// 手表 start / pause / rest / reset → 手机计时器对应状态。
    /// start 在安排页直接开练、暂停中恢复、结算页重开一套；
    /// rest 表示手表进入休息：手机若在动作组则完成本组进入休息（已在休息则忽略）；
    /// reset 表示手表停止：手机结算已完成组后关闭（与「结束并直接关闭」同口径）。
    private func handleRemoteTimer(_ action: String) {
        switch action {
        case "start":
            switch stage {
            case .setup:
                if items.isEmpty { reloadFromPlan() }
                if !items.isEmpty { requestPermissionAndStart() }
            case .running:
                if isPaused { resume() }
            case .finished:
                resetToSetup()
                if !items.isEmpty { requestPermissionAndStart() }
            }
        case "pause":
            if stage == .running, !isPaused { pause() }
        case "rest":
            if stage == .running, !isPaused,
               let phase = currentPhase, !phase.isRest {
                advance(completedCurrent: true)
            }
        case "reset":
            if stage == .running {
                applyDoneChecks()
                endWorkoutModeAndSyncHealth(end: Date())
                cancelNotification()
                endExternalSync()
            }
            dismiss()
        default:
            break
        }
    }

    /// 当前阶段状态同步到灵动岛 Live Activity 与手表。
    /// 手机开始/阶段切换/暂停/恢复都走这里；手表应用时幂等且不回发，无回声。
    private func publishExternalState() {
        guard stage == .running, let phase = currentPhase else { return }
        WorkoutLiveActivityManager.shared.publish(
            title: planDay.map { "\($0.weekday) · \($0.title)" } ?? "训练",
            state: activityState())
        WatchSync.sendPhoneTimer(
            action: isPaused ? "pause" : (phase.isRest ? "rest" : "start"),
            phaseTitle: phase.isRest ? phase.restLabel : phase.name,
            setText: phase.isRest
                ? (nextWorkDescription ?? "")
                : "第 \(phase.setIndex)/\(phase.totalSets) 组",
            elapsedSec: elapsedSec,
            endDate: isPaused ? nil : endDate)
    }

    /// 立即结束灵动岛并让手表回 idle（重置 / 直接关闭 / 计时中视图销毁）
    private func endExternalSync() {
        WorkoutLiveActivityManager.shared.end()
        WatchSync.sendPhoneTimer(action: "reset", phaseTitle: "",
                                 setText: "", elapsedSec: elapsedSec,
                                 endDate: nil)
    }

    /// 组装 Live Activity 状态：倒计时/已用时长都用墙钟锚点，Widget 自行走秒
    private func activityState(kindOverride: String? = nil,
                               titleOverride: String? = nil)
        -> WorkoutActivityAttributes.ContentState {
        let phase = currentPhase
        let kind = kindOverride ?? (isPaused ? "paused"
            : (phase?.isRest == true ? "rest"
               : (phase?.mode == .reps ? "reps" : "work")))
        let elapsed = elapsedSec
        return WorkoutActivityAttributes.ContentState(
            phaseKind: kind,
            phaseTitle: titleOverride
                ?? (phase.map { $0.isRest ? $0.restLabel : $0.name } ?? "训练"),
            setText: phase.map {
                $0.isRest ? (nextWorkDescription.map { "下一组：\($0)" } ?? "")
                          : "第 \($0.setIndex)/\($0.totalSets) 组 · \($0.reps) 次"
            } ?? "",
            nextText: kindOverride == nil ? nextDescription : "",
            endDate: (isPaused || kindOverride != nil) ? nil : endDate,
            remainingSec: Int(ceil(remaining)),
            elapsedBase: (isPaused || kindOverride != nil)
                ? nil : Date().addingTimeInterval(-TimeInterval(elapsed)),
            elapsedSec: elapsed,
            progress: queue.isEmpty ? 0
                : Double(min(currentIndex + 1, queue.count)) / Double(queue.count),
            isPaused: isPaused)
    }

    // MARK: - 提醒（震动 / 音效 / 本地通知）

    private func switchFeedback(isRest: Bool) {
        let generator = UINotificationFeedbackGenerator()
        generator.prepare()
        generator.notificationOccurred(.success)
        // 1057 = Tink（开始动作），1007 = 短提示音（进入休息）
        AudioServicesPlaySystemSound(isRest ? 1007 : 1057)
    }

    private func tickFeedback() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        AudioServicesPlaySystemSound(1104) // Tock
    }

    /// 为当前阶段的结束排一条本地通知（切后台也能收到阶段切换提醒）
    private func scheduleNotification() {
        cancelNotification()
        guard stage == .running, !isPaused,
              let phase = currentPhase, phase.durationSec > 0,
              let endDate else { return }
        let interval = endDate.timeIntervalSinceNow
        guard interval > 1 else { return }

        let content = UNMutableNotificationContent()
        content.sound = .default
        if let next = nextPhase {
            if phase.isRest {
                content.title = "休息结束"
                content.body = "开始 \(next.name) 第 \(next.setIndex)/\(next.totalSets) 组"
            } else if next.isRest {
                content.title = "\(phase.name) 本组完成"
                content.body = "\(next.restLabel) \(next.durationSec) 秒"
                    + (nextWorkDescription.map { "，然后 \($0)" } ?? "")
            } else {
                content.title = "\(phase.name) 本组完成"
                content.body = "下一个：\(next.name) 第 \(next.setIndex)/\(next.totalSets) 组"
            }
        } else {
            content.title = "训练完成"
            content.body = "最后一个阶段结束，干得漂亮！"
        }

        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: interval, repeats: false)
        let request = UNNotificationRequest(identifier: notificationId,
                                            content: content, trigger: trigger)
        UNUserNotificationCenter.current().add(request)
    }

    private func cancelNotification() {
        UNUserNotificationCenter.current()
            .removePendingNotificationRequests(withIdentifiers: [notificationId])
    }

    // MARK: - 格式化

    private func clockText(_ seconds: Int) -> String {
        let s = max(0, seconds)
        if s >= 3600 {
            return String(format: "%d:%02d:%02d", s / 3600, (s % 3600) / 60, s % 60)
        }
        return String(format: "%02d:%02d", s / 60, s % 60)
    }

    private func durationText(_ seconds: Int) -> String {
        let s = max(0, seconds)
        if s >= 3600 { return "\(s / 3600)小时\(String(format: "%02d", (s % 3600) / 60))分" }
        if s >= 60 { return "\(s / 60)分\(String(format: "%02d", s % 60))秒" }
        return "\(s)秒"
    }
}

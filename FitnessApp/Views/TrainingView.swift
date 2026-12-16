import SwiftUI

/// 训练：分化自选（推拉腿/上下肢/全身/部位），动作增删改、组数次数重量、勾选完成
struct TrainingView: View {
    @EnvironmentObject var store: AppStore
    @State private var selectedDay = 0
    @State private var editing: Exercise?
    @State private var showAdd = false
    @State private var showLibrary = false
    @State private var detailExercise: LibraryExercise?
    @State private var confirmSplit: TrainingSplit?
    @State private var showTimer = false
    /// 手表点「开始」自动打开计时器并直接开练（WorkoutTimerView.autoStart）
    @State private var pendingAutoStart = false
    @State private var lastRemoteSeq = 0

    /// 本周日期（周一起），与计划 7 天对应；完成态按今日勾选近似标记今天
    private var weekDays: [WeekStrip.Day] {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        let weekday = cal.component(.weekday, from: today) // 1=周日
        let mondayOffset = (weekday + 5) % 7
        let monday = cal.date(byAdding: .day, value: -mondayOffset, to: today) ?? today
        return store.plan.enumerated().map { idx, day in
            let date = cal.date(byAdding: .day, value: idx, to: monday) ?? monday
            let allDone = idx == store.todayPlanIndex && !day.exercises.isEmpty
                && day.exercises.allSatisfy { store.isDone($0) }
            return WeekStrip.Day(id: idx,
                                 weekday: String(day.weekday.suffix(1)),
                                 dayNumber: cal.component(.day, from: date),
                                 done: allDone,
                                 isToday: idx == store.todayPlanIndex)
        }
    }

    /// 手表开始 → 打开今日计划计时器并自动开练。
    /// 计时器已打开时不重复呈现，由 WorkoutTimerView 的远程指令处理开始/恢复；
    /// 也不改 selectedDay，避免已呈现 sheet 的 dayIndex 被换掉。
    private func openTimerFromWatch() {
        guard !showTimer else { return }
        selectedDay = store.todayPlanIndex
        pendingAutoStart = true
        showTimer = true
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    PastelBHeader(eyebrow: store.plan.indices.contains(store.todayPlanIndex)
                                   ? "今天 · \(store.plan[store.todayPlanIndex].weekday) \(store.plan[store.todayPlanIndex].title)" : "Training",
                               title: "训练",
                               subtitle: "点动作名看演示与要领，勾选按日期记录。",
                               eyebrowColor: PastelB.blue).appearIn(0)

                    // 小人从今日页跑进来后，在训练页继续跑（运动状态）
                    TrainingBuddyRunner().appearIn(1)

                    // 一周日期条：套粉彩卡（WeekStrip 本体保留）
                    WeekStrip(days: weekDays, selected: $selectedDay)
                        .pastelBCard(PastelB.cream, padding: 14).appearIn(1)

                    if store.plan.indices.contains(selectedDay) {
                        let day = store.plan[selectedDay]
                        let totalSets = day.exercises.reduce(0) { $0 + $1.sets }
                        let doneCount = day.exercises.filter { store.isDone($0) }.count
                        VStack(alignment: .leading, spacing: 4) {
                            Text("\(day.weekday)").font(.subheadline.weight(.semibold))
                                .foregroundStyle(PastelB.ink.opacity(0.55))
                            Text(day.title)
                                .font(.system(size: 30, weight: .heavy, design: .rounded))
                                .kerning(-0.5).foregroundStyle(PastelB.ink)
                        }.appearIn(1)
                        HStack(spacing: 12) {
                            PastelBStatTile(value: "\(totalSets)", label: "总组数")
                                .pastelBCard(PastelB.blue, padding: 16)
                            PastelBStatTile(value: "\(day.exercises.count)", label: "动作")
                                .pastelBCard(PastelB.pink, padding: 16)
                            PastelBStatTile(value: "\(doneCount)/\(day.exercises.count)", label: "已完成")
                                .pastelBCard(PastelB.mint, padding: 16)
                        }.appearIn(2)

                        if day.exercises.isEmpty {
                            Text("休息日，好好恢复；也可以从动作库加一个有氧。")
                                .font(.subheadline.weight(.medium))
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .pastelBCard(PastelB.purple)
                        }
                        // 粉彩动作卡：序号圆徽 + 粗黑名 + 组次行 + 圆形勾选
                        ForEach(Array(day.exercises.enumerated()), id: \.element.id) { idx, ex in
                            HStack(spacing: 12) {
                                Text("\(idx + 1)").font(.subheadline.weight(.heavy))
                                    .foregroundStyle(PastelB.ink).monospacedDigit()
                                    .frame(width: 34, height: 34)
                                    .background(Circle().fill(Color.white.opacity(0.65)))
                                VStack(alignment: .leading, spacing: 3) {
                                    Button {
                                        detailExercise = ExerciseLibrary.byId(ex.libraryId)
                                            ?? ExerciseLibrary.match(name: ex.name)
                                    } label: {
                                        HStack(spacing: 5) {
                                            Text(ex.name)
                                                .font(.system(size: 19, weight: .heavy, design: .rounded))
                                                .strikethrough(store.isDone(ex))
                                                .foregroundStyle(PastelB.ink)
                                            Image(systemName: "play.circle.fill")
                                                .font(.caption)
                                                .foregroundStyle(PastelB.ink.opacity(0.45))
                                        }
                                    }.buttonStyle(.plain)
                                    Text("\(ex.sets) 组 × \(ex.reps) 次\(ex.weightKg > 0 ? " · \(store.profile.displayWeight(ex.weightKg))" : "")")
                                        .font(.subheadline.weight(.medium))
                                        .foregroundStyle(PastelB.ink.opacity(0.60)).monospacedDigit()
                                }
                                Spacer()
                                Button { editing = ex } label: {
                                    PastelBCircleIcon(systemName: "pencil")
                                }.buttonStyle(.plain)
                                Button(role: .destructive) {
                                    store.deleteExercise(dayId: day.id, exerciseId: ex.id)
                                } label: { PastelBCircleIcon(systemName: "trash") }
                                .buttonStyle(.plain)
                                Button { store.toggleDone(ex) } label: {
                                    Circle()
                                        .fill(store.isDone(ex) ? PastelB.ink : Color.white.opacity(0.55))
                                        .overlay(Circle().strokeBorder(
                                            store.isDone(ex) ? PastelB.ink
                                                : PastelB.ink.opacity(0.20), lineWidth: 1.5))
                                        .overlay {
                                            if store.isDone(ex) {
                                                Image(systemName: "checkmark")
                                                    .font(.subheadline.weight(.heavy))
                                                    .foregroundStyle(PastelB.onInk)
                                            }
                                        }
                                        .frame(width: 38, height: 38)
                                }.buttonStyle(.plain)
                            }
                            .pastelBCard(PastelB.color(idx), padding: 16)
                        }
                        if !day.exercises.isEmpty {
                            Button { showTimer = true } label: {
                                HStack(spacing: 8) {
                                    Image(systemName: "timer")
                                    Text("开始训练计时")
                                }.frame(maxWidth: .infinity)
                            }.buttonStyle(PastelBPrimaryButtonStyle())
                        }
                        HStack(spacing: 12) {
                            Button { showLibrary = true } label: {
                                Label("动作库添加", systemImage: "books.vertical.fill")
                            }.buttonStyle(PastelBPrimaryButtonStyle())
                            Button { showAdd = true } label: {
                                Text("自定义")
                            }.buttonStyle(PastelBSecondaryButtonStyle())
                        }
                        Text("重量在编辑里填，下次自动带出。")
                            .font(.footnote).foregroundStyle(PastelB.ink.opacity(0.55))
                    }

                    VStack(alignment: .leading, spacing: 10) {
                        Text("训练分化")
                            .font(.system(size: 20, weight: .heavy, design: .rounded))
                            .foregroundStyle(PastelB.ink)
                        Picker("分化", selection: Binding(
                            get: { store.profile.split },
                            set: { if $0 != store.profile.split { confirmSplit = $0 } })) {
                            ForEach(TrainingSplit.allCases) { Text($0.rawValue).tag($0) }
                        }.pickerStyle(.segmented)
                        Text(store.profile.split.summary).font(.footnote)
                            .foregroundStyle(PastelB.ink.opacity(0.60))
                    }.pastelBCard(PastelB.purple).appearIn(3)
                }.padding(.horizontal, 20).padding(.bottom, 24)
            }
            .pastelBBackground()
            .navigationBarHidden(true)
            .navigationBarTitleDisplayMode(.inline)
            .onAppear {
                selectedDay = store.todayPlanIndex
                // 补消费先于视图到达的手表开始指令（如后台唤醒 App 时）
                if let pending = WatchTimerSignal.pending(),
                   pending.action == "start" {
                    lastRemoteSeq = pending.seq
                    WatchTimerSignal.markConsumed(seq: pending.seq)
                    openTimerFromWatch()
                }
            }
            .onReceive(NotificationCenter.default
                .publisher(for: .fitnessRemoteTimerCommand)) { note in
                // 手表开始运动 → 手机自动打开今日训练计时并开练；
                // pause/rest/reset 由已打开的 WorkoutTimerView 自己响应，
                // 计时器未打开时无需动作（运动模式已由 WatchSync 接线切换）。
                guard let action = note.userInfo?["action"] as? String,
                      let seq = note.userInfo?["seq"] as? Int,
                      seq > lastRemoteSeq else { return }
                lastRemoteSeq = seq
                WatchTimerSignal.markConsumed(seq: seq)
                if action == "start" { openTimerFromWatch() }
            }
            .confirmationDialog("切换分化会用新模板替换当前计划（你改过的动作会被覆盖），确定吗？",
                                isPresented: Binding(get: { confirmSplit != nil },
                                                     set: { if !$0 { confirmSplit = nil } }),
                                titleVisibility: .visible) {
                Button("切换并替换计划", role: .destructive) {
                    if let s = confirmSplit { store.applySplit(s); selectedDay = store.todayPlanIndex }
                    confirmSplit = nil
                }
                Button("取消", role: .cancel) { confirmSplit = nil }
            }
            .sheet(item: $editing) { ex in
                ExerciseEditor(exercise: ex, useJin: store.profile.useJin) { updated in
                    if store.plan.indices.contains(selectedDay) {
                        store.updateExercise(dayId: store.plan[selectedDay].id, exercise: updated)
                    }
                }
            }
            .sheet(isPresented: $showLibrary) {
                ExerciseLibraryView { picked in
                    if store.plan.indices.contains(selectedDay) {
                        store.addExercise(dayId: store.plan[selectedDay].id,
                                          exercise: Exercise(name: picked.nameZh, sets: 4, reps: 12,
                                                             libraryId: picked.id))
                    }
                }
            }
            .sheet(item: $detailExercise) { lib in
                NavigationStack { ExerciseDetailView(exercise: lib) }
            }
            .sheet(isPresented: $showTimer,
                   onDismiss: { pendingAutoStart = false }) {
                WorkoutTimerView(dayIndex: selectedDay,
                                 autoStart: pendingAutoStart)
            }
            .sheet(isPresented: $showAdd) {
                ExerciseEditor(exercise: Exercise(name: ""), useJin: store.profile.useJin) { new in
                    if store.plan.indices.contains(selectedDay) {
                        store.addExercise(dayId: store.plan[selectedDay].id, exercise: new)
                    }
                }
            }
        }
    }
}

struct ExerciseEditor: View {
    @State var exercise: Exercise
    var useJin: Bool
    var onSave: (Exercise) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var weightInput: Double = 0
    @State private var showLibrary = false

    var body: some View {
        NavigationStack {
            Form {
                TextField("动作名称", text: $exercise.name)
                Button {
                    showLibrary = true
                } label: {
                    Label("从动作库选择 / 替换", systemImage: "books.vertical.fill")
                }
                Stepper("组数：\(exercise.sets)", value: $exercise.sets, in: 1...12)
                Stepper("每组次数：\(exercise.reps)", value: $exercise.reps, in: 1...100)
                HStack {
                    Text("重量（\(useJin ? "斤" : "kg")，0 = 自重）")
                    Spacer()
                    TextField("重量", value: $weightInput, format: .number)
                        .keyboardType(.decimalPad).multilineTextAlignment(.trailing).frame(width: 80)
                }
            }
            .scrollContentBackground(.hidden)
            .pastelBBackground()
            .tint(PastelB.ink)
            .navigationTitle(exercise.name.isEmpty ? "添加动作" : "编辑动作")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        exercise.weightKg = useJin ? weightInput / 2 : weightInput
                        if exercise.name.isEmpty { exercise.name = "新动作" }
                        onSave(exercise)
                        dismiss()
                    }
                }
            }
            .onAppear { weightInput = useJin ? exercise.weightKg * 2 : exercise.weightKg }
            .sheet(isPresented: $showLibrary) {
                ExerciseLibraryView { picked in
                    exercise.name = picked.nameZh
                    exercise.libraryId = picked.id
                }
            }
        }
    }
}

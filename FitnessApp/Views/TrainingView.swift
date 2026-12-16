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

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    PageHeader(eyebrow: "Training", title: "练得聪明，\n长得更快。",
                               subtitle: "今天是\(store.plan.indices.contains(store.todayPlanIndex) ? store.plan[store.todayPlanIndex].title : "")，点动作名看演示与要领。",
                               accent: store.profile.accent.color).appearIn(0)
                    VStack(alignment: .leading, spacing: 10) {
                        SectionTitle(title: "训练分化", systemImage: "square.grid.2x2.fill")
                        Picker("分化", selection: Binding(
                            get: { store.profile.split },
                            set: { if $0 != store.profile.split { confirmSplit = $0 } })) {
                            ForEach(TrainingSplit.allCases) { Text($0.rawValue).tag($0) }
                        }.pickerStyle(.segmented)
                        Text(store.profile.split.summary).font(.footnote).foregroundStyle(.secondary)
                    }.glassCard().appearIn(1)

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 10) {
                            ForEach(Array(store.plan.enumerated()), id: \.element.id) { idx, day in
                                Button {
                                    selectedDay = idx
                                } label: {
                                    VStack(spacing: 2) {
                                        Text(day.weekday).font(.subheadline.bold())
                                        Text(day.title).font(.caption2).lineLimit(1)
                                        if idx == store.todayPlanIndex {
                                            Text("今天").font(.caption2).foregroundStyle(.red)
                                        }
                                    }.padding(.horizontal, 14).padding(.vertical, 10)
                                }
                                .glassPill()
                                .overlay(RoundedRectangle(cornerRadius: 999)
                                    .strokeBorder(selectedDay == idx ? store.profile.accent.color : Color.clear, lineWidth: 2))
                            }
                        }.padding(.horizontal, 2)
                    }

                    if store.plan.indices.contains(selectedDay) {
                        let day = store.plan[selectedDay]
                        VStack(alignment: .leading, spacing: 12) {
                            HStack {
                                Text("\(day.weekday) · \(day.title)").font(.headline)
                                Spacer()
                                Button { showLibrary = true } label: {
                                    Label("动作库", systemImage: "books.vertical.fill")
                                }
                                Button { showAdd = true } label: {
                                    Label("自定义", systemImage: "plus.circle.fill")
                                }
                            }
                            if day.exercises.isEmpty {
                                Text("休息日，好好恢复；也可以点「加动作」安排有氧。")
                                    .foregroundStyle(.secondary)
                            }
                            ForEach(day.exercises) { ex in
                                HStack(spacing: 12) {
                                    Button { store.toggleDone(ex) } label: {
                                        Image(systemName: store.isDone(ex) ? "checkmark.circle.fill" : "circle")
                                            .font(.title2)
                                            .foregroundStyle(store.isDone(ex) ? store.profile.accent.color : Color.secondary)
                                    }
                                    VStack(alignment: .leading, spacing: 2) {
                                        Button {
                                            detailExercise = ExerciseLibrary.byId(ex.libraryId)
                                                ?? ExerciseLibrary.match(name: ex.name)
                                        } label: {
                                            HStack(spacing: 4) {
                                                Text(ex.name).strikethrough(store.isDone(ex))
                                                Image(systemName: "play.circle")
                                                    .font(.caption).foregroundStyle(.secondary)
                                            }
                                        }.buttonStyle(.plain)
                                        Text("\(ex.sets) 组 × \(ex.reps) 次\(ex.weightKg > 0 ? " · \(store.profile.displayWeight(ex.weightKg))" : "")")
                                            .font(.caption).foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    Button { editing = ex } label: { Image(systemName: "pencil") }
                                    Button(role: .destructive) {
                                        store.deleteExercise(dayId: day.id, exerciseId: ex.id)
                                    } label: { Image(systemName: "trash") }
                                }
                                if ex.id != day.exercises.last?.id { Divider() }
                            }
                            Text("勾选按日期记录；重量在编辑里填，下次自动带出。")
                                .font(.footnote).foregroundStyle(.secondary)
                        }.glassCard().appearIn(2)
                    }
                }.padding(.horizontal, 20).padding(.bottom, 24)
            }
            .appBackground(accent: store.profile.accent.color)
            .navigationTitle("训练")
            .navigationBarTitleDisplayMode(.inline)
            .onAppear { selectedDay = store.todayPlanIndex }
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

import SwiftUI

// MARK: - 动作库列表（分类 / 搜索 / 器械筛选；也可作为选动作的 picker）

struct ExerciseLibraryView: View {
    @EnvironmentObject var store: AppStore
    /// 非 nil 时为「选动作」模式：点选后回调并关闭
    var onPick: ((LibraryExercise) -> Void)? = nil
    @Environment(\.dismiss) private var dismiss
    @State private var search = ""
    @State private var bodyPart = "全部"
    @State private var equipment = "全部器械"

    private var filtered: [LibraryExercise] {
        ExerciseLibrary.all.filter { ex in
            (bodyPart == "全部" || ex.bodyPart == bodyPart) &&
            (equipment == "全部器械" || ex.equipment == equipment) &&
            (search.isEmpty || ex.nameZh.contains(search) ||
             ex.nameEn.localizedCaseInsensitiveContains(search) ||
             ex.primaryMuscles.contains { $0.contains(search) })
        }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                if onPick == nil {
                    PageHeader(eyebrow: "Library", title: "165 个动作，\n个个有演示。",
                               subtitle: "点开看动画演示、动作要领和常见错误。",
                               accent: store.profile.accent.color)
                        .padding(.horizontal, 20).appearIn(0)
                }
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(ExerciseLibrary.bodyParts, id: \.self) { part in
                            Button(part) { bodyPart = part }
                                .font(.subheadline.bold())
                                .padding(.horizontal, 14).padding(.vertical, 8)
                                .glassPill()
                                .overlay(RoundedRectangle(cornerRadius: 999)
                                    .strokeBorder(bodyPart == part ? store.profile.accent.color : Color.clear, lineWidth: 2))
                        }
                    }.padding(.horizontal)
                }
                HStack {
                    Text("\(filtered.count) 个动作").font(.footnote).foregroundStyle(.secondary)
                    Spacer()
                    Menu {
                        ForEach(ExerciseLibrary.equipments, id: \.self) { eq in
                            Button(eq) { equipment = eq }
                        }
                    } label: {
                        Label(equipment, systemImage: "line.3.horizontal.decrease.circle")
                            .font(.subheadline)
                    }
                }.padding(.horizontal)

                List(filtered) { ex in
                    NavigationLink {
                        ExerciseDetailView(exercise: ex, onPick: onPick.map { pick in
                            { picked in pick(picked); dismiss() }
                        })
                    } label: {
                        HStack(spacing: 12) {
                            ExerciseThumb(exercise: ex)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(ex.nameZh).font(.headline)
                                Text(ex.nameEn).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                                HStack(spacing: 6) {
                                    TagChip(text: ex.bodyPart, color: store.profile.accent.color)
                                    TagChip(text: ex.equipment, color: Color.secondary)
                                    TagChip(text: ex.level, color: Color.orange)
                                }
                            }
                            Spacer()
                            if let onPick {
                                Button {
                                    onPick(ex); dismiss()
                                } label: {
                                    Image(systemName: "plus.circle.fill").font(.title2)
                                        .foregroundStyle(store.profile.accent.color)
                                }.buttonStyle(.plain)
                            }
                        }.padding(.vertical, 4)
                    }
                    .listRowBackground(Color.clear)
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
            }
            .appBackground(accent: store.profile.accent.color)
            .navigationTitle(onPick == nil ? "动作库" : "选择动作")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $search, prompt: "搜动作 / 肌群，如 卧推、背阔")
            .toolbar {
                if onPick != nil {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("取消") { dismiss() }
                    }
                }
            }
        }
    }
}

struct TagChip: View {
    var text: String
    var color: Color
    var body: some View {
        Text(text).font(.caption2.bold())
            .padding(.horizontal, 8).padding(.vertical, 3)
            .background(color.opacity(0.15), in: Capsule())
            .foregroundStyle(color)
    }
}

struct ExerciseThumb: View {
    var exercise: LibraryExercise
    var body: some View {
        AsyncImage(url: exercise.imageURLs.first) { phase in
            switch phase {
            case .success(let image):
                image.resizable().scaledToFill()
            default:
                ZStack {
                    Color.secondary.opacity(0.15)
                    Image(systemName: "figure.strengthtraining.traditional")
                        .foregroundStyle(.secondary)
                }
            }
        }
        .frame(width: 64, height: 64)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

// MARK: - 动作详情：演示动画 + 要领 + 常见错误

struct ExerciseDetailView: View {
    @EnvironmentObject var store: AppStore
    var exercise: LibraryExercise
    var onPick: ((LibraryExercise) -> Void)? = nil
    @State private var added = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                ExerciseDemoView(exercise: exercise)

                VStack(alignment: .leading, spacing: 8) {
                    Text(exercise.nameZh).font(.title2.bold())
                    Text(exercise.nameEn).font(.subheadline).foregroundStyle(.secondary)
                    HStack(spacing: 6) {
                        TagChip(text: exercise.bodyPart, color: store.profile.accent.color)
                        TagChip(text: exercise.equipment, color: Color.secondary)
                        TagChip(text: exercise.level, color: Color.orange)
                    }
                    Text("主要肌群：\(exercise.primaryMuscles.joined(separator: "、"))")
                        .font(.subheadline)
                    if !exercise.secondaryMuscles.isEmpty {
                        Text("辅助肌群：\(exercise.secondaryMuscles.joined(separator: "、"))")
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                }.glassCard()

                VStack(alignment: .leading, spacing: 10) {
                    Text("动作要领").font(.headline)
                    ForEach(Array(exercise.instructions.enumerated()), id: \.offset) { idx, step in
                        HStack(alignment: .top, spacing: 10) {
                            Text("\(idx + 1)")
                                .font(.caption.bold()).foregroundStyle(.white)
                                .frame(width: 22, height: 22)
                                .background(store.profile.accent.color, in: Circle())
                            Text(step).font(.subheadline)
                            Spacer()
                        }
                    }
                }.glassCard()

                VStack(alignment: .leading, spacing: 10) {
                    Text("常见错误").font(.headline)
                    ForEach(exercise.tips, id: \.self) { tip in
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundStyle(.orange).font(.caption)
                            Text(tip).font(.subheadline)
                            Spacer()
                        }
                    }
                }.glassCard()

                if let onPick {
                    Button {
                        onPick(exercise)
                    } label: {
                        Label("选这个动作", systemImage: "checkmark.circle.fill")
                            .font(.headline).frame(maxWidth: .infinity).padding(.vertical, 6)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(store.profile.accent.color)
                } else {
                    Button {
                        let day = store.plan[store.todayPlanIndex]
                        store.addExercise(dayId: day.id,
                                          exercise: Exercise(name: exercise.nameZh, sets: 4, reps: 12,
                                                             libraryId: exercise.id))
                        added = true
                    } label: {
                        Label(added ? "已加入今日训练" : "加入今日训练",
                              systemImage: added ? "checkmark.circle.fill" : "plus.circle.fill")
                            .font(.headline).frame(maxWidth: .infinity).padding(.vertical, 6)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(store.profile.accent.color)
                    .disabled(added)
                }

                if let url = URL(string: "https://search.bilibili.com/all?keyword=\(exercise.nameZh.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? "")%20动作演示") {
                    Link(destination: url) {
                        Label("在哔哩哔哩看真人演示视频", systemImage: "play.rectangle.fill")
                            .font(.subheadline)
                    }
                }
                Text("演示图来自开源动作数据集 free-exercise-db（数据为公有领域），两帧循环模拟动作过程。")
                    .font(.caption2).foregroundStyle(.secondary)
            }.padding()
        }
        .appBackground(accent: store.profile.accent.color)
        .navigationTitle(exercise.nameZh)
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// 两帧图片交叉淡入循环，模拟动作演示；可暂停/逐帧看
struct ExerciseDemoView: View {
    var exercise: LibraryExercise
    @State private var frame = 0
    @State private var playing = true
    private let timer = Timer.publish(every: 0.9, on: .main, in: .common).autoconnect()

    var body: some View {
        VStack(spacing: 10) {
            ZStack {
                ForEach(Array(exercise.imageURLs.enumerated()), id: \.offset) { idx, url in
                    AsyncImage(url: url) { phase in
                        switch phase {
                        case .success(let image):
                            image.resizable().scaledToFill()
                        case .failure:
                            ZStack {
                                Color.secondary.opacity(0.15)
                                VStack(spacing: 6) {
                                    Image(systemName: "photo.slash").font(.title2)
                                    Text("演示图加载失败，检查网络").font(.caption)
                                }.foregroundStyle(.secondary)
                            }
                        default:
                            ZStack {
                                Color.secondary.opacity(0.12)
                                ProgressView()
                            }
                        }
                    }
                    .opacity(frame == idx ? 1 : 0)
                }
            }
            .frame(maxWidth: .infinity)
            .aspectRatio(4 / 3, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            .onReceive(timer) { _ in
                guard playing, exercise.imageURLs.count > 1 else { return }
                withAnimation(.easeInOut(duration: 0.45)) {
                    frame = (frame + 1) % exercise.imageURLs.count
                }
            }

            HStack(spacing: 16) {
                Button {
                    playing.toggle()
                } label: {
                    Label(playing ? "暂停" : "播放",
                          systemImage: playing ? "pause.fill" : "play.fill")
                        .font(.subheadline.bold())
                }
                HStack(spacing: 6) {
                    ForEach(0..<max(1, exercise.imageURLs.count), id: \.self) { idx in
                        Circle()
                            .fill(frame == idx ? Color.primary : Color.secondary.opacity(0.4))
                            .frame(width: 8, height: 8)
                            .onTapGesture { playing = false; frame = idx }
                    }
                }
                Text(frame == 0 ? "起始姿势" : "发力姿势")
                    .font(.caption).foregroundStyle(.secondary)
                Spacer()
            }
        }.glassCard()
    }
}

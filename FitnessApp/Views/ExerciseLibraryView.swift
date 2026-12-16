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
                    PastelBHeader(eyebrow: "Library", title: "动作库",
                               subtitle: "165 个动作，个个有演示。点开看动画、要领和常见错误。",
                               eyebrowColor: PastelB.purple)
                        .padding(.horizontal, 20).appearIn(0)
                }
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(Array(ExerciseLibrary.bodyParts.enumerated()), id: \.element) { idx, part in
                            PastelBChip(title: part, selected: bodyPart == part,
                                        color: PastelB.color(idx)) { bodyPart = part }
                        }
                    }.padding(.horizontal)
                }
                HStack {
                    Text("\(filtered.count) 个动作").font(.footnote.weight(.semibold))
                        .foregroundStyle(PastelB.ink.opacity(0.55))
                    Spacer()
                    Menu {
                        ForEach(ExerciseLibrary.equipments, id: \.self) { eq in
                            Button(eq) { equipment = eq }
                        }
                    } label: {
                        Label(equipment, systemImage: "line.3.horizontal.decrease.circle")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(PastelB.ink)
                            .padding(.horizontal, 14).padding(.vertical, 8)
                            .background(Capsule().fill(PastelB.cream))
                            .shadow(color: Color.black.opacity(0.07), radius: 8, x: 0, y: 3)
                    }
                }.padding(.horizontal)

                List(Array(filtered.enumerated()), id: \.element.id) { idx, ex in
                    NavigationLink {
                        ExerciseDetailView(exercise: ex, onPick: onPick.map { pick in
                            { picked in pick(picked); dismiss() }
                        })
                    } label: {
                        HStack(spacing: 12) {
                            ExerciseThumb(exercise: ex)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(ex.nameZh)
                                    .font(.system(size: 18, weight: .heavy, design: .rounded))
                                    .foregroundStyle(PastelB.ink)
                                Text(ex.nameEn).font(.caption)
                                    .foregroundStyle(PastelB.ink.opacity(0.55)).lineLimit(1)
                                HStack(spacing: 6) {
                                    TagChip(text: ex.bodyPart, color: Color.white.opacity(0.70))
                                    TagChip(text: ex.equipment, color: Color.white.opacity(0.45))
                                    TagChip(text: ex.level, color: Color.white.opacity(0.45))
                                }
                            }
                            Spacer()
                            if let onPick {
                                Button {
                                    onPick(ex); dismiss()
                                } label: {
                                    PastelBCircleIcon(systemName: "plus", fill: PastelB.ink,
                                                      iconColor: PastelB.onInk, size: 38)
                                }.buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 16).padding(.vertical, 12)
                        .background(RoundedRectangle(cornerRadius: 28, style: .continuous)
                            .fill(PastelB.color(idx))
                            .shadow(color: Color.black.opacity(0.08), radius: 14, x: 0, y: 5))
                    }
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                    .listRowInsets(EdgeInsets(top: 5, leading: 18, bottom: 5, trailing: 18))
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
            }
            .pastelBBackground()
            .tint(PastelB.ink)
            .navigationTitle("选择动作")
            .navigationBarHidden(onPick == nil)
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
        Text(text).font(.caption2.weight(.bold))
            .padding(.horizontal, 9).padding(.vertical, 4)
            .background(color, in: Capsule())
            .foregroundStyle(PastelB.ink)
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
                    Color.white.opacity(0.55)
                    Image(systemName: "figure.strengthtraining.traditional")
                        .foregroundStyle(PastelB.ink.opacity(0.55))
                }
            }
        }
        .frame(width: 64, height: 64)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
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
                    Text(exercise.nameZh)
                        .font(.system(size: 30, weight: .heavy, design: .rounded))
                        .kerning(-0.5).foregroundStyle(PastelB.ink)
                    Text(exercise.nameEn).font(.subheadline)
                        .foregroundStyle(PastelB.ink.opacity(0.55))
                    HStack(spacing: 6) {
                        TagChip(text: exercise.bodyPart, color: PastelB.pink)
                        TagChip(text: exercise.equipment, color: PastelB.cream)
                        TagChip(text: exercise.level, color: PastelB.orange)
                    }
                    Text("主要肌群：\(exercise.primaryMuscles.joined(separator: "、"))")
                        .font(.subheadline)
                    if !exercise.secondaryMuscles.isEmpty {
                        Text("辅助肌群：\(exercise.secondaryMuscles.joined(separator: "、"))")
                            .font(.subheadline).foregroundStyle(PastelB.ink.opacity(0.60))
                    }
                }.frame(maxWidth: .infinity, alignment: .leading).pastelBCard(PastelB.blue)

                VStack(alignment: .leading, spacing: 10) {
                    Text("动作要领")
                        .font(.system(size: 20, weight: .heavy, design: .rounded))
                    ForEach(Array(exercise.instructions.enumerated()), id: \.offset) { idx, step in
                        HStack(alignment: .top, spacing: 10) {
                            Text("\(idx + 1)")
                                .font(.caption.weight(.heavy)).foregroundStyle(PastelB.onInk)
                                .frame(width: 24, height: 24)
                                .background(PastelB.ink, in: Circle())
                            Text(step).font(.subheadline)
                            Spacer()
                        }
                    }
                }.frame(maxWidth: .infinity, alignment: .leading).pastelBCard(PastelB.cream)

                VStack(alignment: .leading, spacing: 10) {
                    Text("常见错误")
                        .font(.system(size: 20, weight: .heavy, design: .rounded))
                    ForEach(exercise.tips, id: \.self) { tip in
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundStyle(PastelB.ink.opacity(0.70)).font(.caption)
                            Text(tip).font(.subheadline)
                            Spacer()
                        }
                    }
                }.frame(maxWidth: .infinity, alignment: .leading).pastelBCard(PastelB.orange)

                if let onPick {
                    Button {
                        onPick(exercise)
                    } label: {
                        Label("选这个动作", systemImage: "checkmark.circle.fill")
                    }
                    .buttonStyle(PastelBPrimaryButtonStyle())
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
                    }
                    .buttonStyle(PastelBPrimaryButtonStyle())
                    .disabled(added)
                }

                if let url = URL(string: "https://search.bilibili.com/all?keyword=\(exercise.nameZh.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? "")%20动作演示") {
                    Link(destination: url) {
                        Label("在哔哩哔哩看真人演示视频", systemImage: "play.rectangle.fill")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(PastelB.ink)
                            .padding(.horizontal, 16).padding(.vertical, 10)
                            .background(Capsule().fill(Color.white.opacity(0.85)))
                            .shadow(color: Color.black.opacity(0.06), radius: 10, x: 0, y: 4)
                    }
                }
                Text("演示图来自开源动作数据集 free-exercise-db（数据为公有领域），两帧循环模拟动作过程。")
                    .font(.caption2).foregroundStyle(PastelB.ink.opacity(0.50))
            }.padding()
        }
        .pastelBBackground()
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
                                Color.white.opacity(0.55)
                                VStack(spacing: 6) {
                                    Image(systemName: "photo.slash").font(.title2)
                                    Text("演示图加载失败，检查网络").font(.caption)
                                }.foregroundStyle(PastelB.ink.opacity(0.55))
                            }
                        default:
                            ZStack {
                                Color.white.opacity(0.45)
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
            .shadow(color: Color.black.opacity(0.08), radius: 14, x: 0, y: 5)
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
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(PastelB.onInk)
                        .padding(.horizontal, 16).padding(.vertical, 9)
                        .background(Capsule().fill(PastelB.ink))
                }
                HStack(spacing: 6) {
                    ForEach(0..<max(1, exercise.imageURLs.count), id: \.self) { idx in
                        Circle()
                            .fill(frame == idx ? PastelB.ink : PastelB.ink.opacity(0.25))
                            .frame(width: 8, height: 8)
                            .onTapGesture { playing = false; frame = idx }
                    }
                }
                Text(frame == 0 ? "起始姿势" : "发力姿势")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(PastelB.ink.opacity(0.55))
                Spacer()
            }
        }.pastelBCard(PastelB.purple)
    }
}

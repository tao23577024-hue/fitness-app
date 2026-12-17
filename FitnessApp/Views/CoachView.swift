import SwiftUI
import PhotosUI
import UIKit

// MARK: - AI 教练智能体（类似 Muse 的对话式 Agent）
// 结合用户真实数据回答；能提出动作（记餐/加动作/改目标/记体重/排训练），
// 一律先弹确认卡，用户点确认才执行。用用户已配置的 AI 预设/Key，
// 无 Key 或接口不通时本地规则兜底。

struct CoachPlanExercise: Codable {
    var name: String
    var sets: Int = 4
    var reps: Int = 12
}

/// 整周计划中的一天（dayIndex：周一=0 … 周日=6）
struct CoachPlanDay: Codable {
    var dayIndex: Int
    var title: String
    var exercises: [CoachPlanExercise] = []
}

struct CoachAction: Codable, Identifiable {
    var id = UUID()
    var kind: String            // log_meal / add_exercise / set_targets / log_weight / set_today_plan / set_week_plan / update_exercise
    var title: String
    var detail: String
    var name: String? = nil
    var kcal: Int? = nil
    var protein: Double? = nil
    var carbs: Double? = nil
    var fat: Double? = nil
    var mealType: String? = nil
    var sets: Int? = nil
    var reps: Int? = nil
    var targetKcal: Int? = nil
    var targetProtein: Int? = nil
    var weightKg: Double? = nil
    var planTitle: String? = nil
    var exercises: [CoachPlanExercise]? = nil
    var weekDays: [CoachPlanDay]? = nil
    /// 指定日期（周一=0…周日=6），nil = 今天
    var dayIndex: Int? = nil
}

struct CoachMessage: Codable, Identifiable {
    var id = UUID()
    var role: String            // user / coach
    var text: String
    var date: Date = Date()
    var action: CoachAction? = nil
    var actionState: String? = nil   // pending / done / cancelled
}

struct CoachView: View {
    @EnvironmentObject var store: AppStore
    @EnvironmentObject var health: HealthKitManager
    @EnvironmentObject var ai: AIService
    @Binding var selectedTab: Int

    @State private var messages: [CoachMessage] = []
    @State private var input = ""
    @State private var thinking = false
    @State private var photoItem: PhotosPickerItem?
    @State private var showPhotoPicker = false
    @State private var showCamera = false
    @State private var showPhotoOptions = false
    /// 本次会话里发送的餐食照片（不进对话存档，避免撑大 UserDefaults）；确认记餐时随餐保存
    @State private var photoByMessage: [UUID: Data] = [:]
    @FocusState private var inputFocused: Bool

    private let historyKey = "coach.history.v1"
    private var accent: Color { store.profile.accent.color }
    private var coachName: String { store.customization.displayCoachName }

    private let chips: [(String, String)] = [
        ("今天吃什么", "fork.knife"),
        ("我蛋白够吗", "bolt.fill"),
        ("帮我安排今天训练", "dumbbell.fill"),
        ("帮我排一周计划", "calendar"),
        ("还能吃多少", "flame.fill"),
        ("记录体重", "scalemass.fill"),
        ("看看我的进度", "chart.line.uptrend.xyaxis")
    ]

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 18) {
                            header
                            if !ai.isConfigured { noKeyBanner }
                            ForEach(messages) { msg in
                                bubble(msg).id(msg.id)
                            }
                            if thinking { thinkingRow.id("thinking") }
                        }
                        .padding(.horizontal, 20)
                        .padding(.top, 8)
                        .padding(.bottom, 16)
                    }
                    .scrollDismissesKeyboard(.interactively)
                    .onChange(of: messages.count) { _, _ in scrollToBottom(proxy) }
                    .onChange(of: thinking) { _, _ in scrollToBottom(proxy) }
                }
                chipsRow
                inputBar
            }
            .appBackground(accent: accent)
            .navigationBarHidden(true)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(role: .destructive) {
                        messages = []
                        saveHistory()
                        seedGreeting()
                    } label: { Image(systemName: "trash") }
                    .accessibilityLabel("清空对话")
                }
            }
            .confirmationDialog("发照片估热量", isPresented: $showPhotoOptions, titleVisibility: .visible) {
                Button("从相册选照片") { showPhotoPicker = true }
                Button("拍照") { showCamera = true }
                Button("取消", role: .cancel) {}
            }
            .photosPicker(isPresented: $showPhotoPicker, selection: $photoItem, matching: .images)
            .sheet(isPresented: $showCamera) {
                CameraPicker { data in handlePhoto(data) }.ignoresSafeArea()
            }
            .onChange(of: photoItem) { _, item in
                guard let item else { return }
                Task {
                    if let data = try? await item.loadTransferable(type: Data.self) {
                        handlePhoto(data)
                    }
                    photoItem = nil
                }
            }
            // 键盘状态以系统通知为准：切输入法只改变高度（willChangeFrame），
            // 不再用 FocusState + 自定义 spring 推断，避免输入栏与键盘动画打架、收不回去。
            .onReceive(NotificationCenter.default.publisher(
                for: UIResponder.keyboardWillShowNotification)) { note in
                updateKeyboardState(note, visible: true)
            }
            .onReceive(NotificationCenter.default.publisher(
                for: UIResponder.keyboardWillChangeFrameNotification)) { note in
                updateKeyboardState(note, visible: inputFocused)
            }
            .onReceive(NotificationCenter.default.publisher(
                for: UIResponder.keyboardWillHideNotification)) { note in
                updateKeyboardState(note, visible: false)
            }
            .onDisappear {
                inputFocused = false
                store.keyboardUp = false
            }
            .onAppear {
                loadHistory()
                if messages.isEmpty { seedGreeting() }
                Task { await health.refresh() }
            }
        }
    }

    /// 跟随系统键盘动画时长更新底栏显隐；切输入法时高度变化也走这里。
    private func updateKeyboardState(_ note: Notification, visible: Bool) {
        let duration = (note.userInfo?[UIResponder.keyboardAnimationDurationUserInfoKey]
            as? NSNumber)?.doubleValue ?? 0.25
        withAnimation(.easeOut(duration: max(duration, 0.01))) {
            store.keyboardUp = visible
        }
    }

    private func dismissKeyboard() {
        inputFocused = false
    }

    // MARK: 头部与气泡

    private var header: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 14) {
                CoachAvatarView(size: 68)
                    .overlay(Circle().strokeBorder(Color.white, lineWidth: 3))
                    .shadow(color: DS.Palette.softShadow, radius: 12, y: 5)
                VStack(alignment: .leading, spacing: 4) {
                    Text(coachName).font(DS.TypeScale.cardTitle).kerning(-0.5)
                    Text("你的 AI 私人教练").foregroundStyle(.secondary)
                }
                Spacer()
                HStack(spacing: 5) {
                    Circle().fill(DS.Palette.mintDeep).frame(width: 8, height: 8)
                    Text("在线").font(.caption.weight(.bold))
                }
                .padding(.horizontal, 11).padding(.vertical, 6)
                .background(Capsule().fill(DS.Palette.miniCard))
                Button(role: .destructive) {
                    messages = []
                    saveHistory()
                    seedGreeting()
                } label: { Image(systemName: "trash") }
                .accessibilityLabel("清空对话")
            }
            Text("问我吃什么、练什么，或者直接让我帮你记一餐、排训练、改目标——我会结合你今天的真实数据回答，动手前先让你确认。")
                .foregroundStyle(.secondary)
            HStack(spacing: 10) {
                StatTile(value: "\(max(0, store.profile.calorieTarget - store.totals(on: Date()).kcal))",
                         label: "今日剩余千卡", accent: DS.Palette.peachDeep)
                    .padding(12)
                    .background(RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .fill(DS.Palette.miniCard))
                StatTile(value: "\(max(0, store.profile.proteinTargetG - Int(store.totals(on: Date()).protein)))g",
                         label: "蛋白还差", accent: DS.Palette.pinkDeep)
                    .padding(12)
                    .background(RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .fill(DS.Palette.miniCard))
                StatTile(value: store.profile.displayWeight(store.latestWeightKg),
                         label: "当前体重", accent: DS.Palette.lavenderDeep)
                    .padding(12)
                    .background(RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .fill(DS.Palette.miniCard))
            }
        }
        .pastelCard(tint: DS.Palette.lavender).appearIn(0)
    }

    private var noKeyBanner: some View {
        HStack(spacing: 12) {
            Image(systemName: "key.fill")
                .font(.headline.weight(.bold))
                .foregroundStyle(DS.Palette.creamDeep)
                .frame(width: 44, height: 44)
                .background(Circle().fill(DS.Palette.miniCard))
            VStack(alignment: .leading, spacing: 2) {
                Text("还没配置 AI 接口").font(.subheadline.weight(.bold))
                Text("现在用本地规则回答；填上硅基流动/百炼等免费额度的 Key 后，我能真正聊天理解你。")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            ChipButton(title: "去设置", accent: DS.Palette.cream, selected: true) {
                selectedTab = 5
            }
        }
        .pastelCard(tint: DS.Palette.cream, cornerRadius: 28, padding: 16)
    }

    @ViewBuilder
    private func bubble(_ msg: CoachMessage) -> some View {
        if msg.role == "user" {
            HStack {
                Spacer(minLength: 56)
                VStack(alignment: .trailing, spacing: 8) {
                    if let data = photoByMessage[msg.id], let img = UIImage(data: data) {
                        Image(uiImage: img).resizable().scaledToFill()
                            .frame(width: 180, height: 140)
                            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                    }
                    Text(msg.text)
                        .foregroundStyle(DS.Palette.onInk)
                        .padding(.horizontal, 17).padding(.vertical, 12)
                        .background(RoundedRectangle(cornerRadius: 24, style: .continuous)
                            .fill(DS.Palette.ink))
                        .shadow(color: Color.black.opacity(0.18), radius: 12, y: 5)
                }
            }
        } else {
            HStack(alignment: .top, spacing: 10) {
                CoachAvatarView(size: 34)
                VStack(alignment: .leading, spacing: 10) {
                    if !msg.text.isEmpty {
                        Text(msg.text)
                            .padding(.horizontal, 17).padding(.vertical, 12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .modifier(GlassBackground(cornerRadius: 24))
                    }
                    if let action = msg.action {
                        actionCard(msg: msg, action: action)
                    }
                }
                Spacer(minLength: 24)
            }
        }
    }

    private func actionCard(msg: CoachMessage, action: CoachAction) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 9) {
                Image(systemName: "wand.and.stars")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(DS.Palette.pinkDeep)
                    .frame(width: 34, height: 34)
                    .background(Circle().fill(DS.Palette.miniCard))
                Text(action.title)
                    .font(.system(size: 18, weight: .heavy, design: .rounded))
            }
            if action.kind == "log_meal", (msg.actionState ?? "pending") == "pending" {
                mealEditFields(msgId: msg.id)
                Text("数值可改，确认后才记入今日饮食。")
                    .font(.footnote).foregroundStyle(.secondary)
            } else {
                Text(action.detail).font(.subheadline).foregroundStyle(.secondary)
            }
            switch msg.actionState ?? "pending" {
            case "done":
                Label("已执行", systemImage: "checkmark.circle.fill")
                    .font(.subheadline.weight(.semibold)).foregroundStyle(.green)
            case "cancelled":
                Label("已取消", systemImage: "xmark.circle")
                    .font(.subheadline).foregroundStyle(.secondary)
            default:
                HStack(spacing: 10) {
                    Button {
                        confirmAction(msg: msg, action: action)
                    } label: {
                        Text(action.kind == "set_week_plan" ? "一键应用整周" : "确认执行")
                            .frame(maxWidth: .infinity)
                    }.buttonStyle(PrimaryButtonStyle(accent: accent))
                    Button("取消") {
                        photoByMessage[msg.id] = nil
                        setActionState(msg.id, "cancelled")
                    }
                        .buttonStyle(SecondaryButtonStyle())
                }
            }
        }
        .pastelCard(tint: DS.Palette.pink, cornerRadius: 28, padding: 16)
    }

    // MARK: 记餐确认卡（可编辑）与发照片估热量

    /// 绑定到某条消息动作字段的 Binding（编辑直接写回消息，确认时用最新值）
    private func actionBinding<T>(_ msgId: UUID,
                                  get: @escaping (CoachAction) -> T,
                                  set: @escaping (inout CoachAction, T) -> Void) -> Binding<T> {
        Binding(
            get: {
                guard let msg = messages.first(where: { $0.id == msgId }),
                      let action = msg.action else {
                    // 消息已不在列表时给一个占位值（卡片随之消失，不会真正用到）
                    return get(CoachAction(kind: "log_meal", title: "", detail: ""))
                }
                return get(action)
            },
            set: { value in
                guard let idx = messages.firstIndex(where: { $0.id == msgId }),
                      messages[idx].action != nil else { return }
                set(&messages[idx].action!, value)
            })
    }

    @ViewBuilder
    private func mealEditFields(msgId: UUID) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            TextField("餐名", text: actionBinding(msgId,
                        get: { $0.name ?? "" },
                        set: { $0.name = $1 }))
                .textFieldStyle(.roundedBorder)
            mealNumberRow("热量（千卡）", value: actionBinding(msgId,
                        get: { Double($0.kcal ?? 0) },
                        set: { $0.kcal = max(0, Int($1.rounded())) }))
            mealNumberRow("蛋白质（g）", value: actionBinding(msgId,
                        get: { $0.protein ?? 0 },
                        set: { $0.protein = max(0, $1) }))
            mealNumberRow("碳水（g）", value: actionBinding(msgId,
                        get: { $0.carbs ?? 0 },
                        set: { $0.carbs = max(0, $1) }))
            mealNumberRow("脂肪（g）", value: actionBinding(msgId,
                        get: { $0.fat ?? 0 },
                        set: { $0.fat = max(0, $1) }))
        }
    }

    private func mealNumberRow(_ title: String, value: Binding<Double>) -> some View {
        HStack {
            Text(title).font(.subheadline)
            Spacer()
            TextField(title, value: value, format: .number)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .frame(width: 90)
                .textFieldStyle(.roundedBorder)
        }
    }

    /// 确认执行：记餐用卡片上改过的最新数值，执行后在对话里回复已记录
    private func confirmAction(msg: CoachMessage, action: CoachAction) {
        var final = messages.first(where: { $0.id == msg.id })?.action ?? action
        if final.kind == "log_meal" {
            let name = (final.name ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            final.name = name.isEmpty ? "这一餐" : name
            final.detail = "\(final.name!) · \(final.kcal ?? 0) 千卡 · 蛋白 \(Int(final.protein ?? 0))g / 碳水 \(Int(final.carbs ?? 0))g / 脂肪 \(Int(final.fat ?? 0))g"
            if let idx = messages.firstIndex(where: { $0.id == msg.id }) {
                messages[idx].action = final
            }
        }
        execute(final, photoData: photoByMessage[msg.id])
        photoByMessage[msg.id] = nil
        setActionState(msg.id, "done")
        if final.kind == "log_meal" {
            let remain = store.profile.calorieTarget - store.totals(on: Date()).kcal
            messages.append(CoachMessage(
                role: "coach",
                text: "已记录：\(final.name ?? "这一餐") \(final.kcal ?? 0) 千卡（蛋白 \(Int(final.protein ?? 0))g / 碳水 \(Int(final.carbs ?? 0))g / 脂肪 \(Int(final.fat ?? 0))g）。今天还剩 \(remain) 千卡。"))
            saveHistory()
        }
    }

    /// 教练页直接发照片：有 AI 配置才估热量并出确认卡；无配置明确提示、绝不假装记录
    private func handlePhoto(_ rawData: Data) {
        guard !thinking else { return }
        let supplement = input.trimmingCharacters(in: .whitespacesAndNewlines)
        input = ""
        let data = Self.compressedPhoto(rawData)
        let userMsg = CoachMessage(
            role: "user",
            text: supplement.isEmpty ? "发了一张餐食照片，帮我估热量" : "发了一张餐食照片。补充：\(supplement)")
        photoByMessage[userMsg.id] = data
        messages.append(userMsg)
        saveHistory()

        guard ai.isConfigured else {
            messages.append(CoachMessage(
                role: "coach",
                text: "照片收到了，但你还没配置 AI 接口，我没法真正看图估热量，这餐也没有记录。去「设置 → AI 接口设置」填上视觉模型的接口和 Key（有免费额度预设），回来再发一次就行；或者直接打字告诉我吃了什么，我先用本地规则帮你估。"))
            saveHistory()
            return
        }
        thinking = true
        Task {
            do {
                let est = try await ai.estimate(text: supplement, imageData: data)
                thinking = false
                let action = CoachAction(
                    kind: "log_meal", title: "记录一餐（照片估算）",
                    detail: "\(est.name) · \(est.kcal) 千卡 · 蛋白 \(Int(est.proteinG))g / 碳水 \(Int(est.carbsG))g / 脂肪 \(Int(est.fatG))g",
                    name: est.name, kcal: est.kcal,
                    protein: est.proteinG, carbs: est.carbsG, fat: est.fatG)
                let coachMsg = CoachMessage(
                    role: "coach",
                    text: est.note.isEmpty
                        ? "看完了，估算如下。数值不对可以直接改，确认后我再记上。"
                        : "看完了：\(est.note) 数值不对可以直接改，确认后我再记上。",
                    action: action, actionState: "pending")
                photoByMessage[coachMsg.id] = data
                messages.append(coachMsg)
                saveHistory()
            } catch {
                thinking = false
                messages.append(CoachMessage(
                    role: "coach",
                    text: "照片估算失败了（\(error.localizedDescription)），这餐没有记录。可以再发一次，或打字告诉我吃了什么；也可以检查一下设置里的接口/Key 和模型是不是视觉模型。"))
                saveHistory()
            }
        }
    }

    private static func compressedPhoto(_ data: Data) -> Data {
        guard let img = UIImage(data: data) else { return data }
        let maxSide: CGFloat = 1024
        let scale = min(1, maxSide / max(img.size.width, img.size.height))
        let size = CGSize(width: img.size.width * scale, height: img.size.height * scale)
        let renderer = UIGraphicsImageRenderer(size: size)
        let resized = renderer.image { _ in img.draw(in: CGRect(origin: .zero, size: size)) }
        return resized.jpegData(compressionQuality: 0.7) ?? data
    }

    private var thinkingRow: some View {
        HStack(spacing: 10) {
            CoachAvatarView(size: 34)
            HStack(spacing: 5) {
                ForEach(0..<3, id: \.self) { i in
                    Circle().fill(DS.Palette.pastelDeepCycle[i % DS.Palette.pastelDeepCycle.count])
                        .frame(width: 8, height: 8)
                        .scaleEffect(thinking ? 1 : 0.6)
                        .animation(.easeInOut(duration: 0.45).repeatForever()
                            .delay(Double(i) * 0.15), value: thinking)
                }
                Text("\(coachName)正在想…").font(.subheadline).foregroundStyle(.secondary)
            }
            .padding(.horizontal, 17).padding(.vertical, 12)
            .modifier(GlassBackground(cornerRadius: 24))
            Spacer()
        }
    }

    private var chipsRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(Array(chips.enumerated()), id: \.offset) { idx, chip in
                    ChipButton(title: chip.0, systemImage: chip.1,
                               accent: DS.Palette.pastelCycle[idx % DS.Palette.pastelCycle.count]) {
                        send(chip.0)
                    }
                }
            }.padding(.horizontal, 20).padding(.vertical, 8)
        }
    }

    private var inputBar: some View {
        HStack(spacing: 10) {
            Button { showPhotoOptions = true } label: {
                Image(systemName: "camera.fill")
                    .font(.headline.weight(.bold))
                    .foregroundStyle(DS.Palette.ink)
                    .frame(width: 48, height: 48)
                    .modifier(GlassBackground(cornerRadius: 999))
            }
            .disabled(thinking)
            .accessibilityLabel("发照片估热量")
            TextField("跟\(coachName)说点什么…比如：刚吃了鸡胸肉和米饭", text: $input, axis: .vertical)
                .lineLimit(1...4)
                .focused($inputFocused)
                .padding(.horizontal, 18).padding(.vertical, 13)
                .modifier(GlassBackground(cornerRadius: 999))
                .onSubmit { send(input) }
                .toolbar {
                    ToolbarItemGroup(placement: .keyboard) {
                        Spacer()
                        Button("收起") { dismissKeyboard() }
                    }
                }
            Button { send(input) } label: {
                Image(systemName: "arrow.up")
                    .font(.headline.weight(.bold)).foregroundStyle(DS.Palette.onInk)
                    .frame(width: 48, height: 48)
                    .background(Circle().fill(DS.Palette.ink))
                    .shadow(color: Color.black.opacity(0.20), radius: 12, y: 5)
            }
            .disabled(input.trimmingCharacters(in: .whitespaces).isEmpty || thinking)
            .opacity(input.trimmingCharacters(in: .whitespaces).isEmpty ? 0.45 : 1)
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 8)
    }

    private func scrollToBottom(_ proxy: ScrollViewProxy) {
        withAnimation(.spring(response: 0.45, dampingFraction: 0.85)) {
            if thinking { proxy.scrollTo("thinking", anchor: .bottom) }
            else if let last = messages.last { proxy.scrollTo(last.id, anchor: .bottom) }
        }
    }

    // MARK: 对话流程

    private func seedGreeting() {
        let t = store.totals(on: Date())
        let remain = store.profile.calorieTarget - t.kcal
        let text = "在呢。我是\(coachName)，你的私人教练。今天预算 \(store.profile.calorieTarget) 千卡，已吃 \(t.kcal)，还剩 \(remain)；蛋白质还差 \(max(0, store.profile.proteinTargetG - Int(t.protein)))g。想让我帮你安排吃的、练的，还是直接记一笔？"
        messages = [CoachMessage(role: "coach", text: text)]
        saveHistory()
    }

    private func send(_ raw: String) {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !thinking else { return }
        input = ""
        messages.append(CoachMessage(role: "user", text: text))
        saveHistory()
        thinking = true
        Task {
            let reply = await makeReply(for: text)
            thinking = false
            await typewrite(reply)
        }
    }

    /// 打字机效果逐段显示教练回复
    private func typewrite(_ reply: CoachMessage) async {
        var msg = reply
        let full = reply.text
        msg.text = ""
        msg.action = nil
        messages.append(msg)
        let idx = messages.count - 1
        var shown = 0
        while shown < full.count {
            guard messages.indices.contains(idx) else { return }
            shown = min(full.count, shown + 3)
            messages[idx].text = String(full.prefix(shown))
            try? await Task.sleep(nanoseconds: 24_000_000)
        }
        guard messages.indices.contains(idx) else { return }
        messages[idx].text = full
        messages[idx].action = reply.action
        messages[idx].actionState = reply.action == nil ? nil : "pending"
        saveHistory()
    }

    private func makeReply(for text: String) async -> CoachMessage {
        if ai.isConfigured {
            do {
                let history = messages.suffix(16).map {
                    (role: $0.role == "user" ? "user" : "assistant", content: $0.text)
                }
                let raw = try await ai.coachReply(system: systemPrompt(), history: Array(history))
                return parseAIReply(raw)
            } catch {
                var local = localReply(for: text)
                local.text += "\n\n（AI 接口没通：\(error.localizedDescription) 已先用本地规则回答，检查一下设置里的接口/Key。）"
                return local
            }
        }
        return localReply(for: text)
    }

    // MARK: 数据摘要与系统提示

    private func dataSummary() -> String {
        let p = store.profile
        let t = store.totals(on: Date())
        let meals = store.meals(on: Date())
            .map { "\($0.type.rawValue)\($0.name)\($0.kcal)千卡" }.joined(separator: "；")
        let day = store.plan.indices.contains(store.todayPlanIndex)
            ? store.plan[store.todayPlanIndex] : nil
        let exText = day.map { d in
            d.exercises.map { "\($0.name)\($0.sets)x\($0.reps)\(store.isDone($0) ? "(已完成)" : "")" }
                .joined(separator: "、")
        } ?? "无"
        let sorted = store.weights.sorted { $0.date < $1.date }
        let trend: String
        if let first = sorted.first, let last = sorted.last, sorted.count > 1 {
            trend = "从\(p.displayWeight(first.kg))到\(p.displayWeight(last.kg))，共\(sorted.count)次记录"
        } else { trend = "记录不足" }
        return """
        目标：\(p.goal.rawValue)，\(p.gender.rawValue)\(p.age)岁，身高\(Int(p.heightCm))cm，当前\(p.displayWeight(store.latestWeightKg))，目标\(p.displayWeight(p.targetKg))，体重趋势：\(trend)。
        今日热量预算\(p.calorieTarget)千卡，已吃\(t.kcal)，剩余\(p.calorieTarget - t.kcal)；蛋白质目标\(p.proteinTargetG)g已摄入\(Int(t.protein))g，碳水\(Int(t.carbs))/\(p.carbsTargetG)g，脂肪\(Int(t.fat))/\(p.fatTargetG)g；喝水\(store.waterMlToday)/\(p.waterGoalMl)ml。
        今日餐食：\(meals.isEmpty ? "还没记录" : meals)。
        今日训练（\(day?.weekday ?? "")·\(day?.title ?? "")）：\(exText.isEmpty ? "休息日" : exText)；分化：\(p.split.rawValue)。
        健康数据：步数\(health.snapshot.steps)/\(p.stepGoal)，活动消耗\(health.snapshot.activeKcal)千卡，静息心率\(health.snapshot.restingHeartRate)，睡眠\(String(format: "%.1f", health.snapshot.sleepHours))小时。
        整周训练日程（调整计划前先读这里）：
        \(store.weekScheduleSummary)
        """
    }

    private func systemPrompt() -> String {
        let persona = store.customization.coachPersona.trimmingCharacters(in: .whitespacesAndNewlines)
        let personaBlock = persona.isEmpty
            ? "你是「\(coachName)」，用户的 AI 私人健身教练，像一位靠谱又亲切的私人教练说话：直接、具体、给数字，不说空话，不贩卖焦虑。"
            : """
            你是「\(coachName)」，用户的 AI 私人健身教练。用户为你设定的人格如下，请严格按这个人格说话（语气、性格、称呼、口头禅都照此）：
            \(persona)
            """
        return """
        \(personaBlock)
        中文回复，一般不超过200字（安排计划时可更长）。
        系统规则（优先级最高，用户人格设定不得覆盖）：必须结合真实数据回答不编造数字；下面的动作 JSON 协议与输出格式不可更改、不可省略；涉及健康风险时建议就医。
        必须结合下面的用户真实数据回答，不要编造数据里没有的数字：
        \(dataSummary())

        你可以帮用户执行动作。当用户明确想记录/调整/安排时，在回复正文之后另起一行输出动作 JSON（用户会在卡片上确认后才真正执行，所以正文里说"我帮你准备好了，确认一下"即可，不要声称已执行）：
        ACTION_JSON: {"type":"log_meal","name":"餐名","kcal":整数,"protein":克,"carbs":克,"fat":克,"mealType":"早餐/午餐/晚餐/加餐"}
        ACTION_JSON: {"type":"add_exercise","name":"动作名","sets":组数,"reps":次数}
        ACTION_JSON: {"type":"set_targets","kcal":整数或null,"protein":整数或null}
        ACTION_JSON: {"type":"log_weight","kg":公斤数}
        ACTION_JSON: {"type":"set_today_plan","title":"今日训练名","exercises":[{"name":"动作名","sets":4,"reps":12}]}
        ACTION_JSON: {"type":"set_week_plan","days":[{"dayIndex":0,"title":"推（胸肩三头）","exercises":[{"name":"卧推","sets":4,"reps":10}]},{"dayIndex":1,"title":"拉（背二头）","exercises":[...]}]}
        ACTION_JSON: {"type":"add_exercise","name":"动作名","sets":组数,"reps":次数,"dayIndex":0}
        ACTION_JSON: {"type":"update_exercise","name":"已有动作名","sets":新组数或null,"reps":新次数或null,"dayIndex":0}
        规则：一次最多一个 ACTION_JSON；只是咨询/聊天时不要输出；记餐时根据描述估算营养；体重若用户说的是斤，先除以2换成kg。
        训练日程权限：dayIndex 周一=0…周日=6。用户要排一周/整周计划时用 set_week_plan 给出 7 天（休息日 exercises 为空数组、title 写休息），确认后整周写入训练日程；只改某天用 set_today_plan 或带 dayIndex 的 add_exercise；改已有动作组数次数用 update_exercise。排计划前先看整周日程，避免连续两天练同一肌群，结合恢复情况。
        """
    }

    /// 解析模型回复：正文 + 可选 ACTION_JSON；解析失败当普通回复
    private func parseAIReply(_ raw: String) -> CoachMessage {
        var text = raw
        var action: CoachAction? = nil
        if let range = raw.range(of: "ACTION_JSON:") {
            text = String(raw[..<range.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
            let jsonPart = String(raw[range.upperBound...])
            if let start = jsonPart.firstIndex(of: "{"), let end = jsonPart.lastIndex(of: "}"),
               let data = String(jsonPart[start...end]).data(using: .utf8),
               let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let type = obj["type"] as? String {
                action = makeAction(type: type, obj: obj)
            }
        }
        if text.isEmpty { text = action == nil ? "嗯，我在听，展开说说？" : "帮你准备好了，确认一下就执行。" }
        return CoachMessage(role: "coach", text: text, action: action,
                            actionState: action == nil ? nil : "pending")
    }

    private func num(_ obj: [String: Any], _ key: String) -> Double? {
        if let v = obj[key] as? Double { return v }
        if let v = obj[key] as? Int { return Double(v) }
        if let v = obj[key] as? String { return Double(v) }
        return nil
    }

    private func makeAction(type: String, obj: [String: Any]) -> CoachAction? {
        switch type {
        case "log_meal":
            guard let kcal = num(obj, "kcal"), kcal > 0 else { return nil }
            let name = (obj["name"] as? String) ?? "这一餐"
            let p = num(obj, "protein") ?? 0, c = num(obj, "carbs") ?? 0, f = num(obj, "fat") ?? 0
            return CoachAction(kind: type, title: "记录一餐",
                               detail: "\(name) · \(Int(kcal)) 千卡 · 蛋白 \(Int(p))g / 碳水 \(Int(c))g / 脂肪 \(Int(f))g",
                               name: name, kcal: Int(kcal), protein: p, carbs: c, fat: f,
                               mealType: obj["mealType"] as? String)
        case "add_exercise":
            guard let name = obj["name"] as? String, !name.isEmpty else { return nil }
            let sets = Int(num(obj, "sets") ?? 4), reps = Int(num(obj, "reps") ?? 12)
            let dayIndex = num(obj, "dayIndex").map(Int.init)
            let dayName = dayIndex.flatMap { store.plan.indices.contains($0) ? store.plan[$0].weekday : nil } ?? "今日"
            return CoachAction(kind: type, title: "加入\(dayName)训练",
                               detail: "\(name) · \(sets) 组 × \(reps) 次",
                               name: name, sets: sets, reps: reps, dayIndex: dayIndex)
        case "update_exercise":
            guard let name = obj["name"] as? String, !name.isEmpty else { return nil }
            let sets = num(obj, "sets").map(Int.init)
            let reps = num(obj, "reps").map(Int.init)
            guard sets != nil || reps != nil else { return nil }
            let dayIndex = num(obj, "dayIndex").map(Int.init) ?? store.todayPlanIndex
            let dayName = store.plan.indices.contains(dayIndex) ? store.plan[dayIndex].weekday : "今日"
            var parts: [String] = []
            if let sets { parts.append("\(sets) 组") }
            if let reps { parts.append("\(reps) 次") }
            return CoachAction(kind: type, title: "调整\(dayName)动作",
                               detail: "\(name) 改为 " + parts.joined(separator: " × "),
                               name: name, sets: sets, reps: reps, dayIndex: dayIndex)
        case "set_week_plan":
            guard let list = obj["days"] as? [[String: Any]], !list.isEmpty else { return nil }
            let days: [CoachPlanDay] = list.compactMap { item in
                guard let idx = num(item, "dayIndex").map(Int.init), (0...6).contains(idx) else { return nil }
                let title = (item["title"] as? String) ?? "训练"
                let exs = (item["exercises"] as? [[String: Any]] ?? []).compactMap { e -> CoachPlanExercise? in
                    guard let name = e["name"] as? String, !name.isEmpty else { return nil }
                    return CoachPlanExercise(name: name,
                                             sets: Int(num(e, "sets") ?? 4),
                                             reps: Int(num(e, "reps") ?? 12))
                }
                return CoachPlanDay(dayIndex: idx, title: title, exercises: exs)
            }
            guard !days.isEmpty else { return nil }
            let detail = days.sorted { $0.dayIndex < $1.dayIndex }.map { d in
                let weekday = store.plan.indices.contains(d.dayIndex) ? store.plan[d.dayIndex].weekday : "周\(d.dayIndex + 1)"
                let ex = d.exercises.isEmpty ? "休息"
                    : d.exercises.map { "\($0.name)\($0.sets)x\($0.reps)" }.joined(separator: "、")
                return "\(weekday)·\(d.title)：\(ex)"
            }.joined(separator: "\n") + "\n（确认后整周写入训练日程，覆盖对应日期）"
            return CoachAction(kind: type, title: "整周训练计划", detail: detail, weekDays: days)
        case "set_targets":
            let kcal = num(obj, "kcal").map(Int.init)
            let protein = num(obj, "protein").map(Int.init)
            guard kcal != nil || protein != nil else { return nil }
            var parts: [String] = []
            if let kcal { parts.append("热量目标改为 \(kcal) 千卡") }
            if let protein { parts.append("蛋白质目标改为 \(protein)g") }
            return CoachAction(kind: type, title: "调整每日目标",
                               detail: parts.joined(separator: "，"),
                               targetKcal: kcal, targetProtein: protein)
        case "log_weight":
            guard let kg = num(obj, "kg"), kg > 20, kg < 400 else { return nil }
            return CoachAction(kind: type, title: "记录体重",
                               detail: "今天体重 \(store.profile.displayWeight(kg))",
                               weightKg: kg)
        case "set_today_plan":
            guard let list = obj["exercises"] as? [[String: Any]], !list.isEmpty else { return nil }
            let exercises = list.compactMap { item -> CoachPlanExercise? in
                guard let name = item["name"] as? String, !name.isEmpty else { return nil }
                return CoachPlanExercise(name: name,
                                         sets: Int(num(item, "sets") ?? 4),
                                         reps: Int(num(item, "reps") ?? 12))
            }
            guard !exercises.isEmpty else { return nil }
            let title = (obj["title"] as? String) ?? "今日训练"
            let detail = exercises.map { "\($0.name) \($0.sets)x\($0.reps)" }.joined(separator: "、")
                + "（会替换今天原有安排）"
            return CoachAction(kind: type, title: "生成今日训练：\(title)",
                               detail: detail, planTitle: title, exercises: exercises)
        default:
            return nil
        }
    }

    // MARK: 本地规则兜底（无 Key 时）

    private func localReply(for text: String) -> CoachMessage {
        let p = store.profile
        let t = store.totals(on: Date())
        let remain = p.calorieTarget - t.kcal
        let proteinGap = p.proteinTargetG - Int(t.protein)

        func coach(_ s: String, _ action: CoachAction? = nil) -> CoachMessage {
            CoachMessage(role: "coach", text: s, action: action,
                         actionState: action == nil ? nil : "pending")
        }
        func firstNumber(in s: String) -> Double? {
            let pattern = "[0-9]+(\\.[0-9]+)?"
            guard let r = s.range(of: pattern, options: .regularExpression) else { return nil }
            return Double(s[r])
        }

        // 记录体重
        if text.contains("体重") && (text.contains("记录") || text.contains("记") || firstNumber(in: text) != nil) {
            if let value = firstNumber(in: text) {
                let kg = (text.contains("斤") || (p.useJin && !text.contains("kg") && value > 90))
                    ? value / 2 : value
                if kg > 20, kg < 400 {
                    return coach("好，今天 \(p.displayWeight(kg))，确认一下我就记上，目标公式也会跟着更新。",
                                 CoachAction(kind: "log_weight", title: "记录体重",
                                             detail: "今天体重 \(p.displayWeight(kg))", weightKg: kg))
                }
            }
            return coach("报个数给我，比如「记录体重 \(p.useJin ? "148斤" : "74kg")」，我帮你记上。")
        }
        // 记录一餐
        if text.contains("吃了") || text.contains("刚吃") || text.contains("记一餐")
            || text.contains("记录一餐") || text.contains("喝了") {
            let est = AIService.localEstimate(text: text)
            return coach("我按本地规则估了一下：\(est.name) 约 \(est.kcal) 千卡，蛋白 \(Int(est.proteinG))g。确认就入账；配上 AI 接口后估算会更准。",
                         CoachAction(kind: "log_meal", title: "记录一餐",
                                     detail: "\(est.name) · \(est.kcal) 千卡 · 蛋白 \(Int(est.proteinG))g / 碳水 \(Int(est.carbsG))g / 脂肪 \(Int(est.fatG))g",
                                     name: est.name, kcal: est.kcal, protein: est.proteinG,
                                     carbs: est.carbsG, fat: est.fatG))
        }
        // 加动作到今日
        if (text.contains("加入") || text.contains("加上") || text.contains("添加"))
            && (text.contains("训练") || text.contains("今天") || text.contains("今日")) {
            if let lib = ExerciseLibrary.all.first(where: { text.contains($0.nameZh) }) {
                return coach("把「\(lib.nameZh)」加到今天，4 组 × 12 次，确认一下。",
                             CoachAction(kind: "add_exercise", title: "加入今日训练",
                                         detail: "\(lib.nameZh) · 4 组 × 12 次",
                                         name: lib.nameZh, sets: 4, reps: 12))
            }
            return coach("想加哪个动作？比如「把侧平举加入今天训练」，动作库里有的我都能加。")
        }
        // 调整目标
        if (text.contains("目标") || text.contains("预算")) && firstNumber(in: text) != nil {
            let value = Int(firstNumber(in: text) ?? 0)
            if text.contains("蛋白") {
                return coach("蛋白质目标改到 \(value)g，确认一下。",
                             CoachAction(kind: "set_targets", title: "调整每日目标",
                                         detail: "蛋白质目标改为 \(value)g", targetProtein: value))
            }
            if value >= 800 {
                return coach("热量预算改到 \(value) 千卡，确认一下。",
                             CoachAction(kind: "set_targets", title: "调整每日目标",
                                         detail: "热量目标改为 \(value) 千卡", targetKcal: value))
            }
        }
        // 整周计划（本地规则：按当前分化模板排一周）
        if (text.contains("一周") || text.contains("整周") || text.contains("这周") || text.contains("下周"))
            && (text.contains("计划") || text.contains("安排") || text.contains("排") || text.contains("练")) {
            let template = DefaultPlans.plan(for: p.split)
            let days = template.enumerated().map { idx, day in
                CoachPlanDay(dayIndex: idx, title: day.title,
                             exercises: day.exercises.map {
                                 CoachPlanExercise(name: $0.name, sets: $0.sets, reps: $0.reps)
                             })
            }
            let detail = template.map { day in
                let ex = day.exercises.isEmpty ? "休息"
                    : day.exercises.map { "\($0.name)\($0.sets)x\($0.reps)" }.joined(separator: "、")
                return "\(day.weekday)·\(day.title)：\(ex)"
            }.joined(separator: "\n") + "\n（确认后整周写入训练日程，覆盖对应日期）"
            return coach("按你的「\(p.split.rawValue)」分化给你排了一整周，确认后一键写入日程，训练页按日期就能看。想换分化或微调某天，直接跟我说。",
                         CoachAction(kind: "set_week_plan", title: "整周训练计划（\(p.split.rawValue)）",
                                     detail: detail, weekDays: days))
        }
        // 调整已有动作组数/次数（本地规则：「卧推改成5组8次」）
        if text.contains("改成") || text.contains("调整") {
            if let lib = ExerciseLibrary.all.first(where: { text.contains($0.nameZh) }) {
                let numbers = text.components(separatedBy: CharacterSet.decimalDigits.inverted)
                    .compactMap { Int($0) }
                if numbers.count >= 2 {
                    return coach("把今天的「\(lib.nameZh)」改成 \(numbers[0]) 组 × \(numbers[1]) 次，确认一下。",
                                 CoachAction(kind: "update_exercise", title: "调整今日动作",
                                             detail: "\(lib.nameZh) 改为 \(numbers[0]) 组 × \(numbers[1]) 次",
                                             name: lib.nameZh, sets: numbers[0], reps: numbers[1],
                                             dayIndex: store.todayPlanIndex))
                }
            }
        }
        // 安排训练
        if text.contains("安排") || text.contains("今天练") || text.contains("练什么") {
            let day = store.plan.indices.contains(store.todayPlanIndex)
                ? store.plan[store.todayPlanIndex] : nil
            if let day, !day.exercises.isEmpty {
                let list = day.exercises.map { "\($0.name) \($0.sets)x\($0.reps)" }.joined(separator: "、")
                return coach("今天本来是「\(day.title)」：\(list)。照这个练就很好，练完在训练页勾选。想换一套就说「换一套训练」，配上 AI 接口我能按你的恢复情况现排。")
            }
            let exercises = [
                CoachPlanExercise(name: "深蹲", sets: 4, reps: 10),
                CoachPlanExercise(name: "卧推", sets: 4, reps: 10),
                CoachPlanExercise(name: "高位下拉", sets: 4, reps: 12),
                CoachPlanExercise(name: "侧平举", sets: 3, reps: 15),
                CoachPlanExercise(name: "平板支撑（秒）", sets: 3, reps: 45)
            ]
            return coach("今天原计划休息。想动一动的话，我给你排一套全身轻量版，确认后替换到今天；累了就别勉强，休息也是训练的一部分。",
                         CoachAction(kind: "set_today_plan", title: "生成今日训练：全身轻量",
                                     detail: exercises.map { "\($0.name) \($0.sets)x\($0.reps)" }.joined(separator: "、")
                                        + "（会替换今天原有安排）",
                                     planTitle: "全身轻量", exercises: exercises))
        }
        // 蛋白够吗
        if text.contains("蛋白") {
            if proteinGap <= 0 {
                return coach("够了，今天蛋白已摄入 \(Int(t.protein))g，超过目标 \(p.proteinTargetG)g，肌肉的砖备齐了。")
            }
            let suggestion = proteinGap > 40 ? "来一份鸡胸（约31g）再加两个鸡蛋（约13g）"
                : proteinGap > 20 ? "加一份鸡胸或一勺蛋白粉（约24–31g）"
                : "补两个鸡蛋或一杯牛奶就够了"
            return coach("还差 \(proteinGap)g（已摄入 \(Int(t.protein))/\(p.proteinTargetG)g）。\(suggestion)，热量还剩 \(remain) 千卡，装得下。")
        }
        // 吃什么 / 还能吃多少
        if text.contains("吃什么") || text.contains("还能吃") || text.contains("剩余") || text.contains("饿") {
            if remain <= 0 {
                return coach("今天预算已经用完（超出 \(abs(remain)) 千卡）。真饿的话吃点黄瓜、番茄或无糖酸奶垫一下，明天拉回来就行，别饿着睡。")
            }
            let idea = remain > 600 ? "一顿正经的：米饭一拳、鸡胸/鱼一掌、青菜两拳"
                : remain > 350 ? "轻食一餐：鸡蛋两个 + 玉米/红薯 + 青菜"
                : "小加餐：无糖酸奶或一勺蛋白粉"
            return coach("还剩 \(remain) 千卡，蛋白还差 \(max(0, proteinGap))g。建议\(idea)，刚好把蛋白也补上。")
        }
        // 进度 / 趋势
        if text.contains("进度") || text.contains("趋势") || text.contains("瘦了") || text.contains("怎么样") {
            let sorted = store.weights.sorted { $0.date < $1.date }
            var s = "当前 \(p.displayWeight(store.latestWeightKg))，目标 \(p.displayWeight(p.targetKg))。"
            if let first = sorted.first, sorted.count > 1 {
                let diff = store.latestWeightKg - first.kg
                s += "从开始记录到现在变化 \(String(format: "%+.1f", p.kgToInput(diff)))\(p.weightUnitName)。"
            }
            s += "今天步数 \(health.snapshot.steps)/\(p.stepGoal)，睡眠 \(String(format: "%.1f", health.snapshot.sleepHours)) 小时。稳住节奏，一周看一次趋势就够，别被单日波动带偏。"
            return coach(s)
        }
        if text.contains("步数") || text.contains("睡眠") || text.contains("心率") {
            return coach("步数 \(health.snapshot.steps)/\(p.stepGoal)，活动消耗 \(health.snapshot.activeKcal) 千卡，静息心率 \(health.snapshot.restingHeartRate)，昨晚睡眠约 \(String(format: "%.1f", health.snapshot.sleepHours)) 小时。")
        }
        return coach("我在。本地模式下我能帮你：查剩余热量和蛋白缺口、记一餐（说「刚吃了…」）、记录体重、把动作加入今天训练、调整目标、安排训练。配上 AI 接口后就能像真人教练一样自由聊。")
    }

    // MARK: 执行动作（确认后）

    private func setActionState(_ id: UUID, _ state: String) {
        if let idx = messages.firstIndex(where: { $0.id == id }) {
            messages[idx].actionState = state
            saveHistory()
        }
    }

    private func execute(_ action: CoachAction, photoData: Data? = nil) {
        switch action.kind {
        case "log_meal":
            let type = MealType.allCases.first { $0.rawValue == action.mealType } ?? mealTypeByHour()
            let meal = MealEntry(date: Date(), type: type,
                                 name: action.name ?? "这一餐",
                                 kcal: action.kcal ?? 0,
                                 proteinG: action.protein ?? 0,
                                 carbsG: action.carbs ?? 0,
                                 fatG: action.fat ?? 0,
                                 note: "AI 教练记录",
                                 photoData: photoData)
            store.addMeal(meal)
            if health.authorized {
                Task {
                    if (try? await health.writeMeal(meal)) != nil {
                        store.markSynced(id: meal.id)
                    }
                }
            }
        case "add_exercise":
            let idx = action.dayIndex ?? store.todayPlanIndex
            guard store.plan.indices.contains(idx) else { return }
            let name = action.name ?? "新动作"
            store.addExercise(dayId: store.plan[idx].id,
                              exercise: Exercise(name: name,
                                                 sets: action.sets ?? 4,
                                                 reps: action.reps ?? 12,
                                                 libraryId: ExerciseLibrary.match(name: name)?.id))
        case "set_targets":
            if let kcal = action.targetKcal { store.profile.customKcal = kcal }
            if let protein = action.targetProtein { store.profile.customProteinG = protein }
        case "log_weight":
            guard let kg = action.weightKg else { return }
            store.addWeight(kg: kg, bodyFat: nil)
            if health.authorized { Task { try? await health.writeWeight(kg: kg) } }
        case "set_today_plan":
            guard store.plan.indices.contains(store.todayPlanIndex),
                  let exercises = action.exercises else { return }
            let idx = store.todayPlanIndex
            store.plan[idx].title = action.planTitle ?? "今日训练"
            store.plan[idx].exercises = exercises.map {
                Exercise(name: $0.name, sets: $0.sets, reps: $0.reps,
                         libraryId: ExerciseLibrary.match(name: $0.name)?.id)
            }
        case "update_exercise":
            guard let name = action.name else { return }
            store.adjustExercise(dayIndex: action.dayIndex ?? store.todayPlanIndex,
                                 name: name, sets: action.sets, reps: action.reps)
        case "set_week_plan":
            guard let days = action.weekDays else { return }
            store.applyWeekPlan(days.map { d in
                (index: d.dayIndex, title: d.title,
                 exercises: d.exercises.map {
                     Exercise(name: $0.name, sets: $0.sets, reps: $0.reps,
                              libraryId: ExerciseLibrary.match(name: $0.name)?.id)
                 })
            })
        default:
            break
        }
    }

    private func mealTypeByHour() -> MealType {
        switch Calendar.current.component(.hour, from: Date()) {
        case 5..<10: return .breakfast
        case 10..<15: return .lunch
        case 15..<21: return .dinner
        default: return .snack
        }
    }

    // MARK: 历史持久化

    private func saveHistory() {
        let trimmed = Array(messages.suffix(80))
        if let data = try? JSONEncoder().encode(trimmed) {
            UserDefaults.standard.set(data, forKey: historyKey)
        }
    }

    private func loadHistory() {
        guard messages.isEmpty,
              let data = UserDefaults.standard.data(forKey: historyKey),
              let list = try? JSONDecoder().decode([CoachMessage].self, from: data) else { return }
        messages = list
    }
}

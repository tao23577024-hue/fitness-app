import SwiftUI
import PhotosUI
import UIKit

/// 设置：档案/目标预算、主题强调色、斤/kg、食物库、AI 接口（BYOK）、健康同步
struct SettingsView: View {
    @EnvironmentObject var store: AppStore
    @EnvironmentObject var health: HealthKitManager
    @State private var coachAvatarItem: PhotosPickerItem?

    /// 卡片顺序合并新卡片（如拟人小人），老存档也能排序/显隐
    private var mergedCardOrder: [String] {
        let known = TodayView.cardNames.map { $0.key }
        let order = store.customization.cardOrder.filter { known.contains($0) }
        return order + known.filter { !order.contains($0) }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    PastelBHeader(eyebrow: "Profile", title: "设置",
                               subtitle: "档案、目标、AI 接口都在这里。",
                               eyebrowColor: PastelB.orange)
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets())
                }
                Section("个人档案") {
                    Picker("性别", selection: $store.profile.gender) {
                        ForEach(Gender.allCases) { Text($0.rawValue).tag($0) }
                    }
                    Stepper("年龄：\(store.profile.age) 岁", value: $store.profile.age, in: 12...90)
                    HStack {
                        Text("身高（cm）"); Spacer()
                        TextField("身高", value: $store.profile.heightCm, format: .number)
                            .keyboardType(.decimalPad).multilineTextAlignment(.trailing).frame(width: 80)
                    }
                    Picker("目标类型", selection: $store.profile.goal) {
                        ForEach(GoalType.allCases) { Text($0.rawValue).tag($0) }
                    }
                    Picker("活动水平", selection: $store.profile.activity) {
                        ForEach(ActivityLevel.allCases) { Text($0.rawValue).tag($0) }
                    }
                    HStack {
                        Text("目标体重（\(store.profile.weightUnitName)）"); Spacer()
                        TextField("目标", value: Binding(
                            get: { store.profile.kgToInput(store.profile.targetKg) },
                            set: { store.profile.targetKg = store.profile.inputToKg($0) }),
                                  format: .number)
                            .keyboardType(.decimalPad).multilineTextAlignment(.trailing).frame(width: 80)
                    }
                }

                .listRowBackground(PastelB.cream)
                Section("每日目标预算") {
                    Text("公式目标：\(store.profile.formulaKcal) 千卡 · 蛋白质 \(store.profile.formulaProteinG)g（Mifflin-St Jeor）")
                        .font(.subheadline).foregroundStyle(.secondary)
                    Toggle("手动指定热量", isOn: Binding(
                        get: { store.profile.customKcal != nil },
                        set: { store.profile.customKcal = $0 ? store.profile.formulaKcal : nil }))
                    if store.profile.customKcal != nil {
                        Stepper("热量：\(store.profile.calorieTarget) 千卡", value: Binding(
                            get: { store.profile.calorieTarget },
                            set: { store.profile.customKcal = $0 }), in: 800...6000, step: 50)
                    }
                    Toggle("手动指定蛋白质", isOn: Binding(
                        get: { store.profile.customProteinG != nil },
                        set: { store.profile.customProteinG = $0 ? store.profile.formulaProteinG : nil }))
                    if store.profile.customProteinG != nil {
                        Stepper("蛋白质：\(store.profile.proteinTargetG)g", value: Binding(
                            get: { store.profile.proteinTargetG },
                            set: { store.profile.customProteinG = $0 }), in: 30...400, step: 5)
                    }
                    Stepper("喝水目标：\(store.profile.waterGoalMl) ml",
                            value: $store.profile.waterGoalMl, in: 500...5000, step: 250)
                    Stepper("步数目标：\(store.profile.stepGoal)",
                            value: $store.profile.stepGoal, in: 1000...30000, step: 1000)
                }

                .listRowBackground(PastelB.pink)
                Section("定制化") {
                    // 主题配色
                    VStack(alignment: .leading, spacing: 10) {
                        Text("主题配色").font(.subheadline.weight(.semibold))
                        HStack(spacing: 12) {
                            ForEach([("lime", "青柠", PastelB.mint),
                                     ("ocean", "海洋", PastelB.blue),
                                     ("sunset", "日落", PastelB.orange),
                                     ("grape", "葡萄", PastelB.purple),
                                     ("mono", "黑白", PastelB.pink)],
                                    id: \.0) { theme in
                                Button { store.customization.theme = theme.0 } label: {
                                    VStack(spacing: 4) {
                                        Circle().fill(theme.2).frame(width: 38, height: 38)
                                            .overlay(Circle().strokeBorder(
                                                store.customization.theme == theme.0
                                                    ? PastelB.ink : Color.white.opacity(0.8), lineWidth: 3))
                                            .shadow(color: Color.black.opacity(0.08), radius: 8, x: 0, y: 3)
                                        Text(theme.1).font(.caption2)
                                            .foregroundStyle(.secondary)
                                    }
                                }.buttonStyle(.plain)
                            }
                        }
                    }
                    Picker("外观", selection: $store.customization.appearance) {
                        Text("跟随系统").tag("system")
                        Text("浅色").tag("light")
                        Text("深色").tag("dark")
                    }.pickerStyle(.segmented)
                    Text("跟随系统会随 iPhone 的浅色/深色模式自动切换，也可以固定为浅色或深色。")
                        .font(.footnote).foregroundStyle(.secondary)
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: "location.fill")
                            .foregroundStyle(.secondary)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("天气自动定位").font(.subheadline.weight(.semibold))
                            Text("天气按你当前所在位置自动更新，无需手动选城市。首次使用请允许定位；若之前拒绝了，可到 iPhone「设置 → 隐私与安全性 → 定位服务」里为本 App 开启。未授权时不显示当地天气。")
                                .font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                    Picker("数据瓷砖尺寸", selection: $store.customization.tileSize) {
                        Text("小（三列）").tag("small")
                        Text("中（两列）").tag("medium")
                        Text("大（一列）").tag("large")
                    }.pickerStyle(.segmented)
                    Picker("卡片尺寸", selection: $store.customization.cardSize) {
                        Text("紧凑").tag("compact")
                        Text("标准").tag("regular")
                        Text("大").tag("large")
                    }.pickerStyle(.segmented)
                }

                .listRowBackground(PastelB.blue)
                Section {
                    ForEach(mergedCardOrder, id: \.self) { key in
                        HStack {
                            Text(TodayView.cardNames.first { $0.key == key }?.name ?? key)
                            Spacer()
                            Toggle("", isOn: Binding(
                                get: { !store.customization.hiddenCards.contains(key) },
                                set: { show in
                                    if show {
                                        store.customization.hiddenCards.removeAll { $0 == key }
                                    } else if !store.customization.hiddenCards.contains(key) {
                                        store.customization.hiddenCards.append(key)
                                    }
                                })).labelsHidden()
                        }
                    }
                    .onMove { from, to in
                        var order = mergedCardOrder
                        order.move(fromOffsets: from, toOffset: to)
                        store.customization.cardOrder = order
                    }
                } header: {
                    HStack {
                        Text("今日页卡片排序与显隐")
                        Spacer()
                        EditButton().font(.subheadline)
                    }
                } footer: {
                    Text("点「编辑」后拖动排序，开关控制显示；全部保存在本机。")
                }

                .listRowBackground(PastelB.purple)
                Section("外观与单位") {
                    HStack(spacing: 14) {
                        ForEach(AccentTheme.allCases) { theme in
                            Button { store.profile.accent = theme } label: {
                                Circle().fill(theme.color).frame(width: 38, height: 38)
                                    .overlay(Circle().strokeBorder(
                                        store.profile.accent == theme ? PastelB.ink : Color.white.opacity(0.8), lineWidth: 3))
                                    .shadow(color: Color.black.opacity(0.08), radius: 8, x: 0, y: 3)
                            }.buttonStyle(.plain)
                            .accessibilityLabel(theme.rawValue)
                        }
                    }
                    Text("当前主题：\(store.profile.accent.rawValue)")
                        .font(.subheadline).foregroundStyle(.secondary)
                    Picker("体重单位", selection: $store.profile.useJin) {
                        Text("斤").tag(true); Text("kg").tag(false)
                    }.pickerStyle(.segmented)
                }

                .listRowBackground(PastelB.orange)
                Section {
                    HStack(spacing: 14) {
                        CoachAvatarView(size: 56)
                        VStack(alignment: .leading, spacing: 6) {
                            TextField("教练名字", text: $store.customization.coachName)
                                .font(.headline)
                                .autocorrectionDisabled()
                            Text("教练界面、问候和对话里都会用这个名字。")
                                .font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                    PhotosPicker(selection: $coachAvatarItem, matching: .images) {
                        Label("更换教练头像", systemImage: "photo.on.rectangle")
                    }
                    if store.customization.coachAvatarData != nil
                        || store.customization.displayCoachName != "瑞安" {
                        Button("恢复默认名字与头像", role: .destructive) {
                            store.customization.coachName = "瑞安"
                            store.customization.coachAvatarData = nil
                            coachAvatarItem = nil
                        }
                    }
                    TextEditor(text: $store.customization.coachPersona)
                        .frame(minHeight: 110)
                        .overlay(alignment: .topLeading) {
                            if store.customization.coachPersona.isEmpty {
                                Text("自己编写教练人格：语气、性格、怎么称呼你、口头禅、严厉还是温柔……留空为默认人格。")
                                    .foregroundStyle(.secondary)
                                    .padding(.top, 8).padding(.leading, 5)
                                    .allowsHitTesting(false)
                            }
                        }
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(Array(CoachPersonaTemplates.all.enumerated()), id: \.element.name) { idx, tpl in
                                PastelBChip(title: tpl.name,
                                            selected: store.customization.coachPersona == tpl.text,
                                            color: Color.white.opacity(0.70)) {
                                    store.customization.coachPersona = tpl.text
                                }
                            }
                        }
                    }
                    if !store.customization.coachPersona.isEmpty {
                        Button("恢复默认人格", role: .destructive) {
                            store.customization.coachPersona = ""
                        }
                    }
                } header: {
                    Text("教练自定义（名字 / 头像 / 人格）")
                } footer: {
                    Text("点模板一键填入，可再改；保存后教练按这个人格说话。数据与动作执行规则由系统保证，不会被人格覆盖。")
                }

                .listRowBackground(PastelB.mint)
                Section("AI 与数据") {
                    NavigationLink("AI 接口设置（自带 Key）") { AISettingsView() }
                    NavigationLink("食物库管理") { FoodLibraryView() }
                    HStack {
                        Text("苹果健康")
                        Spacer()
                        Text(health.statusMessage).foregroundStyle(.secondary)
                        if !health.authorized {
                            Button("授权") { Task { await health.requestAuthorization() } }
                        }
                    }
                }

                .listRowBackground(PastelB.blue)
                Section("其他") {
                    HStack {
                        Text("版本")
                        Spacer()
                        Text("\(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "2.0.3")（\(Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "8")）")
                            .foregroundStyle(.secondary).monospacedDigit()
                    }
                    Button("重新填写引导档案") { store.profile.onboarded = false }
                    Text("本 App 为开源定制版，AI 思路借鉴 fud-ai（MIT，作者 Apoorv Darshan），详见仓库 THIRD_PARTY_NOTICES.md。所有数据只存本机与你的苹果健康，不上传开发者服务器。")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                .listRowBackground(PastelB.pink)
            }
            .scrollContentBackground(.hidden)
            .tint(PastelB.ink)
            .pastelBBackground()
            .navigationBarHidden(true)
            .navigationBarTitleDisplayMode(.inline)
            .onChange(of: coachAvatarItem) { _, item in
                guard let item else { return }
                Task {
                    if let data = try? await item.loadTransferable(type: Data.self) {
                        store.customization.coachAvatarData = Self.compressedAvatar(data)
                    }
                }
            }
        }
    }

    /// 头像压到最长边 512 的 JPEG 再存，避免原图撑大存档
    private static func compressedAvatar(_ data: Data) -> Data {
        guard let img = UIImage(data: data) else { return data }
        let maxSide: CGFloat = 512
        let scale = min(1, maxSide / max(img.size.width, img.size.height))
        let size = CGSize(width: img.size.width * scale, height: img.size.height * scale)
        let renderer = UIGraphicsImageRenderer(size: size)
        let resized = renderer.image { _ in img.draw(in: CGRect(origin: .zero, size: size)) }
        return resized.jpegData(compressionQuality: 0.8) ?? data
    }
}

// MARK: - AI 接口设置（BYOK）

struct AISettingsView: View {
    @EnvironmentObject var ai: AIService
    @State private var keyInput = ""
    @State private var models: [String] = []
    @State private var status = ""
    @State private var busy = false

    var body: some View {
        Form {
            Section("接口（OpenAI 兼容）") {
                TextField("接口地址，如 http://192.168.1.10:7863/v1", text: $ai.baseURL)
                    .autocapitalization(.none).autocorrectionDisabled()
                    .keyboardType(.URL)
                SecureField(ai.hasKey ? "API Key（已保存，输入可更换）" : "API Key（本地接口可留空）",
                            text: $keyInput)
                    .autocapitalization(.none).autocorrectionDisabled()
                if !keyInput.isEmpty {
                    Button("保存 Key 到钥匙串") {
                        ai.saveKey(keyInput); keyInput = ""; status = "Key 已保存到本机钥匙串"
                    }
                }
                if ai.hasKey {
                    Button("删除已保存的 Key", role: .destructive) {
                        ai.saveKey(""); status = "Key 已删除"
                    }
                }
                TextField("模型名，如 gpt-4o-mini / 本地视觉模型名", text: $ai.model)
                    .autocapitalization(.none).autocorrectionDisabled()
            }

            .listRowBackground(PastelB.cream)
            Section("连接") {
                Button(busy ? "处理中…" : "测试连接") {
                    Task { await run { try await ai.testConnection() } }
                }.disabled(busy || ai.baseURL.isEmpty)
                Button("获取模型列表") {
                    Task {
                        await run {
                            models = try await ai.fetchModels()
                            return "获取到 \(models.count) 个模型，点下方模型名即可选用"
                        }
                    }
                }.disabled(busy || ai.baseURL.isEmpty)
                ForEach(models, id: \.self) { m in
                    Button {
                        ai.model = m; status = "已选择模型：\(m)"
                    } label: {
                        HStack {
                            Text(m).foregroundStyle(.primary)
                            Spacer()
                            if ai.model == m { Image(systemName: "checkmark") }
                        }
                    }
                }
                if !status.isEmpty {
                    Text(status).font(.subheadline).foregroundStyle(.secondary)
                }
            }

            .listRowBackground(PastelB.pink)
            Section("预设：硅基流动 SiliconFlow（免费额度）") {
                Button("一键填入硅基流动接口") {
                    ai.baseURL = "https://api.siliconflow.cn/v1"
                    ai.model = "Qwen/Qwen2.5-VL-72B-Instruct"
                    status = "已填入硅基流动地址与视觉模型 Qwen/Qwen2.5-VL-72B-Instruct：在上方填入你自己的 API Key 并保存，然后测试连接 / 获取模型列表（模型以下架情况以平台在架列表为准，可在模型列表里换 Qwen VL 型号）"
                }
                Text("免费额度：到硅基流动注册账号（新用户通常赠送约 14 元余额 / 约 2000 万 token，以平台活动为准），在控制台创建 API Key 填进来即可。Qwen VL 是视觉模型，适合拍照估热量；赠送额度用完后按量计费，也很便宜。")
                    .font(.subheadline)
                Link("硅基流动控制台（注册/创建 Key）",
                     destination: URL(string: "https://cloud.siliconflow.cn")!)
            }

            .listRowBackground(PastelB.blue)
            Section("预设：阿里云百炼（免费额度）") {
                Button("一键填入阿里云百炼接口") {
                    ai.baseURL = "https://dashscope.aliyuncs.com/compatible-mode/v1"
                    ai.model = "qwen3-vl-plus"
                    status = "已填入百炼兼容地址与视觉模型 qwen3-vl-plus：在上方填入你自己的 API Key 并保存，然后测试连接 / 获取模型列表"
                }
                Text("免费额度：新用户开通阿里云百炼后自动发放免费额度（每模型约 100 万 token、90 天有效、华北 2 北京地域，以控制台为准），在百炼控制台创建 API Key 填进来即可。qwen3-vl-plus 是视觉模型，适合拍照估热量。提醒：在控制台打开「免费额度用完即停」，避免额度用完后自动转按量付费。")
                    .font(.subheadline)
                Link("阿里云百炼控制台（开通/创建 Key）",
                     destination: URL(string: "https://bailian.console.aliyun.com")!)
            }

            .listRowBackground(PastelB.purple)
            Section("预设：DeepSeek 官方") {
                Button("一键填入 DeepSeek 官方接口") {
                    ai.baseURL = "https://api.deepseek.com/v1"
                    ai.model = "deepseek-flash"
                    status = "已填入 DeepSeek 官方地址与模型 deepseek-flash：在上方填入你自己的 API Key 并保存，然后测试连接 / 获取模型列表"
                }
                Text("无需部署任何设备：在 DeepSeek 官方平台注册、充值少量金额、创建 API Key，填进来即可。deepseek-flash 支持图片输入，适合拍照估热量；按量计费、费用极低，一次估算通常只需几分钱。")
                    .font(.subheadline)
                Link("DeepSeek 开放平台（注册/充值/创建 Key）",
                     destination: URL(string: "https://platform.deepseek.com")!)
            }

            .listRowBackground(PastelB.orange)
            Section("预设：智谱 GLM 免费视觉（免费）") {
                Button("一键填入智谱 GLM 免费视觉接口") {
                    ai.baseURL = "https://open.bigmodel.cn/api/paas/v4"
                    ai.model = "glm-4.6v-flash"
                    status = "已填入智谱官方地址与模型 glm-4.6v-flash：在上方填入你自己的 API Key 并保存，然后测试连接 / 获取模型列表"
                }
                Button("切换为 glm-4v-flash") {
                    ai.baseURL = "https://open.bigmodel.cn/api/paas/v4"
                    ai.model = "glm-4v-flash"
                    status = "已切换模型为 glm-4v-flash（同为智谱 Flash 系视觉模型）"
                }
                Text("免费方案：到智谱开放平台注册并实名认证，创建 API Key 填进来即可，无需充值、无需部署任何设备。glm-4.6v-flash / glm-4v-flash 是视觉模型，适合拍照估热量；Flash 系视觉模型官方定价为免费（以智谱官方页面为准），免费档有限流，高峰时可能排队或暂时不可用。")
                    .font(.subheadline)
                Link("智谱开放平台（注册实名/创建 Key）",
                     destination: URL(string: "https://open.bigmodel.cn")!)
            }

            .listRowBackground(PastelB.mint)
            Section("预设：WorkBuddy 反代（局域网）") {
                Button("一键填入 WorkBuddy 反代地址模板") {
                    ai.baseURL = "http://电脑局域网IP:7863/v1"
                    status = "已填入模板：把「电脑局域网IP」改成你电脑的实际 IP（如 192.168.1.10），再填 Key（如反代要求）与模型名，然后测试连接 / 获取模型列表"
                }
                Text("用法：先在电脑上运行 WorkBuddy 反代项目（如 baiyea/workbuddy2api-ui），手机与电脑连同一 Wi-Fi，在上方把地址改成 http://电脑局域网IP:7863/v1，填好 Key 与模型名即可用你账号的积分跑 AI 估算与建议。")
                    .font(.subheadline)
                Link("workbuddy2api-ui 项目（GitHub）",
                     destination: URL(string: "https://github.com/baiyea/workbuddy2api-ui")!)
                Text("注意：这是非官方第三方方案，可能违反上游平台规则，存在封号、积分失效等风险；本 App 不内置反代代码、账号登录或自动签到/刷积分功能，是否使用由你自行决定并承担后果。")
                    .font(.subheadline).foregroundStyle(.orange)
            }

            .listRowBackground(PastelB.cream)
            Section("说明与风险提示") {
                Text("• 自带 Key（BYOK）：填你自己的官方 API 地址与 Key，费用与额度走你自己的账号；Key 只存本机钥匙串。")
                Text("• 局域网本地接口：电脑上跑的 OpenAI 兼容服务（如 LM Studio、Ollama 网关、自建服务）可用局域网地址，如 http://192.168.x.x:7863/v1。手机需与电脑同一 Wi-Fi，首次连接会弹「本地网络」授权，请允许；电脑防火墙也要放行端口。拍照估算需要视觉（多模态）模型。")
                Text("• 第三方反代/中转接口：本 App 不内置、不推荐任何反代或账号共享服务。如你自行填入第三方中转地址，可能违反上游服务商规则，存在封号、额度失效、数据经第三方等风险，是否使用由你自行决定并承担后果。")
                Text("• 不配置接口也能用：文字估算与每日建议自动改用本地规则，完全离线。")
            }.font(.subheadline)
            .listRowBackground(PastelB.pink)
        }
        .scrollContentBackground(.hidden)
        .tint(PastelB.ink)
        .pastelBBackground()
        .navigationTitle("AI 接口设置")
    }

    private func run(_ action: () async throws -> String) async {
        busy = true
        do { status = try await action() }
        catch { status = "失败：\(error.localizedDescription)" }
        busy = false
    }
}

// MARK: - 食物库管理

struct FoodLibraryView: View {
    @EnvironmentObject var store: AppStore
    @State private var editing: FoodItem?
    @State private var showAdd = false

    var body: some View {
        List {
            ForEach(Array(store.foods.enumerated()), id: \.element.id) { idx, food in
                Button { editing = food } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(food.name)
                                .font(.body.weight(.bold)).foregroundStyle(PastelB.ink)
                            Text("蛋白 \(food.proteinPer100g, specifier: "%.1f")g · 碳水 \(food.carbsPer100g, specifier: "%.1f")g · 脂肪 \(food.fatPer100g, specifier: "%.1f")g /100g")
                                .font(.caption).foregroundStyle(PastelB.ink.opacity(0.55))
                        }
                        Spacer()
                        Text("\(Int(food.kcalPer100g)) 千卡/100g")
                            .font(.caption.weight(.bold)).foregroundStyle(PastelB.ink)
                            .padding(.horizontal, 10).padding(.vertical, 5)
                            .background(Capsule().fill(Color.white.opacity(0.65)))
                    }
                }
                .listRowBackground(RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .fill(PastelB.color(idx)).padding(.vertical, 3).padding(.horizontal, 4))
                .listRowSeparator(.hidden)
            }
            .onDelete { offsets in store.foods.remove(atOffsets: offsets) }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .pastelBBackground()
        .navigationTitle("食物库")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { showAdd = true } label: {
                    PastelBCircleIcon(systemName: "plus", fill: PastelB.ink,
                                      iconColor: Color.white, size: 34)
                }
            }
        }
        .sheet(item: $editing) { food in
            FoodEditor(food: food) { updated in
                if let idx = store.foods.firstIndex(where: { $0.id == updated.id }) {
                    store.foods[idx] = updated
                }
            }
        }
        .sheet(isPresented: $showAdd) {
            FoodEditor(food: FoodItem(name: "", kcalPer100g: 100, proteinPer100g: 0,
                                      carbsPer100g: 0, fatPer100g: 0)) { new in
                store.foods.append(new)
            }
        }
    }
}

struct FoodEditor: View {
    @State var food: FoodItem
    var onSave: (FoodItem) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                TextField("食物名称", text: $food.name)
                numberRow("热量（千卡/100g）", $food.kcalPer100g)
                numberRow("蛋白质（g/100g）", $food.proteinPer100g)
                numberRow("碳水（g/100g）", $food.carbsPer100g)
                numberRow("脂肪（g/100g）", $food.fatPer100g)
            }
            .scrollContentBackground(.hidden)
            .tint(PastelB.ink)
            .pastelBBackground()
            .navigationTitle(food.name.isEmpty ? "添加食物" : "编辑食物")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        if food.name.isEmpty { food.name = "新食物" }
                        onSave(food); dismiss()
                    }
                }
            }
        }
    }

    private func numberRow(_ title: String, _ value: Binding<Double>) -> some View {
        HStack {
            Text(title); Spacer()
            TextField(title, value: value, format: .number)
                .keyboardType(.decimalPad).multilineTextAlignment(.trailing).frame(width: 90)
        }
    }
}

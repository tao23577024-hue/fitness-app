import SwiftUI

/// 首次引导：填档案 → Mifflin-St Jeor 自动算热量/蛋白质（可手动覆盖）
struct OnboardingView: View {
    @EnvironmentObject var store: AppStore
    @State private var draft = Profile()
    @State private var weightInput: Double = 140   // 按 useJin 显示（默认斤）
    @State private var targetInput: Double = 130
    @State private var useCustomKcal = false
    @State private var customKcal = 1800
    @State private var useCustomProtein = false
    @State private var customProtein = 120

    private var preview: Profile {
        var p = draft
        p.startKg = p.inputToKg(weightInput)
        p.targetKg = p.inputToKg(targetInput)
        p.customKcal = useCustomKcal ? customKcal : nil
        p.customProteinG = useCustomProtein ? customProtein : nil
        return p
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    CoachAvatarView(size: 72)
                        .padding(14)
                        .background(Circle().fill(PastelB.pink)
                            .shadow(color: Color.black.opacity(0.08), radius: 16, x: 0, y: 6))
                        .appearIn(0)
                    PastelBHeader(eyebrow: "Welcome", title: "先认识一下你",
                               subtitle: "填完自动算出每日热量与蛋白质目标，之后随时能在设置里改。还有一位 AI 教练陪你练。",
                               eyebrowColor: PastelB.blue).appearIn(1)

                    VStack(alignment: .leading, spacing: 14) {
                        Picker("性别", selection: $draft.gender) {
                            ForEach(Gender.allCases) { Text($0.rawValue).tag($0) }
                        }.pickerStyle(.segmented)

                        Stepper("年龄：\(draft.age) 岁", value: $draft.age, in: 12...90)
                        HStack {
                            Text("身高")
                            Spacer()
                            TextField("cm", value: $draft.heightCm, format: .number)
                                .keyboardType(.decimalPad).multilineTextAlignment(.trailing)
                                .padding(.horizontal, 12).padding(.vertical, 8).frame(width: 92)
                                .background(RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .fill(Color.white.opacity(0.80)))
                            Text("cm").foregroundStyle(PastelB.ink.opacity(0.60))
                        }
                        HStack {
                            Text("体重单位")
                            Spacer()
                            Picker("单位", selection: $draft.useJin) {
                                Text("斤").tag(true); Text("kg").tag(false)
                            }.pickerStyle(.segmented).frame(width: 130)
                                .onChange(of: draft.useJin) { _, jin in
                                    weightInput = jin ? weightInput * 2 : weightInput / 2
                                    targetInput = jin ? targetInput * 2 : targetInput / 2
                                }
                        }
                        HStack {
                            Text("当前体重"); Spacer()
                            TextField("体重", value: $weightInput, format: .number)
                                .keyboardType(.decimalPad).multilineTextAlignment(.trailing)
                                .padding(.horizontal, 12).padding(.vertical, 8).frame(width: 92)
                                .background(RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .fill(Color.white.opacity(0.80)))
                            Text(draft.weightUnitName).foregroundStyle(PastelB.ink.opacity(0.60))
                        }
                        HStack {
                            Text("目标体重"); Spacer()
                            TextField("目标", value: $targetInput, format: .number)
                                .keyboardType(.decimalPad).multilineTextAlignment(.trailing)
                                .padding(.horizontal, 12).padding(.vertical, 8).frame(width: 92)
                                .background(RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .fill(Color.white.opacity(0.80)))
                            Text(draft.weightUnitName).foregroundStyle(PastelB.ink.opacity(0.60))
                        }
                        Picker("目标类型", selection: $draft.goal) {
                            ForEach(GoalType.allCases) { Text($0.rawValue).tag($0) }
                        }.pickerStyle(.segmented)
                        Picker("活动水平", selection: $draft.activity) {
                            ForEach(ActivityLevel.allCases) { Text($0.rawValue).tag($0) }
                        }
                        Picker("训练分化", selection: $draft.split) {
                            ForEach(TrainingSplit.allCases) { Text($0.rawValue).tag($0) }
                        }
                        Text(draft.split.summary).font(.footnote)
                            .foregroundStyle(PastelB.ink.opacity(0.60))
                    }.pastelBCard(PastelB.cream).appearIn(2)

                    VStack(alignment: .leading, spacing: 12) {
                        Text("为你算出的每日目标")
                            .font(.system(size: 20, weight: .heavy, design: .rounded))
                        Text("基础代谢约 \(Int(preview.bmr.rounded())) 千卡 · 每日消耗约 \(Int(preview.tdee.rounded())) 千卡")
                            .font(.subheadline).foregroundStyle(PastelB.ink.opacity(0.60))
                        HStack(spacing: 10) {
                            PastelBStatTile(value: "\(preview.calorieTarget)", label: "千卡 / 天")
                                .pastelBCard(Color.white.opacity(0.65), padding: 14, radius: 22)
                            PastelBStatTile(value: "\(preview.proteinTargetG)g", label: "蛋白质 / 天")
                                .pastelBCard(Color.white.opacity(0.65), padding: 14, radius: 22)
                            PastelBStatTile(value: "\(preview.carbsTargetG)g", label: "碳水 / 天")
                                .pastelBCard(Color.white.opacity(0.65), padding: 14, radius: 22)
                        }
                        Toggle("手动指定热量", isOn: $useCustomKcal)
                        if useCustomKcal {
                            Stepper("热量：\(customKcal) 千卡", value: $customKcal, in: 800...6000, step: 50)
                        }
                        Toggle("手动指定蛋白质", isOn: $useCustomProtein)
                        if useCustomProtein {
                            Stepper("蛋白质：\(customProtein)g", value: $customProtein, in: 30...400, step: 5)
                        }
                        Text("公式：Mifflin-St Jeor。减脂 = 消耗−500（不低于1200），增肌 = 消耗+300，维持 = 消耗；蛋白质减脂按目标体重2.0g/kg、增肌2.0g/kg、维持1.6g/kg。仅供参考，不构成医疗建议。")
                            .font(.footnote).foregroundStyle(PastelB.ink.opacity(0.60))
                    }.pastelBCard(PastelB.pink)

                    Button {
                        var p = preview
                        p.onboarded = true
                        store.profile = p
                        store.plan = DefaultPlans.plan(for: p.split)
                        store.addWeight(kg: p.startKg, bodyFat: nil)
                    } label: {
                        Text("开始使用")
                    }.buttonStyle(PastelBPrimaryButtonStyle()).appearIn(4)
                }.padding(.horizontal, 20).padding(.bottom, 24)
            }
            .pastelBBackground()
            .tint(PastelB.ink)
            .navigationTitle("欢迎")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}

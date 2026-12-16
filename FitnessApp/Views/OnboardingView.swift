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
                    CoachAvatarView(size: 72).appearIn(0)
                    PageHeader(eyebrow: "Welcome", title: "先认识一下你，\n然后交给我。",
                               subtitle: "填完自动算出每日热量与蛋白质目标，之后随时能在设置里改。还有一位 AI 教练陪你练。",
                               accent: draft.accent.color).appearIn(1)

                    VStack(alignment: .leading, spacing: 14) {
                        Picker("性别", selection: $draft.gender) {
                            ForEach(Gender.allCases) { Text($0.rawValue).tag($0) }
                        }.pickerStyle(.segmented)

                        Stepper("年龄：\(draft.age) 岁", value: $draft.age, in: 12...90)
                        HStack {
                            Text("身高")
                            Spacer()
                            TextField("cm", value: $draft.heightCm, format: .number)
                                .keyboardType(.decimalPad).multilineTextAlignment(.trailing).frame(width: 80)
                            Text("cm").foregroundStyle(.secondary)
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
                                .keyboardType(.decimalPad).multilineTextAlignment(.trailing).frame(width: 80)
                            Text(draft.weightUnitName).foregroundStyle(.secondary)
                        }
                        HStack {
                            Text("目标体重"); Spacer()
                            TextField("目标", value: $targetInput, format: .number)
                                .keyboardType(.decimalPad).multilineTextAlignment(.trailing).frame(width: 80)
                            Text(draft.weightUnitName).foregroundStyle(.secondary)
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
                        Text(draft.split.summary).font(.footnote).foregroundStyle(.secondary)
                    }.glassCard().appearIn(2)

                    VStack(alignment: .leading, spacing: 10) {
                        Text("为你算出的每日目标").font(.headline)
                        Text("基础代谢约 \(Int(preview.bmr.rounded())) 千卡 · 每日消耗约 \(Int(preview.tdee.rounded())) 千卡")
                            .font(.subheadline).foregroundStyle(.secondary)
                        HStack {
                            VStack(alignment: .leading) {
                                Text("\(preview.calorieTarget)").font(.title.bold())
                                Text("千卡 / 天").font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            VStack(alignment: .leading) {
                                Text("\(preview.proteinTargetG)g").font(.title.bold())
                                Text("蛋白质 / 天").font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            VStack(alignment: .leading) {
                                Text("\(preview.carbsTargetG)g").font(.title.bold())
                                Text("碳水 / 天").font(.caption).foregroundStyle(.secondary)
                            }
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
                            .font(.footnote).foregroundStyle(.secondary)
                    }.glassCard()

                    Button {
                        var p = preview
                        p.onboarded = true
                        store.profile = p
                        store.plan = DefaultPlans.plan(for: p.split)
                        store.addWeight(kg: p.startKg, bodyFat: nil)
                    } label: {
                        Text("开始使用").font(.headline)
                            .frame(maxWidth: .infinity).padding(.vertical, 6)
                    }.buttonStyle(PrimaryButtonStyle(accent: draft.accent.color)).appearIn(4)
                }.padding(.horizontal, 20).padding(.bottom, 24)
            }
            .appBackground(accent: draft.accent.color)
            .navigationTitle("欢迎")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}

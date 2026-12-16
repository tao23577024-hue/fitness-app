import SwiftUI
import Charts

/// 体重趋势：记录、曲线、目标对比，同步苹果健康
struct WeightView: View {
    @EnvironmentObject var store: AppStore
    @EnvironmentObject var health: HealthKitManager
    @State private var weightInput: Double = 0
    @State private var bodyFatInput: String = ""

    private var sorted: [WeightEntry] { store.weights.sorted { $0.date < $1.date } }
    /// 起始→目标进度（无起始记录时按当前/目标粗算，仅作视觉进度）
    private var weightProgress: Double {
        let start = sorted.first?.kg ?? store.profile.startKg
        let target = store.profile.targetKg
        guard abs(start - target) > 0.1 else { return 1 }
        return min(1, max(0, (start - store.latestWeightKg) / (start - target)))
    }
    private var changeKg: Double {
        guard let first = sorted.first, let last = sorted.last, sorted.count > 1 else { return 0 }
        return last.kg - first.kg
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    PastelBHeader(eyebrow: "Body", title: "体重",
                               subtitle: "每天同一时间称，一周看一次趋势，别被单日波动带偏。",
                               eyebrowColor: PastelB.pink).appearIn(0)
                    VStack(alignment: .leading, spacing: 14) {
                        HStack {
                            Text("当前体重").font(.subheadline.weight(.semibold))
                                .foregroundStyle(PastelB.ink.opacity(0.60))
                            Spacer()
                            if sorted.count > 1 {
                                Text("\(changeKg <= 0 ? "↓" : "↑") \(String(format: "%.1f", abs(store.profile.kgToInput(changeKg))))\(store.profile.weightUnitName) · 累计")
                                    .font(.subheadline.weight(.bold)).monospacedDigit()
                                    .foregroundStyle(PastelB.ink)
                                    .padding(.horizontal, 12).padding(.vertical, 6)
                                    .background(Capsule().fill(Color.white.opacity(0.70)))
                            }
                        }
                        Text(store.profile.displayWeight(store.latestWeightKg))
                            .font(.system(size: 56, weight: .heavy, design: .rounded))
                            .kerning(-1).monospacedDigit().foregroundStyle(PastelB.ink)
                        PastelBBar(ratio: weightProgress)
                        HStack {
                            Text("目标 \(store.profile.displayWeight(store.profile.targetKg))")
                                .foregroundStyle(PastelB.ink.opacity(0.60))
                            Spacer()
                            Text("还差 \(store.profile.displayWeight(abs(store.latestWeightKg - store.profile.targetKg)))")
                                .font(.subheadline.weight(.bold)).monospacedDigit()
                            Spacer()
                            Text(store.profile.goal.rawValue)
                                .foregroundStyle(PastelB.ink.opacity(0.60))
                        }.font(.subheadline)
                    }.pastelBCard(PastelB.pink, padding: 22).appearIn(1)

                    if sorted.count >= 2 {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("体重趋势（\(store.profile.weightUnitName)）")
                                .font(.system(size: 20, weight: .heavy, design: .rounded))
                            Chart {
                                ForEach(sorted) { entry in
                                    LineMark(x: .value("日期", entry.date),
                                             y: .value("体重", store.profile.kgToInput(entry.kg)))
                                        .foregroundStyle(Color(red: 0.45, green: 0.32, blue: 0.95))
                                        .lineStyle(StrokeStyle(lineWidth: 3, lineCap: .round))
                                        .interpolationMethod(.catmullRom)
                                    PointMark(x: .value("日期", entry.date),
                                              y: .value("体重", store.profile.kgToInput(entry.kg)))
                                        .foregroundStyle(Color(red: 0.95, green: 0.35, blue: 0.55))
                                }
                                RuleMark(y: .value("目标", store.profile.kgToInput(store.profile.targetKg)))
                                    .foregroundStyle(Color(red: 0.95, green: 0.35, blue: 0.55).opacity(0.7))
                                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [5, 4]))
                                    .annotation(position: .top, alignment: .leading) {
                                        Text("目标").font(.caption2.weight(.bold))
                                            .foregroundStyle(Color(red: 0.95, green: 0.35, blue: 0.55))
                                    }
                            }
                            .frame(height: 220)
                            .chartYScale(domain: .automatic(includesZero: false))
                        }.pastelBCard(PastelB.cream)
                    } else {
                        Text("记录至少两次体重后，这里会画出趋势曲线。")
                            .font(.subheadline.weight(.medium))
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .pastelBCard(PastelB.cream)
                    }

                    VStack(alignment: .leading, spacing: 12) {
                        Text("记录今天体重")
                            .font(.system(size: 20, weight: .heavy, design: .rounded))
                        HStack(spacing: 10) {
                            TextField("体重", value: $weightInput, format: .number)
                                .keyboardType(.decimalPad)
                                .padding(.horizontal, 14).padding(.vertical, 12)
                                .background(RoundedRectangle(cornerRadius: 16, style: .continuous)
                                    .fill(Color.white.opacity(0.80)))
                            Text(store.profile.weightUnitName)
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(PastelB.ink.opacity(0.60))
                            TextField("体脂%（可选）", text: $bodyFatInput)
                                .keyboardType(.decimalPad)
                                .padding(.horizontal, 14).padding(.vertical, 12)
                                .background(RoundedRectangle(cornerRadius: 16, style: .continuous)
                                    .fill(Color.white.opacity(0.80)))
                        }
                        Button {
                            let kg = store.profile.inputToKg(weightInput)
                            guard kg > 20, kg < 400 else { return }
                            store.addWeight(kg: kg, bodyFat: Double(bodyFatInput))
                            if health.authorized {
                                Task { try? await health.writeWeight(kg: kg) }
                            }
                        } label: {
                            Text("保存并更新目标公式")
                        }.buttonStyle(PastelBPrimaryButtonStyle())
                        Text("保存后档案当前体重同步更新，热量/蛋白质公式随之重算。")
                            .font(.footnote).foregroundStyle(PastelB.ink.opacity(0.60))
                    }.pastelBCard(PastelB.purple)

                    VStack(alignment: .leading, spacing: 10) {
                        Text("历史记录")
                            .font(.system(size: 20, weight: .heavy, design: .rounded))
                        if sorted.isEmpty {
                            Text("暂无记录").foregroundStyle(PastelB.ink.opacity(0.60))
                        }
                        ForEach(sorted.reversed()) { entry in
                            HStack {
                                Text(entry.date, style: .date)
                                    .font(.subheadline.weight(.medium))
                                if let bf = entry.bodyFatPercent {
                                    Text("体脂 \(String(format: "%.1f", bf))%")
                                        .font(.caption.weight(.bold))
                                        .padding(.horizontal, 9).padding(.vertical, 4)
                                        .background(Capsule().fill(Color.white.opacity(0.65)))
                                }
                                Spacer()
                                Text(store.profile.displayWeight(entry.kg))
                                    .font(.subheadline.weight(.heavy)).monospacedDigit()
                                Button(role: .destructive) { store.deleteWeight(id: entry.id) } label: {
                                    PastelBCircleIcon(systemName: "trash", size: 32)
                                }.buttonStyle(.plain)
                            }
                            .padding(.horizontal, 14).padding(.vertical, 8)
                            .background(RoundedRectangle(cornerRadius: 18, style: .continuous)
                                .fill(Color.white.opacity(0.45)))
                        }
                    }.pastelBCard(PastelB.blue).appearIn(4)
                }.padding(.horizontal, 20).padding(.bottom, 24)
            }
            .pastelBBackground()
            .navigationBarHidden(true)
            .navigationBarTitleDisplayMode(.inline)
            .onAppear { weightInput = store.profile.kgToInput(store.latestWeightKg) }
        }
    }
}

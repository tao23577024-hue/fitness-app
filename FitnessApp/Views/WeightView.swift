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
                    PageHeader(eyebrow: "Body", title: "体重",
                               subtitle: "每天同一时间称，一周看一次趋势，别被单日波动带偏。",
                               accent: store.profile.accent.color).appearIn(0)
                    VStack(alignment: .leading, spacing: 14) {
                        HStack {
                            Text("当前体重").font(.subheadline)
                                .foregroundStyle(Color.white.opacity(0.55))
                            Spacer()
                            if sorted.count > 1 {
                                Text("\(changeKg <= 0 ? "↓" : "↑") \(String(format: "%.1f", abs(store.profile.kgToInput(changeKg))))\(store.profile.weightUnitName) · 累计")
                                    .font(.subheadline.weight(.semibold)).monospacedDigit()
                                    .foregroundStyle(DS.Palette.lime)
                                    .padding(.horizontal, 12).padding(.vertical, 6)
                                    .background(Capsule().fill(Color.white.opacity(0.10)))
                            }
                        }
                        Text(store.profile.displayWeight(store.latestWeightKg))
                            .font(DS.TypeScale.heroNumber).kerning(-1).monospacedDigit()
                        PaperBar(ratio: weightProgress, color: DS.Palette.lime, height: 7,
                                 trackColor: Color.white.opacity(0.16))
                        HStack {
                            Text("目标 \(store.profile.displayWeight(store.profile.targetKg))")
                                .foregroundStyle(Color.white.opacity(0.55))
                            Spacer()
                            Text("还差 \(store.profile.displayWeight(abs(store.latestWeightKg - store.profile.targetKg)))")
                                .font(.subheadline.weight(.semibold)).monospacedDigit()
                            Spacer()
                            Text(store.profile.goal.rawValue)
                                .foregroundStyle(Color.white.opacity(0.55))
                        }.font(.subheadline)
                    }.inkCard().appearIn(1)

                    if sorted.count >= 2 {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("体重趋势（\(store.profile.weightUnitName)）").font(.headline)
                            Chart {
                                ForEach(sorted) { entry in
                                    LineMark(x: .value("日期", entry.date),
                                             y: .value("体重", store.profile.kgToInput(entry.kg)))
                                        .foregroundStyle(DS.Palette.limeDeep)
                                        .interpolationMethod(.catmullRom)
                                    PointMark(x: .value("日期", entry.date),
                                              y: .value("体重", store.profile.kgToInput(entry.kg)))
                                        .foregroundStyle(DS.Palette.limeDeep)
                                }
                                RuleMark(y: .value("目标", store.profile.kgToInput(store.profile.targetKg)))
                                    .foregroundStyle(.red.opacity(0.6))
                                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [5, 4]))
                                    .annotation(position: .top, alignment: .leading) {
                                        Text("目标").font(.caption2).foregroundStyle(.red)
                                    }
                            }
                            .frame(height: 220)
                            .chartYScale(domain: .automatic(includesZero: false))
                        }.glassCard()
                    } else {
                        Text("记录至少两次体重后，这里会画出趋势曲线。")
                            .foregroundStyle(.secondary).glassCard()
                    }

                    VStack(alignment: .leading, spacing: 12) {
                        Text("记录今天体重").font(.headline)
                        HStack {
                            TextField("体重", value: $weightInput, format: .number)
                                .keyboardType(.decimalPad).textFieldStyle(.roundedBorder)
                            Text(store.profile.weightUnitName).foregroundStyle(.secondary)
                            TextField("体脂%（可选）", text: $bodyFatInput)
                                .keyboardType(.decimalPad).textFieldStyle(.roundedBorder)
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
                        }.buttonStyle(PrimaryButtonStyle())
                        Text("保存后档案当前体重同步更新，热量/蛋白质公式随之重算。")
                            .font(.footnote).foregroundStyle(.secondary)
                    }.glassCard()

                    VStack(alignment: .leading, spacing: 10) {
                        Text("历史记录").font(.headline)
                        if sorted.isEmpty { Text("暂无记录").foregroundStyle(.secondary) }
                        ForEach(sorted.reversed()) { entry in
                            HStack {
                                Text(entry.date, style: .date)
                                if let bf = entry.bodyFatPercent {
                                    Text("体脂 \(String(format: "%.1f", bf))%")
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Text(store.profile.displayWeight(entry.kg))
                                Button(role: .destructive) { store.deleteWeight(id: entry.id) } label: {
                                    Image(systemName: "trash")
                                }
                            }
                        }
                    }.glassCard().appearIn(4)
                }.padding(.horizontal, 20).padding(.bottom, 24)
            }
            .appBackground(accent: store.profile.accent.color)
            .navigationTitle("体重")
            .navigationBarTitleDisplayMode(.inline)
            .onAppear { weightInput = store.profile.kgToInput(store.latestWeightKg) }
        }
    }
}

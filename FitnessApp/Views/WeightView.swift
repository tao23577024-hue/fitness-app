import SwiftUI
import Charts

/// 体重趋势：记录、曲线、目标对比，同步苹果健康
struct WeightView: View {
    @EnvironmentObject var store: AppStore
    @EnvironmentObject var health: HealthKitManager
    @State private var weightInput: Double = 0
    @State private var bodyFatInput: String = ""

    private var sorted: [WeightEntry] { store.weights.sorted { $0.date < $1.date } }
    private var changeKg: Double {
        guard let first = sorted.first, let last = sorted.last, sorted.count > 1 else { return 0 }
        return last.kg - first.kg
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    PageHeader(eyebrow: "Body", title: "体重在走，\n趋势说话。",
                               subtitle: "每天同一时间称，一周看一次趋势，别被单日波动带偏。",
                               accent: store.profile.accent.color).appearIn(0)
                    HStack(spacing: 16) {
                        VStack(alignment: .leading) {
                            Text(store.profile.displayWeight(store.latestWeightKg)).font(.system(size: 36, weight: .bold, design: .rounded)).kerning(-0.8)
                            Text("当前体重").font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        VStack(alignment: .leading) {
                            Text(store.profile.displayWeight(store.profile.targetKg)).font(.title.bold())
                            Text("目标体重").font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        VStack(alignment: .leading) {
                            Text(String(format: "%@%.1f%@", changeKg > 0 ? "+" : "",
                                        store.profile.kgToInput(changeKg), store.profile.weightUnitName))
                                .font(.title.bold())
                                .foregroundStyle(changeKg == 0 ? Color.primary :
                                    (store.profile.goal == .loseFat) == (changeKg < 0) ? Color.green : Color.orange)
                            Text("累计变化").font(.caption).foregroundStyle(.secondary)
                        }
                    }.glassCard(cornerRadius: DS.Radius.hero, padding: 22).appearIn(1)

                    if sorted.count >= 2 {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("体重趋势（\(store.profile.weightUnitName)）").font(.headline)
                            Chart {
                                ForEach(sorted) { entry in
                                    LineMark(x: .value("日期", entry.date),
                                             y: .value("体重", store.profile.kgToInput(entry.kg)))
                                        .foregroundStyle(store.profile.accent.color)
                                        .interpolationMethod(.catmullRom)
                                    PointMark(x: .value("日期", entry.date),
                                              y: .value("体重", store.profile.kgToInput(entry.kg)))
                                        .foregroundStyle(store.profile.accent.color)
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
                            Text("保存并更新目标公式").frame(maxWidth: .infinity)
                        }.buttonStyle(.borderedProminent)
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

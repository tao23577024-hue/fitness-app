import SwiftUI

/// 手表三页（上下滑切换）：今日 / 记水记体重 / 训练计时。
/// 无配对时本地独立可用：摘要显示上次缓存，记水/体重/计时本机生效并排队同步。
struct ContentView: View {
    @EnvironmentObject private var store: WatchStore

    var body: some View {
        TabView {
            TodayPage()
            LogPage()
            TimerPage()
        }
        .tabViewStyle(.verticalPage)
    }
}

// MARK: - 今日页：剩余热量环 + 蛋白进度 + 小人阶段

private struct TodayPage: View {
    @EnvironmentObject private var store: WatchStore

    var body: some View {
        ScrollView {
            VStack(spacing: 8) {
                syncBadge
                calorieRing
                proteinBar
                buddyStage
            }
            .padding(.horizontal, 4)
        }
    }

    private var syncBadge: some View {
        HStack(spacing: 4) {
            Circle()
                .fill(store.phoneReachable ? WatchPalette.lime : Color.orange)
                .frame(width: 6, height: 6)
            Text(badgeText)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
    }

    private var badgeText: String {
        if store.phoneReachable { return "手机已连接" }
        if store.hasSummary && store.summaryIsToday { return "今日数据 · 手机未连接" }
        if store.hasSummary { return "上次同步数据 · 手机未连接" }
        return "未同步 · 打开手机 App 同步"
    }

    private var calorieRing: some View {
        ZStack {
            Circle()
                .stroke(Color.white.opacity(0.15), lineWidth: 9)
            Circle()
                .trim(from: 0, to: store.hasSummary ? store.kcalRatio : 0)
                .stroke(WatchPalette.lime, style: StrokeStyle(lineWidth: 9, lineCap: .round))
                .rotationEffect(.degrees(-90))
            VStack(spacing: 0) {
                Text(store.hasSummary ? "\(store.kcalRemaining)" : "--")
                    .font(.system(size: 30, weight: .heavy).italic())
                    .monospacedDigit()
                    .foregroundStyle(store.kcalRemaining < 0 ? Color.orange : Color.primary)
                Text("剩余 kcal")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                if store.hasSummary {
                    Text("已吃 \(store.kcalEaten) / \(store.kcalTarget)")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
            }
        }
        .frame(width: 118, height: 118)
        .padding(.top, 2)
    }

    private var proteinBar: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack {
                Label("蛋白", systemImage: "fork.knife")
                    .font(.caption.weight(.semibold))
                Spacer()
                Text(store.hasSummary
                     ? "\(Int(store.proteinEaten.rounded())) / \(store.proteinTarget)g"
                     : "-- / --g")
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.15))
                    Capsule().fill(WatchPalette.lime)
                        .frame(width: geo.size.width * store.proteinRatio)
                }
            }
            .frame(height: 7)
        }
        .padding(9)
        .background(RoundedRectangle(cornerRadius: 14).fill(WatchPalette.card))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(WatchPalette.cardStroke, lineWidth: 1))
    }

    /// 小人阶段：SF Symbol 人形按阶段横向缩放（圆肚子→清瘦），不引用手机端大图素材
    private var buddyStage: some View {
        HStack(spacing: 8) {
            Image(systemName: store.timerPhase == .running ? "figure.run" : "figure.stand")
                .font(.system(size: 30, weight: .semibold))
                .foregroundStyle(WatchPalette.lime)
                .scaleEffect(x: [1.3, 1.15, 1.0, 0.88][store.stageIndex], y: 1)
                .frame(width: 34)
            VStack(alignment: .leading, spacing: 2) {
                Text(store.weightKg > 0
                     ? "第\(store.stage)阶段 · \(store.stageName)"
                     : "小人阶段待同步")
                    .font(.caption.weight(.bold).italic())
                if store.weightKg > 0 {
                    Text(stageDetail)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
                HStack(spacing: 3) {
                    ForEach(0..<4, id: \.self) { i in
                        Capsule()
                            .fill(i <= store.stageIndex ? WatchPalette.lime : Color.white.opacity(0.18))
                            .frame(width: 14, height: 4)
                    }
                }
            }
            Spacer()
        }
        .padding(9)
        .background(RoundedRectangle(cornerRadius: 14).fill(WatchPalette.card))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(WatchPalette.cardStroke, lineWidth: 1))
    }

    private var stageDetail: String {
        if store.lostJin >= 0.05 {
            return "已减\(String(format: "%.1f", store.lostJin))斤 · 还差\(String(format: "%.1f", store.remainJin))斤"
        }
        if store.lostJin <= -0.05 {
            return "比初始重\(String(format: "%.1f", -store.lostJin))斤 · 还差\(String(format: "%.1f", store.remainJin))斤"
        }
        return "当前\(store.displayWeight(store.weightKg)) · 还差\(String(format: "%.1f", store.remainJin))斤"
    }
}

// MARK: - 记录页：快速记水 + 记体重（表冠 / 步进）

private struct LogPage: View {
    @EnvironmentObject private var store: WatchStore
    @FocusState private var crownFocused: Bool

    var body: some View {
        ScrollView {
            VStack(spacing: 8) {
                waterCard
                weightCard
                if !store.lastActionText.isEmpty {
                    Text(store.lastActionText)
                        .font(.caption2)
                        .foregroundStyle(WatchPalette.lime)
                        .multilineTextAlignment(.center)
                }
            }
            .padding(.horizontal, 4)
        }
    }

    private var waterCard: some View {
        VStack(spacing: 6) {
            HStack {
                Label("喝水", systemImage: "drop.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.cyan)
                Spacer()
                Text("\(store.waterMlToday) / \(store.waterGoalMl)ml")
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            Button {
                store.addWater250()
            } label: {
                Text("+250ml")
                    .font(.headline.weight(.heavy).italic())
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(.cyan)
            .foregroundStyle(.black)
        }
        .padding(9)
        .background(RoundedRectangle(cornerRadius: 14).fill(WatchPalette.card))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(WatchPalette.cardStroke, lineWidth: 1))
    }

    private var weightCard: some View {
        VStack(spacing: 6) {
            HStack {
                Label("体重", systemImage: "scalemass.fill")
                    .font(.caption.weight(.semibold))
                Spacer()
                Text("转表冠调整")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            HStack(spacing: 6) {
                Button {
                    adjustWeight(by: -store.weightStepKg)
                } label: {
                    Image(systemName: "minus")
                }
                .buttonStyle(.bordered)
                Text(store.displayWeight(store.weightInputKg))
                    .font(.system(size: 22, weight: .heavy).italic())
                    .monospacedDigit()
                    .frame(minWidth: 76)
                    .focusable(true)
                    .focused($crownFocused)
                    .digitalCrownRotation(
                        $store.weightInputKg,
                        from: 30, through: 200, by: store.weightStepKg,
                        sensitivity: .medium, isContinuous: false,
                        isHapticFeedbackEnabled: true)
                    .onTapGesture { crownFocused = true }
                Button {
                    adjustWeight(by: store.weightStepKg)
                } label: {
                    Image(systemName: "plus")
                }
                .buttonStyle(.bordered)
            }
            Button {
                store.saveWeight()
            } label: {
                Text("保存体重")
                    .font(.headline.weight(.heavy).italic())
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(WatchPalette.lime)
            .foregroundStyle(.black)
        }
        .padding(9)
        .background(RoundedRectangle(cornerRadius: 14).fill(WatchPalette.card))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(WatchPalette.cardStroke, lineWidth: 1))
    }

    private func adjustWeight(by delta: Double) {
        store.weightInputKg = min(200, max(30, store.weightInputKg + delta))
    }
}

// MARK: - 计时页：开始 / 暂停 / 休息（本地计时，指令同步手机运动模式）

private struct TimerPage: View {
    @EnvironmentObject private var store: WatchStore
    private let tick = Timer.publish(every: 0.5, on: .main, in: .common).autoconnect()
    @State private var now = Date()

    var body: some View {
        VStack(spacing: 7) {
            phaseLabel
            if !store.remotePhaseText.isEmpty {
                Text("手机 · \(store.remotePhaseText)\(store.remoteSetText.isEmpty ? "" : " · \(store.remoteSetText)")")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            timeText
            controls
            restPresets
        }
        .padding(.horizontal, 4)
        .onReceive(tick) { date in
            now = date
            store.tick(now: date)
        }
    }

    private var phaseLabel: some View {
        HStack(spacing: 4) {
            Circle()
                .fill(phaseColor)
                .frame(width: 7, height: 7)
            Text(phaseName)
                .font(.caption.weight(.bold).italic())
        }
    }

    private var phaseName: String {
        switch store.timerPhase {
        case .idle: return "训练计时"
        case .running: return "训练中"
        case .paused: return "已暂停"
        case .resting: return "休息中"
        }
    }

    private var phaseColor: Color {
        switch store.timerPhase {
        case .idle: return .secondary
        case .running: return WatchPalette.lime
        case .paused: return .orange
        case .resting: return .cyan
        }
    }

    private var timeText: some View {
        VStack(spacing: 0) {
            Text(clock(store.timerPhase == .resting
                       ? store.restRemainingSec(now: now)
                       : store.elapsedSec(now: now)))
                .font(.system(size: 40, weight: .heavy).italic())
                .monospacedDigit()
                .foregroundStyle(store.timerPhase == .resting ? Color.cyan : Color.primary)
            if store.timerPhase == .resting {
                Text("已练 \(clock(store.elapsedSec(now: now)))")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
        }
    }

    @ViewBuilder
    private var controls: some View {
        HStack(spacing: 6) {
            switch store.timerPhase {
            case .idle:
                Button {
                    store.startTimer()
                } label: {
                    Label("开始", systemImage: "play.fill")
                        .font(.headline.weight(.heavy).italic())
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(WatchPalette.lime)
                .foregroundStyle(.black)
            case .running, .resting:
                Button {
                    store.pauseTimer()
                } label: {
                    Label("暂停", systemImage: "pause.fill")
                        .font(.headline.weight(.heavy).italic())
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(.orange)
                .foregroundStyle(.black)
                Button(role: .destructive) {
                    store.resetTimer()
                } label: {
                    Image(systemName: "stop.fill")
                }
                .buttonStyle(.bordered)
            case .paused:
                Button {
                    store.startTimer()
                } label: {
                    Label("继续", systemImage: "play.fill")
                        .font(.headline.weight(.heavy).italic())
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(WatchPalette.lime)
                .foregroundStyle(.black)
                Button(role: .destructive) {
                    store.resetTimer()
                } label: {
                    Image(systemName: "stop.fill")
                }
                .buttonStyle(.bordered)
            }
        }
    }

    private var restPresets: some View {
        HStack(spacing: 6) {
            ForEach([30, 60, 90], id: \.self) { sec in
                Button {
                    store.startRest(seconds: sec)
                } label: {
                    Text("休息\(sec)s")
                        .font(.caption.weight(.bold))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .tint(.cyan)
                .disabled(store.timerPhase == .idle)
            }
        }
    }

    private func clock(_ sec: Int) -> String {
        let h = sec / 3600
        let m = (sec % 3600) / 60
        let s = sec % 60
        if h > 0 {
            return String(format: "%d:%02d:%02d", h, m, s)
        }
        return String(format: "%02d:%02d", m, s)
    }
}

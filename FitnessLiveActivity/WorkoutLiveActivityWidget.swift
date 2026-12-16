import ActivityKit
import SwiftUI
import WidgetKit

/// 训练 Live Activity：锁屏横幅 + 灵动岛（紧凑 / 展开 / 最小）。
/// 黑白线条风：纯黑底、白字、细白描边圆环与进度线，不用彩色填充，
/// 与小人线条画一致；倒计时 / 已用时长靠墙钟锚点自走秒，无需频繁更新。
struct WorkoutLiveActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: WorkoutActivityAttributes.self) { context in
            // 锁屏 / 通知中心横幅
            LockScreenView(context: context)
                .activityBackgroundTint(.black)
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    HStack(spacing: 6) {
                        PhaseIcon(state: context.state, size: 30)
                        Text(phaseLabel(context.state))
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.white)
                    }
                }
                DynamicIslandExpandedRegion(.trailing) {
                    CountdownText(state: context.state)
                        .font(.title3.weight(.heavy).italic())
                        .monospacedDigit()
                        .foregroundStyle(.white)
                        .frame(maxWidth: 92, alignment: .trailing)
                }
                DynamicIslandExpandedRegion(.center) {
                    VStack(spacing: 1) {
                        Text(context.state.phaseTitle)
                            .font(.headline.weight(.heavy))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                        if !context.state.setText.isEmpty {
                            Text(context.state.setText)
                                .font(.caption)
                                .foregroundStyle(.white.opacity(0.65))
                                .lineLimit(1)
                        }
                    }
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(spacing: 5) {
                        ProgressLine(progress: context.state.progress)
                        HStack {
                            Text(context.state.nextText)
                                .lineLimit(1)
                            Spacer()
                            ElapsedText(state: context.state)
                        }
                        .font(.caption2)
                        .foregroundStyle(.white.opacity(0.65))
                        .monospacedDigit()
                    }
                    .padding(.top, 2)
                }
            } compactLeading: {
                PhaseIcon(state: context.state, size: 22)
            } compactTrailing: {
                CountdownText(state: context.state)
                    .font(.caption.weight(.heavy).italic())
                    .monospacedDigit()
                    .foregroundStyle(.white)
                    .frame(maxWidth: 58)
            } minimal: {
                PhaseIcon(state: context.state, size: 20)
            }
            .widgetURL(URL(string: "fitnessapp://workout"))
            .keylineTint(.white)
        }
    }
}

// MARK: - 锁屏横幅

private struct LockScreenView: View {
    let context: ActivityViewContext<WorkoutActivityAttributes>

    var body: some View {
        let state = context.state
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                PhaseIcon(state: state, size: 46)
                VStack(alignment: .leading, spacing: 2) {
                    Text(state.phaseTitle.isEmpty ? context.attributes.title
                                                  : state.phaseTitle)
                        .font(.title3.weight(.heavy))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Text(subtitle(state))
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.65))
                        .lineLimit(1)
                }
                Spacer(minLength: 8)
                VStack(alignment: .trailing, spacing: 2) {
                    CountdownText(state: state)
                        .font(.system(size: 30, weight: .heavy).italic())
                        .monospacedDigit()
                        .foregroundStyle(.white)
                    ElapsedText(state: state)
                        .font(.caption2)
                        .foregroundStyle(.white.opacity(0.65))
                        .monospacedDigit()
                }
            }
            ProgressLine(progress: state.progress)
        }
        .padding(14)
    }

    private func subtitle(_ state: WorkoutActivityAttributes.ContentState) -> String {
        let parts = [phaseLabel(state), state.setText, state.nextText]
            .filter { !$0.isEmpty }
        return parts.joined(separator: " · ")
    }
}

// MARK: - 共用小件（黑白线条）

/// 细白描边圆环 + 阶段图标（训练 / 休息 / 暂停 / 完成）
private struct PhaseIcon: View {
    let state: WorkoutActivityAttributes.ContentState
    var size: CGFloat

    var body: some View {
        ZStack {
            Circle().strokeBorder(Color.white.opacity(0.85), lineWidth: 1.4)
            Image(systemName: symbol)
                .font(.system(size: size * 0.44, weight: .semibold))
                .foregroundStyle(.white)
        }
        .frame(width: size, height: size)
    }

    private var symbol: String {
        if state.isPaused { return "pause.fill" }
        switch state.phaseKind {
        case "rest": return "cup.and.saucer"
        case "finished": return "checkmark"
        case "reps": return "repeat"
        default: return "figure.strengthtraining.traditional"
        }
    }
}

private func phaseLabel(_ state: WorkoutActivityAttributes.ContentState) -> String {
    if state.isPaused { return "已暂停" }
    switch state.phaseKind {
    case "rest": return "休息中"
    case "finished": return "训练完成"
    case "reps": return "次数模式"
    default: return "训练中"
    }
}

/// 主计时：有结束锚点走倒计时；暂停显示冻结剩余；次数模式显示已用时长走秒
private struct CountdownText: View {
    let state: WorkoutActivityAttributes.ContentState

    var body: some View {
        if let end = state.endDate, end > Date() {
            Text(timerInterval: Date()...end, countsDown: true)
        } else if state.isPaused {
            Text(clock(state.remainingSec))
        } else if state.phaseKind == "finished" {
            Text(clock(state.elapsedSec))
        } else if let base = state.elapsedBase {
            Text(base, style: .timer)
        } else {
            Text(clock(state.elapsedSec))
        }
    }
}

/// 已用时长小字：进行中自走秒，暂停 / 完成显示冻结值
private struct ElapsedText: View {
    let state: WorkoutActivityAttributes.ContentState

    var body: some View {
        HStack(spacing: 3) {
            Text("已练")
            if let base = state.elapsedBase, !state.isPaused,
               state.phaseKind != "finished" {
                Text(base, style: .timer)
            } else {
                Text(clock(state.elapsedSec))
            }
        }
    }
}

/// 细白进度线（整体阶段进度）
private struct ProgressLine: View {
    var progress: Double

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.22))
                Capsule().fill(Color.white)
                    .frame(width: geo.size.width
                           * min(1, max(0, progress)))
            }
        }
        .frame(height: 3)
    }
}

private func clock(_ seconds: Int) -> String {
    let s = max(0, seconds)
    if s >= 3600 {
        return String(format: "%d:%02d:%02d", s / 3600, (s % 3600) / 60, s % 60)
    }
    return String(format: "%02d:%02d", s / 60, s % 60)
}

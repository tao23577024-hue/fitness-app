import ActivityKit
import Foundation

/// 灵动岛 / 锁屏 Live Activity 管理（ActivityKit，iOS 17）。
///
/// - 由 WorkoutTimerView 在开始 / 阶段切换 / 暂停 / 恢复时调用 `publish`，
///   结束 / 重置 / 关闭时调用 `end`；本类不依赖 AppStore。
/// - 用户在系统设置里关了实时活动、或自签工具剥掉了 Widget 扩展时，
///   `areActivitiesEnabled` 为 false / request 抛错，全部静默降级，
///   训练计时本身不受影响。
/// - 无 App Group、无推送：状态只经 ActivityKit 本地更新，
///   不增加自签证书的能力要求（扩展只需与主 App 同团队签名）。
@MainActor
final class WorkoutLiveActivityManager {

    static let shared = WorkoutLiveActivityManager()
    private init() {}

    private var activity: Activity<WorkoutActivityAttributes>?

    /// 开始或更新实时活动。已有活动（包括上次 App 被杀后遗留的）直接更新复用，
    /// 标题变了（换了一天计划）则先结束旧的再新建，避免属性与内容对不上。
    func publish(title: String, state: WorkoutActivityAttributes.ContentState) {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        let content = ActivityContent(state: state,
                                      staleDate: state.endDate?.addingTimeInterval(120))
        if activity == nil {
            activity = Activity<WorkoutActivityAttributes>.activities.first
        }
        if let existing = activity {
            if existing.attributes.title == title {
                Task { await existing.update(content) }
                return
            }
            let stale = existing
            activity = nil
            Task { await stale.end(nil, dismissalPolicy: .immediate) }
        }
        do {
            activity = try Activity.request(
                attributes: WorkoutActivityAttributes(title: title),
                content: content,
                pushType: nil)
        } catch {
            // 实时活动被系统限流 / 扩展缺失等：静默降级，不打扰训练
            activity = nil
        }
    }

    /// 结束实时活动。`dismissAfter` 非 nil 时先展示最终状态（如「训练完成」）
    /// 再由系统自动收起；nil 表示立即消失（重置 / 直接关闭）。
    func end(finalState: WorkoutActivityAttributes.ContentState? = nil,
             dismissAfter: TimeInterval? = nil) {
        let current = activity
            ?? Activity<WorkoutActivityAttributes>.activities.first
        activity = nil
        guard let current else { return }
        let content = finalState.map { ActivityContent(state: $0, staleDate: nil) }
        let policy: ActivityUIDismissalPolicy = dismissAfter.map {
            .after(Date().addingTimeInterval($0))
        } ?? .immediate
        Task { await current.end(content, dismissalPolicy: policy) }
    }
}

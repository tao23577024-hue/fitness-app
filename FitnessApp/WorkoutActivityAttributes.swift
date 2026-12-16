import ActivityKit
import Foundation

/// Live Activity 共享属性（手机 App 与 FitnessLiveActivity 扩展共用同一份文件，
/// 在 project.yml 里同时列入两个 target 的 sources；改字段要考虑旧活动兼容，
/// ContentState 只增字段不删改，新增字段给默认值）。
struct WorkoutActivityAttributes: ActivityAttributes {

    /// 动态状态：每次阶段切换 / 暂停 / 恢复时由手机 App 更新。
    /// 倒计时与已用时长都用「墙钟锚点」表达，Widget 端用 Text(timerInterval:)
    /// / Text(_:style:.timer) 自行走秒，不需要 App 每秒推送更新。
    struct ContentState: Codable, Hashable {
        /// work（动作组）/ rest（休息）/ paused / reps（次数模式）/ finished
        var phaseKind: String = "work"
        /// 当前阶段标题：动作名，或「组间休息 / 动作间休息」
        var phaseTitle: String = ""
        /// 组次说明，如「第 2/4 组 · 12 次」；休息时为下一组说明
        var setText: String = ""
        /// 下一阶段说明，如「下一个：深蹲 第 3/4 组」
        var nextText: String = ""
        /// 当前阶段结束时刻（倒计时锚点）；暂停 / 次数模式 / 已完成时为 nil
        var endDate: Date? = nil
        /// 暂停时冻结的剩余秒数（endDate 为 nil 且 isPaused 时显示）
        var remainingSec: Int = 0
        /// 已用时长锚点：Date() - elapsedBase = 已用秒数（已扣暂停）；
        /// 暂停 / 已完成时为 nil，改显示冻结的 elapsedSec
        var elapsedBase: Date? = nil
        /// 冻结的已用秒数（暂停 / 完成时显示）
        var elapsedSec: Int = 0
        /// 整体进度 0…1（当前阶段序号 / 总阶段数）
        var progress: Double = 0
        var isPaused: Bool = false
    }

    /// 静态属性：本次训练标题，如计划日标题「推 · 胸肩三头」
    var title: String
}

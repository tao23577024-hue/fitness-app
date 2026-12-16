import SwiftUI
import WidgetKit

/// Live Activity 扩展入口：只有训练实时活动一个 Widget，
/// 不提供桌面小组件（避免多余的占位与审核面）。
@main
struct FitnessLiveActivityBundle: WidgetBundle {
    var body: some Widget {
        WorkoutLiveActivityWidget()
    }
}

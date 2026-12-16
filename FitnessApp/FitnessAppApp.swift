import SwiftUI
import UIKit
import Combine

@main
struct FitnessAppApp: App {
    @StateObject private var store = AppStore()
    @StateObject private var health = HealthKitManager()
    @StateObject private var ai = AIService()
    @StateObject private var watchSync = WatchSync()

    init() {
        // 导航栏毛玻璃，与悬浮 Tab 栏统一质感
        let nav = UINavigationBarAppearance()
        nav.configureWithDefaultBackground()
        nav.backgroundEffect = UIBlurEffect(style: .systemUltraThinMaterial)
        nav.shadowColor = .clear
        UINavigationBar.appearance().standardAppearance = nav
        UINavigationBar.appearance().scrollEdgeAppearance = nav
        UINavigationBar.appearance().compactAppearance = nav
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(store)
                .environmentObject(health)
                .environmentObject(ai)
                .tint(store.profile.accent.color)
                .onAppear { wireWatchSync() }
                // 手机数据一变就把今日摘要推给手表（防抖 1 秒，避免连续记餐刷屏推送）
                .onReceive(store.objectWillChange.debounce(for: .seconds(1), scheduler: RunLoop.main)) { _ in
                    watchSync.pushSummary()
                }
        }
    }

    /// WatchConnectivity 接线：闭包注入，避免改 AppStore。
    /// 手表记水/记体重直接落到 AppStore（自动持久化）；计时指令只切换运动模式
    /// （小人跑步/举哑铃），不驱动手机的组间计时器——手表计时是本地独立的。
    private func wireWatchSync() {
        let store = self.store
        watchSync.summaryProvider = { [weak store] in
            guard let store else { return [:] }
            let totals = store.totals(on: Date())
            let initialKg = store.weights.sorted { $0.date < $1.date }.first?.kg
                ?? store.latestWeightKg
            let f = DateFormatter()
            f.dateFormat = "yyyy-MM-dd"
            return [
                "date": f.string(from: Date()),
                "kcalTarget": store.profile.calorieTarget,
                "kcalEaten": totals.kcal,
                "proteinTarget": store.profile.proteinTargetG,
                "proteinEaten": totals.protein,
                "waterMl": store.waterMlToday,
                "waterGoalMl": store.profile.waterGoalMl,
                "weightKg": store.latestWeightKg,
                "initialKg": initialKg,
                "targetKg": store.profile.targetKg,
                "useJin": store.profile.useJin,
                "updatedAt": Date().timeIntervalSince1970
            ]
        }
        watchSync.onWater = { [weak store] ml in
            store?.waterMlToday += ml
        }
        watchSync.onWeight = { [weak store] kg in
            store?.addWeight(kg: kg, bodyFat: nil)
        }
        watchSync.onTimerCommand = { [weak store] action in
            switch action {
            case "start", "rest":
                store?.workoutModeOn = true
            case "pause", "reset":
                store?.workoutModeOn = false
            default:
                break
            }
        }
        watchSync.start()
        watchSync.pushSummary()
    }
}

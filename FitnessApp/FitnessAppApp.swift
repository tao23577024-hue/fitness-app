import SwiftUI
import UIKit

@main
struct FitnessAppApp: App {
    @StateObject private var store = AppStore()
    @StateObject private var health = HealthKitManager()
    @StateObject private var ai = AIService()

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
        }
    }
}

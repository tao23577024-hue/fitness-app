import SwiftUI

@main
struct FitnessAppApp: App {
    @StateObject private var store = AppStore()
    @StateObject private var health = HealthKitManager()
    @StateObject private var ai = AIService()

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

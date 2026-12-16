import SwiftUI

struct ContentView: View {
    @EnvironmentObject var store: AppStore

    var body: some View {
        if store.profile.onboarded {
            TabView {
                TodayView()
                    .tabItem { Label("今日", systemImage: "flame.fill") }
                TrainingView()
                    .tabItem { Label("训练", systemImage: "dumbbell.fill") }
                ExerciseLibraryView()
                    .tabItem { Label("动作库", systemImage: "figure.strengthtraining.traditional") }
                WeightView()
                    .tabItem { Label("体重", systemImage: "chart.line.uptrend.xyaxis") }
                SettingsView()
                    .tabItem { Label("设置", systemImage: "gearshape.fill") }
            }
        } else {
            OnboardingView()
        }
    }
}

import SwiftUI

/// 主框架：悬浮毛玻璃 Tab 栏（6 个入口，苹果式胶囊），页面切换淡入上浮
struct ContentView: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.colorScheme) private var scheme
    @State private var selectedTab = 0

    private let tabs: [(title: String, icon: String)] = [
        ("今日", "flame.fill"),
        ("教练", "sparkles"),
        ("训练", "dumbbell.fill"),
        ("动作库", "figure.strengthtraining.traditional"),
        ("体重", "chart.line.uptrend.xyaxis"),
        ("设置", "gearshape.fill")
    ]

    var body: some View {
        if store.profile.onboarded {
            ZStack(alignment: .bottom) {
                ZStack {
                    page(0) { TodayView(selectedTab: $selectedTab) }
                    page(1) { CoachView(selectedTab: $selectedTab) }
                    page(2) { TrainingView() }
                    page(3) { ExerciseLibraryView() }
                    page(4) { WeightView() }
                    page(5) { SettingsView() }
                }
                .safeAreaPadding(.bottom, 86)
                tabBar
            }
            .animation(.spring(response: 0.45, dampingFraction: 0.85), value: selectedTab)
        } else {
            OnboardingView()
        }
    }

    @ViewBuilder
    private func page<Content: View>(_ index: Int, @ViewBuilder content: () -> Content) -> some View {
        content()
            .opacity(selectedTab == index ? 1 : 0)
            .offset(y: selectedTab == index ? 0 : 10)
            .allowsHitTesting(selectedTab == index)
            .zIndex(selectedTab == index ? 1 : 0)
    }

    private var tabBar: some View {
        HStack(spacing: 2) {
            ForEach(Array(tabs.enumerated()), id: \.offset) { idx, tab in
                Button {
                    selectedTab = idx
                } label: {
                    VStack(spacing: 3) {
                        if idx == 1 {
                            CoachAvatarView(size: 26)
                                .overlay(Circle().strokeBorder(
                                    selectedTab == idx ? DS.Palette.lime : Color.clear,
                                    lineWidth: 2))
                        } else {
                            Image(systemName: tab.icon)
                                .font(.system(size: 19, weight: .semibold))
                                .frame(height: 26)
                        }
                        Text(tab.title).font(.caption2.weight(.medium))
                    }
                    .foregroundStyle(selectedTab == idx
                        ? (scheme == .dark ? DS.Palette.lime : Color.primary)
                        : Color.secondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .background {
                        if selectedTab == idx {
                            Capsule().fill(scheme == .dark
                                ? Color.white.opacity(0.14) : DS.Palette.fill)
                        }
                    }
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 10).padding(.vertical, 6)
        .modifier(GlassBackground(cornerRadius: 999))
        .padding(.horizontal, 16)
        .padding(.bottom, 8)
        .shadow(color: .black.opacity(0.10), radius: 20, y: 8)
    }
}

import SwiftUI

/// 主框架：悬浮液态玻璃 Tab 栏（6 个入口）。
/// 遮挡处理（思路参考 union-tab-view / LiquidGlassKit 的悬浮栏 + safe area 做法，独立实现）：
/// - 内容底部预留足量安全区，滚动到底不被选项栏压住；
/// - 向下滚动内容时选项栏收起为小胶囊（只剩图标），回滚/点按展开；
/// - 教练页键盘弹出时选项栏隐藏，输入框不被挡；
/// - 玻璃透明度随设置实时变化（GlassBackground 读取 ui.glassOpacity）。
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

    private var minimized: Bool { store.tabBarMinimized && !store.keyboardUp }
    /// 内容底部安全区：展开 96 / 收起 68 / 键盘时 0（输入框贴键盘）
    private var bottomInset: CGFloat {
        if store.keyboardUp { return 0 }
        return minimized ? 68 : 96
    }

    var body: some View {
        Group {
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
                    .safeAreaPadding(.bottom, bottomInset)
                    // 滚动手势：内容上滑收起选项栏，下滑展开（不拦截点按）
                    .simultaneousGesture(
                        DragGesture(minimumDistance: 40)
                            .onChanged { v in
                                if v.translation.height < -50, !store.tabBarMinimized {
                                    withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) {
                                        store.tabBarMinimized = true
                                    }
                                } else if v.translation.height > 50, store.tabBarMinimized {
                                    withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) {
                                        store.tabBarMinimized = false
                                    }
                                }
                            })
                    if !store.keyboardUp {
                        tabBar
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                }
                .animation(.spring(response: 0.45, dampingFraction: 0.85), value: selectedTab)
                .animation(.spring(response: 0.4, dampingFraction: 0.85), value: store.keyboardUp)
                .animation(.spring(response: 0.4, dampingFraction: 0.85), value: bottomInset)
            } else {
                OnboardingView()
            }
        }
        .preferredColorScheme(appearanceScheme)
    }

    private var appearanceScheme: ColorScheme? {
        switch store.customization.appearance {
        case "light": return .light
        case "dark": return .dark
        default: return nil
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
                    if minimized {
                        withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) {
                            store.tabBarMinimized = false
                        }
                    }
                } label: {
                    VStack(spacing: 3) {
                        if idx == 1 {
                            CoachAvatarView(size: minimized ? 22 : 26)
                                .overlay(Circle().strokeBorder(
                                    selectedTab == idx ? DS.Palette.lime : Color.clear,
                                    lineWidth: 2))
                        } else {
                            Image(systemName: tab.icon)
                                .font(.system(size: minimized ? 17 : 19, weight: .semibold))
                                .frame(height: minimized ? 22 : 26)
                        }
                        if !minimized {
                            Text(tab.title).font(.caption2.weight(.medium))
                        }
                    }
                    .foregroundStyle(selectedTab == idx
                        ? (scheme == .dark ? DS.Palette.lime : Color.primary)
                        : Color.secondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, minimized ? 6 : 8)
                    .background {
                        if selectedTab == idx {
                            Capsule().fill(scheme == .dark
                                ? Color.white.opacity(0.14) : DS.Palette.fill)
                        }
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel(tab.title)
            }
        }
        .padding(.horizontal, 10).padding(.vertical, 6)
        .modifier(GlassBackground(cornerRadius: 999))
        .padding(.horizontal, minimized ? 44 : 16)
        .padding(.bottom, 8)
        .shadow(color: .black.opacity(0.10), radius: 20, y: 8)
    }
}

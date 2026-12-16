import SwiftUI

/// 主框架：粉彩多巴胺悬浮 Tab 栏（6 个入口，选中项粉彩胶囊）。
/// 遮挡处理（思路参考 union-tab-view / LiquidGlassKit 的悬浮栏 + safe area 做法，独立实现）：
/// - 内容底部预留足量安全区，滚动到底不被选项栏压住；
/// - 向下滚动内容时选项栏收起为小胶囊（只剩图标），回滚/点按展开；
/// - 教练页键盘弹出时选项栏隐藏，输入框不被挡；
/// - 底栏为奶油纸白胶囊，选中项粉彩胶囊+粗黑字；内容底部安全区不变，不遮挡。
struct ContentView: View {
    @EnvironmentObject var store: AppStore
    @State private var selectedTab = 0
    @Namespace private var tabBubble
    /// 拖动 scrub 时气泡的横向拉伸（液态感）
    @State private var bubbleStretch: CGFloat = 1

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

    /// 微信式液态底栏：悬浮玻璃胶囊（内容透过可见）+ 选中灰气泡
    /// matchedGeometry 液态滑动 morph，可按住拖动 scrub 切换，
    /// 滚动时收缩为纯图标小胶囊（minimized）。
    private var tabBar: some View {
        GeometryReader { geo in
            HStack(spacing: 2) {
                ForEach(Array(tabs.enumerated()), id: \.offset) { idx, tab in
                    Button {
                        withAnimation(.spring(response: 0.42, dampingFraction: 0.72)) {
                            selectedTab = idx
                            if minimized { store.tabBarMinimized = false }
                        }
                    } label: {
                        VStack(spacing: 3) {
                            if idx == 1 {
                                CoachAvatarView(size: minimized ? 22 : 25)
                                    .overlay(Circle().strokeBorder(
                                        selectedTab == idx ? PastelB.ink.opacity(0.7)
                                                           : Color.clear,
                                        lineWidth: 1.6))
                            } else {
                                Image(systemName: tab.icon)
                                    .font(.system(size: minimized ? 16 : 18,
                                                  weight: .semibold))
                                    .frame(height: minimized ? 22 : 25)
                                    .symbolEffect(.bounce, value: selectedTab == idx)
                            }
                            if !minimized {
                                Text(tab.title)
                                    .font(.caption2.weight(selectedTab == idx
                                                           ? .bold : .medium))
                            }
                        }
                        .foregroundStyle(selectedTab == idx
                            ? PastelB.ink : PastelB.ink.opacity(0.48))
                        .scaleEffect(selectedTab == idx ? 1.04 : 1)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, minimized ? 6 : 7)
                        .background {
                            if selectedTab == idx {
                                Capsule()
                                    .fill(LinearGradient(
                                        colors: [Color.white.opacity(0.85),
                                                 PastelB.color(idx).opacity(0.75)],
                                        startPoint: .top, endPoint: .bottom))
                                    .overlay(Capsule().strokeBorder(
                                        Color.white.opacity(0.9), lineWidth: 1))
                                    .shadow(color: Color.black.opacity(0.10),
                                            radius: 8, y: 3)
                                    .scaleEffect(x: bubbleStretch, y: 2 - bubbleStretch > 0.82 ? 2 - bubbleStretch : 0.82)
                                    .matchedGeometryEffect(id: "tabBubble",
                                                           in: tabBubble)
                            }
                        }
                        .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(tab.title)
                }
            }
            .padding(.horizontal, 8).padding(.vertical, 5)
            .background {
                Capsule().fill(.ultraThinMaterial)
                    .overlay(Capsule().fill(Color.white.opacity(0.34)))
                    .overlay(Capsule().fill(LinearGradient(
                        colors: [Color.white.opacity(0.5), .clear],
                        startPoint: .top, endPoint: .center)))
                    .overlay(Capsule().strokeBorder(
                        LinearGradient(colors: [Color.white.opacity(0.95),
                                                Color.white.opacity(0.25)],
                                       startPoint: .topLeading,
                                       endPoint: .bottomTrailing),
                        lineWidth: 1.2))
                    .shadow(color: Color.black.opacity(0.14), radius: 22, y: 9)
            }
            .gesture(
                DragGesture(minimumDistance: 12)
                    .onChanged { v in
                        let w = geo.size.width - 16
                        let idx = min(tabs.count - 1,
                                      max(0, Int((v.location.x - 8) / max(1, w)
                                                 * CGFloat(tabs.count))))
                        withAnimation(.spring(response: 0.35,
                                              dampingFraction: 0.68)) {
                            bubbleStretch = 1.16
                            if idx != selectedTab { selectedTab = idx }
                        }
                    }
                    .onEnded { _ in
                        withAnimation(.spring(response: 0.45,
                                              dampingFraction: 0.6)) {
                            bubbleStretch = 1
                        }
                    })
        }
        .frame(height: minimized ? 46 : 62)
        .padding(.horizontal, minimized ? 52 : 18)
        .padding(.bottom, 8)
        .animation(.spring(response: 0.45, dampingFraction: 0.78), value: minimized)
    }
}


// MARK: - 粉彩多巴胺组件（B 组本地定义，颜色全部 Color(red:green:blue:) 写死，
// 不依赖 DesignSystem 的新符号；供 Training/ExerciseLibrary/Weight/Settings/Onboarding 共用）

enum PastelB {
    static let ink    = Color(red: 0.09, green: 0.09, blue: 0.11)
    static let blue   = Color(red: 0.76, green: 0.87, blue: 1.00)
    static let pink   = Color(red: 1.00, green: 0.80, blue: 0.87)
    static let purple = Color(red: 0.86, green: 0.80, blue: 1.00)
    static let orange = Color(red: 1.00, green: 0.84, blue: 0.68)
    static let cream  = Color(red: 1.00, green: 0.93, blue: 0.76)
    static let mint   = Color(red: 0.78, green: 0.94, blue: 0.85)
    static let paper  = Color(red: 1.00, green: 0.98, blue: 0.94)
    static let cycle: [Color] = [blue, pink, purple, orange, cream, mint]
    static func color(_ index: Int) -> Color {
        cycle[((index % cycle.count) + cycle.count) % cycle.count]
    }
}

/// 粉彩大圆角卡：柔和阴影 + 卡内强制浅色/黑字，深色模式下也保持粉彩可读
struct PastelBCard: ViewModifier {
    var color: Color
    var padding: CGFloat = 18
    var radius: CGFloat = 28
    func body(content: Content) -> some View {
        content
            .padding(padding)
            .foregroundStyle(PastelB.ink)
            .environment(\.colorScheme, .light)
            .background(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(color)
                    .shadow(color: Color.black.opacity(0.08), radius: 16, x: 0, y: 6))
    }
}

/// 页面粉彩渐变底（奶油黄 → 纸白 → 浅蓝/粉）
struct PastelBBackground: ViewModifier {
    func body(content: Content) -> some View {
        content.background {
            LinearGradient(
                colors: [PastelB.cream.opacity(0.55), PastelB.paper,
                         PastelB.blue.opacity(0.45), PastelB.pink.opacity(0.40)],
                startPoint: .topLeading, endPoint: .bottomTrailing)
            .ignoresSafeArea()
        }
    }
}

extension View {
    func pastelBCard(_ color: Color, padding: CGFloat = 18, radius: CGFloat = 28) -> some View {
        modifier(PastelBCard(color: color, padding: padding, radius: radius))
    }
    func pastelBBackground() -> some View { modifier(PastelBBackground()) }
}

/// 黑色胶囊主按钮
struct PastelBPrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline.weight(.bold))
            .foregroundStyle(Color.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 15).padding(.horizontal, 22)
            .background(Capsule().fill(PastelB.ink))
            .shadow(color: Color.black.opacity(0.18), radius: 12, x: 0, y: 6)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .opacity(configuration.isPressed ? 0.9 : 1)
            .animation(.spring(response: 0.3, dampingFraction: 0.8), value: configuration.isPressed)
    }
}

/// 白色胶囊次按钮
struct PastelBSecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline.weight(.bold))
            .foregroundStyle(PastelB.ink)
            .padding(.vertical, 15).padding(.horizontal, 22)
            .background(Capsule().fill(Color.white.opacity(0.85)))
            .overlay(Capsule().strokeBorder(PastelB.ink.opacity(0.12), lineWidth: 1))
            .shadow(color: Color.black.opacity(0.06), radius: 10, x: 0, y: 4)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.spring(response: 0.3, dampingFraction: 0.8), value: configuration.isPressed)
    }
}

/// 筛选 Chips：选中黑胶囊，未选粉彩胶囊
struct PastelBChip: View {
    var title: String
    var selected: Bool
    var color: Color = PastelB.pink
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.subheadline.weight(.bold))
                .foregroundStyle(selected ? Color.white : PastelB.ink)
                .padding(.horizontal, 16).padding(.vertical, 9)
                .background(Capsule().fill(selected ? PastelB.ink : color))
                .shadow(color: Color.black.opacity(0.07), radius: 8, x: 0, y: 3)
        }
        .buttonStyle(.plain)
    }
}

/// 粗黑大标题页眉（眉题粉彩小胶囊 + 42pt 粗黑标题）
struct PastelBHeader: View {
    var eyebrow: String
    var title: String
    var subtitle: String
    var eyebrowColor: Color = PastelB.pink
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(eyebrow)
                .font(.caption.weight(.heavy)).kerning(0.6)
                .foregroundStyle(PastelB.ink)
                .padding(.horizontal, 12).padding(.vertical, 5)
                .background(Capsule().fill(eyebrowColor))
            Text(title)
                .font(.system(size: 42, weight: .heavy, design: .rounded))
                .kerning(-1)
                .foregroundStyle(PastelB.ink)
            if !subtitle.isEmpty {
                Text(subtitle)
                    .font(.subheadline)
                    .foregroundStyle(PastelB.ink.opacity(0.60))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// 圆形图标按钮的图标部分（白底圆 + 黑图标）
struct PastelBCircleIcon: View {
    var systemName: String
    var fill: Color = Color.white.opacity(0.65)
    var iconColor: Color = PastelB.ink
    var size: CGFloat = 36
    var body: some View {
        Image(systemName: systemName)
            .font(.system(size: size * 0.42, weight: .semibold))
            .foregroundStyle(iconColor)
            .frame(width: size, height: size)
            .background(Circle().fill(fill))
    }
}

/// 粉彩数据瓷砖（大数字 + 标签），外层再套 pastelBCard 上色
struct PastelBStatTile: View {
    var value: String
    var label: String
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(value)
                .font(.system(size: 30, weight: .heavy, design: .rounded))
                .kerning(-0.5).monospacedDigit()
                .foregroundStyle(PastelB.ink)
            Text(label)
                .font(.caption.weight(.semibold))
                .foregroundStyle(PastelB.ink.opacity(0.55))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// 粉彩卡内进度条：白轨 + 黑填充胶囊
struct PastelBBar: View {
    var ratio: Double
    var height: CGFloat = 10
    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.55))
                Capsule().fill(PastelB.ink)
                    .frame(width: max(height, geo.size.width * min(1, max(0, ratio))))
            }
        }
        .frame(height: height)
    }
}

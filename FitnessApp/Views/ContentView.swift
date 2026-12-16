import SwiftUI

/// 主框架：扁平黑白线条悬浮 Tab 栏（6 个入口，选中项墨胶囊反色字）。
/// 遮挡处理：
/// - 内容底部预留足量安全区，滚动到底不被选项栏压住；
/// - 向下滚动内容时选项栏收起为小胶囊（只剩图标），回滚/点按展开；
/// - 教练页键盘弹出时选项栏隐藏，输入框不被挡；
/// - 底栏为实色描边胶囊（纸纹+细阴影，无液态玻璃），夜间自动反色；
///   内容底部安全区不变，不遮挡。教练 tab 头像保留。
struct ContentView: View {
    @EnvironmentObject var store: AppStore
    @State private var selectedTab = 0
    @Namespace private var tabBubble
    /// 拖动 scrub 时选中胶囊的横向拉伸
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

    /// 扁平描边底栏：实色纸面胶囊 + 墨线描边 + 纸纹细影，
    /// 选中项墨底反色字（夜间白底黑字），matchedGeometry 滑动，
    /// 可按住拖动 scrub 切换，滚动时收缩为纯图标小胶囊（minimized）。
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
                                        selectedTab == idx ? PastelB.onInk
                                                           : PastelB.lineSoft,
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
                            ? PastelB.onInk : PastelB.ink.opacity(0.55))
                        .scaleEffect(selectedTab == idx ? 1.04 : 1)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, minimized ? 6 : 7)
                        .background {
                            if selectedTab == idx {
                                Capsule()
                                    .fill(PastelB.ink)
                                    .overlay(Capsule().strokeBorder(
                                        PastelB.line, lineWidth: 1.2))
                                    .shadow(color: DS.Palette.softShadow,
                                            radius: 4, y: 2)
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
            .modifier(LiquidGlassBackground(cornerRadius: 999))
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


// MARK: - 黑白线条组件（B 组旧名保留，颜色全部动态黑白灰阶，夜间自动反色；
// 供 Training/ExerciseLibrary/Weight/Settings/Onboarding 共用）

enum PastelB {
    /// 墨色：浅色近黑、夜间近白
    static let ink    = DS.Palette.ink
    /// 墨色之上的前景：黑底白字 / 白底黑字
    static let onInk  = DS.Palette.onInk
    /// 主描边 / 次描边
    static let line     = DS.Palette.line
    static let lineSoft = DS.Palette.lineSoft
    /// 卡面 / 填充灰
    static let card = DS.Palette.card
    static let fill = DS.Palette.fill
    // 旧粉彩名兼容：现为不同深浅的灰阶
    static let blue   = DS.Palette.sky
    static let pink   = DS.Palette.pink
    static let purple = DS.Palette.lavender
    static let orange = DS.Palette.peach
    static let cream  = DS.Palette.cream
    static let mint   = DS.Palette.mint
    static let paper  = DS.Palette.paper
    static let cycle: [Color] = [blue, pink, purple, orange, cream, mint]
    static func color(_ index: Int) -> Color {
        cycle[((index % cycle.count) + cycle.count) % cycle.count]
    }
}

/// 灰阶圆角卡：实色填充 + 墨线描边 + 纸纹细影，文字随外观自动反色（不再强制浅色）
struct PastelBCard: ViewModifier {
    var color: Color
    var padding: CGFloat = 18
    var radius: CGFloat = 24
    func body(content: Content) -> some View {
        content
            .padding(padding)
            .foregroundStyle(PastelB.ink)
            .modifier(LiquidGlassBackground(cornerRadius: radius, tint: color))
    }
}

/// 页面纸纹底（纸白/近黑 + 纸纹横线，夜间自动反色）
struct PastelBBackground: ViewModifier {
    func body(content: Content) -> some View {
        content.modifier(AppBackgroundModifier())
    }
}

extension View {
    func pastelBCard(_ color: Color, padding: CGFloat = 18, radius: CGFloat = 24) -> some View {
        modifier(PastelBCard(color: color, padding: padding, radius: radius))
    }
    func pastelBBackground() -> some View { modifier(PastelBBackground()) }
}

/// 墨胶囊主按钮（夜间白胶囊黑字）
struct PastelBPrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline.weight(.bold))
            .foregroundStyle(PastelB.onInk)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 15).padding(.horizontal, 22)
            .background(Capsule().fill(PastelB.ink))
            .overlay(Capsule().strokeBorder(PastelB.line, lineWidth: 1.5))
            .shadow(color: DS.Palette.softShadow, radius: 6, x: 0, y: 3)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .opacity(configuration.isPressed ? 0.9 : 1)
            .animation(.spring(response: 0.3, dampingFraction: 0.8), value: configuration.isPressed)
    }
}

/// 纸白胶囊次按钮（描边，夜间深灰底白字）
struct PastelBSecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline.weight(.bold))
            .foregroundStyle(PastelB.ink)
            .padding(.vertical, 15).padding(.horizontal, 22)
            .background(Capsule().fill(PastelB.card))
            .overlay(Capsule().strokeBorder(PastelB.line, lineWidth: 1.5))
            .shadow(color: DS.Palette.softShadow, radius: 5, x: 0, y: 2)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.spring(response: 0.3, dampingFraction: 0.8), value: configuration.isPressed)
    }
}

/// 筛选 Chips：选中墨胶囊反色字，未选灰阶胶囊描边
struct PastelBChip: View {
    var title: String
    var selected: Bool
    var color: Color = PastelB.pink
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.subheadline.weight(.bold))
                .foregroundStyle(selected ? PastelB.onInk : PastelB.ink)
                .padding(.horizontal, 16).padding(.vertical, 9)
                .background(Capsule().fill(selected ? PastelB.ink : color))
                .overlay(Capsule().strokeBorder(PastelB.line, lineWidth: 1.2))
                .shadow(color: DS.Palette.softShadow, radius: 4, x: 0, y: 2)
        }
        .buttonStyle(.plain)
    }
}

/// 粗黑大标题页眉（眉题描边小胶囊 + 42pt 粗黑标题，夜间自动反白）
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
                .overlay(Capsule().strokeBorder(PastelB.line, lineWidth: 1.2))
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

/// 圆形图标按钮的图标部分（实色圆底 + 墨线描边 + 墨图标）
struct PastelBCircleIcon: View {
    var systemName: String
    var fill: Color = PastelB.card
    var iconColor: Color = PastelB.ink
    var size: CGFloat = 36
    var body: some View {
        Image(systemName: systemName)
            .font(.system(size: size * 0.42, weight: .semibold))
            .foregroundStyle(iconColor)
            .frame(width: size, height: size)
            .background(Circle().fill(fill))
            .overlay(Circle().strokeBorder(PastelB.line, lineWidth: 1.2))
    }
}

/// 数据瓷砖（大数字 + 标签），外层再套 pastelBCard 上灰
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

/// 卡内进度条：灰轨 + 墨填充胶囊 + 淡描边
struct PastelBBar: View {
    var ratio: Double
    var height: CGFloat = 10
    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(DS.Palette.track)
                Capsule().fill(PastelB.ink)
                    .frame(width: max(height, geo.size.width * min(1, max(0, ratio))))
            }
            .overlay(Capsule().strokeBorder(PastelB.lineSoft, lineWidth: 1))
        }
        .frame(height: height)
    }
}

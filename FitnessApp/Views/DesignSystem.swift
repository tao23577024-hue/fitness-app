import SwiftUI

/// 设计系统：粉彩多巴胺 UI（小红书「前沿 UI」式语言，独立实现）。
/// 招牌特征：
/// - 浅蓝 / 粉 / 紫 / 橙 / 奶油黄粉彩底与卡片，背景多色柔光晕染，卡片大圆角 + 柔和阴影
/// - 粗黑大标题（Heavy 圆体、无斜体）、黑色胶囊主按钮、白胶囊次按钮
/// - Chips 为粉彩胶囊、选中态黑底白字；圆形图标按钮承载次级动作
/// - 进度环粗环圆头、柱状图圆头粉彩柱、宏量条加粗
/// 定制化保留：主题键不变（lime 为存档默认值，现渲染为粉彩多巴胺默认语言；
/// ocean/sunset/grape/mono 为粉彩色系变体），玻璃透明度继续作用于卡片底，
/// 卡片排序/显隐/尺寸仍由 TodayView + 设置驱动。
/// 兼容说明：lime/limeWash/limeDeep、glassCard、inkCard 等旧名保留，
/// 其它页面无需改动即可换装；inkCard 改为深紫粉彩锚点，兼容其上的白字。

// MARK: - 动态色（浅色粉彩 / 深色沉降版，保证两端可读）

private func dyn(_ light: (Double, Double, Double),
                 _ dark: (Double, Double, Double)) -> Color {
    Color(uiColor: UIColor { t in
        let c = t.userInterfaceStyle == .dark ? dark : light
        return UIColor(red: c.0, green: c.1, blue: c.2, alpha: 1)
    })
}

// MARK: - 调色板

extension DS {
    enum Palette {
        /// 当前主题（设置里可调，UserDefaults 实时读取；默认 lime = 粉彩多巴胺）
        static var theme: String { UserDefaults.standard.string(forKey: "ui.theme") ?? "lime" }

        // 粉彩底色（卡片/光晕/图标底）
        static let sky      = dyn((0.82, 0.92, 1.00), (0.13, 0.23, 0.32))   // 浅蓝
        static let pink     = dyn((1.00, 0.85, 0.90), (0.32, 0.18, 0.24))   // 粉
        static let lavender = dyn((0.89, 0.85, 1.00), (0.24, 0.20, 0.38))   // 紫
        static let peach    = dyn((1.00, 0.89, 0.78), (0.34, 0.23, 0.15))   // 橙
        static let cream    = dyn((1.00, 0.95, 0.80), (0.33, 0.28, 0.15))   // 奶油黄
        static let mint     = dyn((0.82, 0.96, 0.88), (0.14, 0.28, 0.22))   // 薄荷
        static let greyPastel = dyn((0.93, 0.92, 0.95), (0.20, 0.19, 0.23))

        // 粉彩深色版（浅底上的文字/图标/柱体；深色模式自动转亮）
        static let skyDeep      = dyn((0.05, 0.45, 0.85), (0.55, 0.80, 1.00))
        static let pinkDeep     = dyn((0.92, 0.30, 0.48), (1.00, 0.62, 0.72))
        static let lavenderDeep = dyn((0.45, 0.35, 0.90), (0.75, 0.68, 1.00))
        static let peachDeep    = dyn((0.92, 0.48, 0.12), (1.00, 0.70, 0.45))
        static let creamDeep    = dyn((0.78, 0.58, 0.05), (1.00, 0.85, 0.45))
        static let mintDeep     = dyn((0.05, 0.62, 0.38), (0.45, 0.90, 0.65))

        /// 粉彩轮换（Chips / 瓷砖 / 装饰按序取色）
        static let pastelCycle: [Color] = [pink, sky, lavender, peach, cream, mint]
        static let pastelDeepCycle: [Color] = [pinkDeep, skyDeep, lavenderDeep,
                                               peachDeep, creamDeep, mintDeep]

        /// 主题强调色（随主题变色系；默认粉）
        static var accent: Color {
            switch theme {
            case "ocean":  return Color(red: 0.35, green: 0.75, blue: 1.00)
            case "sunset": return Color(red: 1.00, green: 0.62, blue: 0.35)
            case "grape":  return Color(red: 0.66, green: 0.55, blue: 1.00)
            case "mono":   return dyn((0.85, 0.84, 0.87), (0.55, 0.54, 0.58))
            default:       return Color(red: 1.00, green: 0.56, blue: 0.66)   // 粉彩粉
            }
        }
        /// 深色版强调色（浅底文字/图标，随主题）
        static var accentDeep: Color {
            switch theme {
            case "ocean":  return skyDeep
            case "sunset": return peachDeep
            case "grape":  return lavenderDeep
            case "mono":   return dyn((0.25, 0.25, 0.28), (0.85, 0.84, 0.87))
            default:       return pinkDeep
            }
        }
        /// 背景光晕四色（随主题轮换主次，粉彩多色始终在场）
        static var washes: [Color] {
            switch theme {
            case "ocean":  return [sky, mint, lavender, pink]
            case "sunset": return [peach, cream, pink, lavender]
            case "grape":  return [lavender, pink, sky, cream]
            case "mono":   return [cream, greyPastel, lavender, sky]
            default:       return [sky, pink, lavender, cream]
            }
        }

        // 旧名兼容（其它页面仍在引用，语义已并入粉彩语言）
        static var lime: Color { accent }
        static var limeWash: Color { washes[0] }
        static var limeDeep: Color { accentDeep }

        /// 墨黑（粗黑标题 / 黑胶囊按钮 / 选中态）
        static let ink = Color(red: 0.09, green: 0.09, blue: 0.11)
        static let inkSoft = Color(red: 0.16, green: 0.15, blue: 0.20)
        /// 卡片底：浅色白、深色深紫灰
        static let card = dyn((1.00, 1.00, 1.00), (0.16, 0.15, 0.20))
        /// 页面底：奶油白 / 深紫近黑
        static let paper = dyn((1.00, 0.98, 0.94), (0.08, 0.07, 0.12))
        /// 浅填充（图标底、次按钮、选中胶囊）
        static let fill = Color(uiColor: UIColor { t in
            t.userInterfaceStyle == .dark
                ? UIColor(white: 1, alpha: 0.10)
                : UIColor(red: 0.96, green: 0.94, blue: 0.97, alpha: 1)
        })
        /// 进度轨道
        static let track = Color(uiColor: UIColor { t in
            t.userInterfaceStyle == .dark
                ? UIColor(white: 1, alpha: 0.14)
                : UIColor(red: 0.92, green: 0.90, blue: 0.95, alpha: 1)
        })
        /// 粉彩卡上的白透小卡（深色模式自动沉降，保证白字可读）
        static let miniCard = Color(uiColor: UIColor { t in
            UIColor(white: 1, alpha: t.userInterfaceStyle == .dark ? 0.12 : 0.55)
        })
        /// 柔和阴影色（粉紫调，非纯黑）
        static let softShadow = Color(red: 0.45, green: 0.40, blue: 0.65).opacity(0.08)
    }
}

// MARK: - 背景：奶油底 + 粉彩多色柔光晕染

struct AppBackgroundModifier: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    func body(content: Content) -> some View {
        let w = DS.Palette.washes
        let glow = scheme == .dark ? 0.40 : 0.55
        return content.background {
            ZStack {
                DS.Palette.paper
                LinearGradient(colors: [w[0].opacity(glow), w[1].opacity(0.45 * glow), .clear],
                               startPoint: .top, endPoint: .bottom)
                    .frame(maxHeight: 520)
                    .frame(maxHeight: .infinity, alignment: .top)
                Circle().fill(w[1].opacity(0.55 * glow))
                    .frame(width: 340, height: 340).blur(radius: 70)
                    .offset(x: 150, y: -190)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                Circle().fill(w[2].opacity(0.45 * glow))
                    .frame(width: 380, height: 380).blur(radius: 80)
                    .offset(x: -170, y: 60)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                Circle().fill(w[3].opacity(0.50 * glow))
                    .frame(width: 360, height: 360).blur(radius: 80)
                    .offset(x: 140, y: 150)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
            }
            .ignoresSafeArea()
        }
    }
}

// MARK: - 卡片：白/粉彩大圆角 + 柔和阴影（透明度随设置）

/// 清爽液态玻璃底（v2.0.3）：薄玻璃、弱高光、无彩色反光、细描边。
/// - 玻璃开关关：纯色清爽卡片（tint 实色 + 细描边 + 轻影），无模糊无反光。
/// - iOS 26+：苹果原生 glassEffect 接口（系统折射/高光/描边），tint 随透明度设置。
/// - 低版本回退：超薄材质 + 近白半透明罩 + 弱顶部高光 + 细描边。
/// 半透明保留——模块盖上去仍能隐约透出背景与小人，但不再油腻。
struct LiquidGlassBackground: ViewModifier {
    var cornerRadius: CGFloat = DS.Radius.card
    var tint: Color = DS.Palette.card
    @AppStorage("ui.glassEnabled") private var glassEnabled: Bool = true
    @AppStorage("ui.glassOpacity") private var glassOpacity: Double = 1.0
    @Environment(\.colorScheme) private var scheme

    @ViewBuilder
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        let o = min(1, max(0, glassOpacity))
        if !glassEnabled {
            content.background {
                ZStack {
                    shape.fill(DS.Palette.card)
                    shape.fill(tint)
                }
                .overlay(shape.strokeBorder(DS.Palette.track.opacity(0.7), lineWidth: 0.8))
                .shadow(color: DS.Palette.softShadow, radius: 10, y: 4)
            }
        } else if #available(iOS 26.0, *) {
            // 苹果原生液态玻璃：系统负责折射、高光与边缘光
            content
                .glassEffect(.regular.tint(tint.opacity(0.10 + 0.22 * o)), in: shape)
                .shadow(color: DS.Palette.softShadow, radius: 10, y: 4)
        } else {
            // 回退清爽玻璃：近白薄罩 + 弱高光 + 细描边，无彩色渐变反光
            let f = 0.30 + 0.35 * o
            content.background {
                ZStack {
                    shape.fill(.ultraThinMaterial)
                    shape.fill(tint.opacity(f))
                    shape.fill(Color.white.opacity(scheme == .dark ? 0.04 : 0.22))
                    shape.fill(LinearGradient(
                        colors: [Color.white.opacity(scheme == .dark ? 0.06 : 0.18), .clear],
                        startPoint: .top, endPoint: .center))
                }
                .overlay(shape.strokeBorder(
                    Color.white.opacity(scheme == .dark ? 0.22 : 0.55), lineWidth: 0.8))
                .shadow(color: DS.Palette.softShadow, radius: 12, y: 5)
            }
        }
    }
}

/// 原生玻璃容器：iOS 26+ 用 GlassEffectContainer 让相邻玻璃件融合/形变，
/// 低版本或关玻璃时直通。底栏、模块组等成组玻璃优先套它。
struct NativeGlassContainer: ViewModifier {
    @AppStorage("ui.glassEnabled") private var glassEnabled: Bool = true
    @ViewBuilder
    func body(content: Content) -> some View {
        if glassEnabled, #available(iOS 26.0, *) {
            GlassEffectContainer(spacing: 12) { content }
        } else {
            content
        }
    }
}

struct GlassBackground: ViewModifier {
    var cornerRadius: CGFloat = DS.Radius.card
    func body(content: Content) -> some View {
        content.modifier(LiquidGlassBackground(cornerRadius: cornerRadius))
    }
}

struct GlassCard: ViewModifier {
    var cornerRadius: CGFloat = DS.Radius.card
    var padding: CGFloat = DS.Space.xl
    func body(content: Content) -> some View {
        content.padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .modifier(GlassBackground(cornerRadius: cornerRadius))
    }
}

/// 粉彩卡：指定粉彩色渐变到奶油/白，右上柔光圆点缀，大圆角柔影。
/// 透明度设置继续生效（越小越透，露出背景光晕）。
struct PastelCard: ViewModifier {
    var tint: Color
    var cornerRadius: CGFloat = DS.Radius.hero
    var padding: CGFloat = 22
    func body(content: Content) -> some View {
        content.padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .modifier(LiquidGlassBackground(cornerRadius: cornerRadius, tint: tint))
    }
}

/// 深色锚点卡：深紫粉彩渐变 + 粉/蓝柔光（兼容其上白字页面，如体重/计时）
struct InkCard: ViewModifier {
    var padding: CGFloat = 22
    func body(content: Content) -> some View {
        content.padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .foregroundStyle(.white)
            .background {
                ZStack {
                    LinearGradient(colors: [Color(red: 0.20, green: 0.16, blue: 0.34),
                                            Color(red: 0.10, green: 0.10, blue: 0.16)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing)
                    Circle().fill(DS.Palette.accent.opacity(0.40))
                        .frame(width: 190, height: 190).blur(radius: 46)
                        .offset(x: 80, y: -90)
                        .frame(maxWidth: .infinity, maxHeight: .infinity,
                               alignment: .topTrailing)
                    Circle().fill(Color(red: 0.35, green: 0.65, blue: 1.00).opacity(0.30))
                        .frame(width: 170, height: 170).blur(radius: 46)
                        .offset(x: -70, y: 90)
                        .frame(maxWidth: .infinity, maxHeight: .infinity,
                               alignment: .bottomLeading)
                }
                .clipShape(RoundedRectangle(cornerRadius: DS.Radius.hero, style: .continuous))
                .shadow(color: Color(red: 0.20, green: 0.14, blue: 0.40).opacity(0.30),
                        radius: 20, y: 9)
            }
    }
}

/// 卡片入场：轻微上浮 + 淡入，index 决定错峰
struct AppearIn: ViewModifier {
    var index: Int = 0
    @State private var shown = false
    func body(content: Content) -> some View {
        content
            .opacity(shown ? 1 : 0)
            .scaleEffect(shown ? 1 : 0.98)
            .offset(y: shown ? 0 : 14)
            .onAppear {
                withAnimation(.spring(response: 0.55, dampingFraction: 0.85)
                    .delay(Double(min(index, 8)) * 0.06)) { shown = true }
            }
    }
}

extension View {
    func glassCard(cornerRadius: CGFloat = DS.Radius.card, padding: CGFloat = DS.Space.xl) -> some View {
        modifier(GlassCard(cornerRadius: cornerRadius, padding: padding))
    }
    func pastelCard(tint: Color, cornerRadius: CGFloat = DS.Radius.hero,
                    padding: CGFloat = 22) -> some View {
        modifier(PastelCard(tint: tint, cornerRadius: cornerRadius, padding: padding))
    }
    func inkCard(padding: CGFloat = 22) -> some View { modifier(InkCard(padding: padding)) }
    func glassPill() -> some View { modifier(GlassBackground(cornerRadius: 999)) }
    /// 液态玻璃模块卡（三尺寸网格共用）：半透明透出底层小人
    func liquidGlassCard(tint: Color = DS.Palette.card,
                         cornerRadius: CGFloat = 28, padding insets: CGFloat = 18) -> some View {
        padding(insets)
            .frame(maxWidth: .infinity, alignment: .leading)
            .modifier(LiquidGlassBackground(cornerRadius: cornerRadius, tint: tint))
    }
    func appearIn(_ index: Int = 0) -> some View { modifier(AppearIn(index: index)) }
    /// iOS 26+ 原生 GlassEffectContainer 包裹（关玻璃/低版本直通）
    func nativeGlassContainer() -> some View { modifier(NativeGlassContainer()) }
    /// accent 参数保留兼容旧调用；背景统一粉彩光晕
    func appBackground(accent: Color) -> some View { modifier(AppBackgroundModifier()) }
}

// MARK: - 排版组件

/// 页面标题：粉彩眉题胶囊 + 粗黑大标题 + 灰副题
struct PageHeader: View {
    var eyebrow: String
    var title: String
    var subtitle: String? = nil
    var accent: Color = DS.Palette.accentDeep
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Circle().fill(DS.Palette.accent).frame(width: 8, height: 8)
                Text(eyebrow).font(.caption.weight(.bold))
            }
            .padding(.horizontal, 12).padding(.vertical, 6)
            .background(Capsule().fill(accent.opacity(0.16)))
            .overlay(Capsule().strokeBorder(Color.white.opacity(0.55), lineWidth: 1))
            Text(title)
                .font(DS.TypeScale.pageTitle)
                .kerning(-0.5)
                .lineSpacing(1)
            if let subtitle {
                Text(subtitle)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 10)
        .padding(.bottom, 2)
    }
}

/// 区块标题：粉彩圆形图标 + 粗黑标题
struct SectionTitle: View {
    var title: String
    var systemImage: String? = nil
    var tint: Color = DS.Palette.lavender
    var iconColor: Color = DS.Palette.lavenderDeep
    var body: some View {
        HStack(spacing: 9) {
            if let systemImage {
                Image(systemName: systemImage)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(iconColor)
                    .frame(width: 34, height: 34)
                    .background(Circle().fill(tint))
                    .overlay(Circle().strokeBorder(Color.white.opacity(0.6), lineWidth: 1))
            }
            Text(title).font(.system(size: 20, weight: .bold, design: .rounded)).kerning(-0.3)
        }
    }
}

/// 大数字指标：粉彩点 + 小灰标签在上、粗黑数字在下
struct StatTile: View {
    var value: String
    var label: String
    var accent: Color = .primary
    var onInk: Bool = false
    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 5) {
                Circle()
                    .fill(onInk ? DS.Palette.accent
                          : (accent == .primary ? DS.Palette.pinkDeep : accent))
                    .frame(width: 7, height: 7)
                Text(label)
                    .font(.subheadline)
                    .foregroundStyle(onInk ? Color.white.opacity(0.60) : Color.secondary)
                    .lineLimit(1)
            }
            Text(value)
                .font(DS.TypeScale.statValue)
                .kerning(-0.5).monospacedDigit()
                .foregroundStyle(onInk ? Color.white : accent)
                .lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// 进度环：粗环圆头 + 柔光，轨道粉彩灰
struct ProgressRing: View {
    var progress: Double
    var color: Color = DS.Palette.pinkDeep
    var lineWidth: CGFloat = 13
    var trackColor: Color = DS.Palette.track
    var body: some View {
        ZStack {
            Circle().stroke(trackColor, lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: min(1, max(0, progress)))
                .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .shadow(color: color.opacity(0.35), radius: 6, y: 2)
                .animation(.spring(response: 0.7, dampingFraction: 0.85), value: progress)
        }
    }
}

/// 进度条：加粗圆头粉彩条
struct PaperBar: View {
    var ratio: Double
    var color: Color
    var height: CGFloat = 8
    var trackColor: Color = DS.Palette.track
    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(trackColor)
                Capsule().fill(color)
                    .frame(width: max(height, geo.size.width * min(1, max(0, ratio))))
                    .animation(.spring(response: 0.6, dampingFraction: 0.85), value: ratio)
            }
        }
        .frame(height: height)
    }
}

/// 粉彩柱状图：圆头柱，越高越浓、最高柱实色；无数据画基线占位，不编造
struct PastelBarChart: View {
    var values: [Double]
    var color: Color
    var height: CGFloat = 64
    var body: some View {
        let peak = max(values.max() ?? 0, 0.0001)
        return HStack(alignment: .bottom, spacing: 6) {
            if values.isEmpty {
                Capsule().fill(color.opacity(0.25)).frame(height: 5)
            } else {
                ForEach(Array(values.enumerated()), id: \.offset) { _, v in
                    let r = min(1, max(0, v / peak))
                    Capsule()
                        .fill(color.opacity(v <= 0 ? 0.18 : 0.32 + 0.68 * r))
                        .frame(maxWidth: .infinity)
                        .frame(height: max(7, height * CGFloat(r)))
                }
            }
        }
        .frame(height: height, alignment: .bottom)
        .animation(.spring(response: 0.6, dampingFraction: 0.85), value: values)
    }
}

/// 宏量营养块：粗黑数值 / 目标、粉彩条、点缀标签在下
struct MacroBar: View {
    var title: String
    var value: Double
    var target: Double
    var unit: String = "g"
    var color: Color
    private var ratio: Double { target > 0 ? value / target : 0 }
    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text("\(Int(value.rounded()))")
                    .font(.system(size: 24, weight: .heavy, design: .rounded))
                    .kerning(-0.5).monospacedDigit()
                Text("/\(Int(target.rounded())) \(unit)")
                    .font(.subheadline).foregroundStyle(.secondary).monospacedDigit()
            }
            PaperBar(ratio: ratio, color: ratio > 1 ? DS.Semantic.bad : color)
            HStack(spacing: 5) {
                Circle().fill(color).frame(width: 7, height: 7)
                Text(title).font(.subheadline).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// 主按钮：黑色胶囊 + 白色粗字（粉彩语言的主行动；accent 仅兼容旧调用）
struct PrimaryButtonStyle: ButtonStyle {
    var accent: Color = DS.Palette.accent
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 17, weight: .bold, design: .rounded))
            .foregroundStyle(.white)
            .padding(.vertical, 16)
            .frame(maxWidth: .infinity, minHeight: DS.minTouch)
            .background(Capsule().fill(DS.Palette.ink))
            .shadow(color: Color.black.opacity(0.20), radius: 14, y: 6)
            .opacity(configuration.isPressed ? 0.88 : 1)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(.spring(response: 0.3, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

/// 次按钮：白胶囊 + 粗黑字 + 柔影
struct SecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 16, weight: .bold, design: .rounded))
            .foregroundStyle(.primary)
            .padding(.horizontal, 20).padding(.vertical, 12)
            .frame(minHeight: DS.minTouch)
            .background(Capsule().fill(DS.Palette.card))
            .overlay(Capsule().strokeBorder(DS.Palette.track, lineWidth: 1))
            .shadow(color: DS.Palette.softShadow, radius: 10, y: 4)
            .opacity(configuration.isPressed ? 0.85 : 1)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
    }
}

/// 圆形图标按钮：粉彩/白圆底 + 柔影，次级动作入口
struct CircleIconButton: View {
    var systemImage: String
    var background: Color = DS.Palette.card
    var foreground: Color = .primary
    var size: CGFloat = 44
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: size * 0.38, weight: .bold))
                .foregroundStyle(foreground)
                .frame(width: size, height: size)
                .background(Circle().fill(background))
                .overlay(Circle().strokeBorder(Color.white.opacity(0.65), lineWidth: 1))
                .shadow(color: DS.Palette.softShadow, radius: 10, y: 4)
        }
        .buttonStyle(.plain)
    }
}

/// Chips：粉彩胶囊，选中态黑底白字
struct ChipButton: View {
    var title: String
    var systemImage: String? = nil
    var accent: Color = DS.Palette.accent
    var selected: Bool = false
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                if let systemImage { Image(systemName: systemImage).font(.caption.weight(.bold)) }
                Text(title).font(.subheadline.weight(.bold))
            }
            .padding(.horizontal, 15).padding(.vertical, 10)
            .foregroundStyle(selected ? Color.white : Color.primary)
            .background(Capsule().fill(selected ? DS.Palette.ink : accent.opacity(0.22)))
            .overlay(Capsule().strokeBorder(
                selected ? Color.clear : Color.white.opacity(0.6), lineWidth: 1))
            .shadow(color: DS.Palette.softShadow, radius: selected ? 10 : 6, y: 3)
        }.buttonStyle(.plain)
    }
}

/// 粉彩卡上的小标签：白透胶囊 + 粗黑字
struct InkChip: View {
    var title: String
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        Text(title)
            .font(.subheadline.weight(.bold))
            .foregroundStyle(.primary)
            .padding(.horizontal, 14).padding(.vertical, 7)
            .background(Capsule().fill(scheme == .dark
                                       ? Color.white.opacity(0.14)
                                       : Color.white.opacity(0.70)))
            .overlay(Capsule().strokeBorder(Color.white.opacity(0.6), lineWidth: 1))
    }
}

/// 一周日期条：星期小字 + 日期圆，选中黑圆白字、完成粉彩环
struct WeekStrip: View {
    struct Day: Identifiable {
        var id: Int
        var weekday: String
        var dayNumber: Int
        var done: Bool = false
        var isToday: Bool = false
    }
    var days: [Day]
    @Binding var selected: Int
    var body: some View {
        HStack(spacing: 6) {
            ForEach(days) { d in
                Button { selected = d.id } label: {
                    VStack(spacing: 7) {
                        Text(d.weekday)
                            .font(.caption.weight(selected == d.id ? .bold : .medium))
                            .foregroundStyle(selected == d.id ? Color.primary : Color.secondary)
                        Text("\(d.dayNumber)")
                            .font(.system(size: 19, weight: .heavy, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(selected == d.id ? Color.white : Color.primary)
                            .frame(width: 44, height: 44)
                            .background(Circle().fill(selected == d.id
                                                      ? DS.Palette.ink : DS.Palette.card))
                            .overlay(Circle().strokeBorder(
                                d.done ? DS.Palette.mintDeep
                                    : (d.isToday ? DS.Palette.pinkDeep
                                       : DS.Palette.track),
                                lineWidth: d.done || d.isToday ? 2.5 : 1.5))
                            .shadow(color: DS.Palette.softShadow, radius: 6, y: 3)
                    }
                    .padding(.vertical, 8)
                    .frame(maxWidth: .infinity)
                    .background(RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .fill(selected == d.id ? DS.Palette.cream : Color.clear))
                }
                .buttonStyle(.plain)
            }
        }
    }
}

// MARK: - 设计 Token

enum DS {
    enum Space {
        static let xs: CGFloat = 4
        static let s: CGFloat = 8
        static let m: CGFloat = 12
        static let l: CGFloat = 16
        static let xl: CGFloat = 20
        static let xxl: CGFloat = 24
        static let section: CGFloat = 16
        static let pageH: CGFloat = 20
    }
    enum Radius {
        static let inner: CGFloat = 18
        static let tile: CGFloat = 28
        static let card: CGFloat = 32
        static let hero: CGFloat = 36
        static let pill: CGFloat = 999
    }
    enum TypeScale {
        /// 粗黑大标题（Heavy 圆体）
        static let pageTitle = Font.system(size: 38, weight: .heavy, design: .rounded)
        static let cardTitle = Font.system(size: 28, weight: .heavy, design: .rounded)
        /// 粗黑大数字
        static let heroNumber = Font.system(size: 56, weight: .heavy, design: .rounded)
        static let tileValue = Font.system(size: 27, weight: .heavy, design: .rounded)
        static let statValue = Font.system(size: 30, weight: .heavy, design: .rounded)
        static let tileTitle = Font.subheadline.weight(.semibold)
        static let caption = Font.caption
    }
    /// 语义色：粉彩深色版映射（蛋白粉、碳水橙、脂肪蓝、睡眠紫…）
    enum Semantic {
        static let good = DS.Palette.mintDeep
        static let warn = DS.Palette.peachDeep
        static let bad = dyn((0.92, 0.25, 0.35), (1.00, 0.55, 0.60))
        static let neutral = Color.secondary
        static let calories = DS.Palette.peachDeep
        static let protein = DS.Palette.pinkDeep
        static let carbs = DS.Palette.creamDeep
        static let fat = DS.Palette.skyDeep
        static let steps = DS.Palette.mintDeep
        static let sleep = DS.Palette.lavenderDeep
        static let recovery = DS.Palette.mintDeep
        static let weight = DS.Palette.lavenderDeep
    }
    static let minTouch: CGFloat = 44
}

// MARK: - 数据瓷砖（粉彩版）

enum TileStatus {
    case good, warn, bad, neutral
    var color: Color {
        switch self {
        case .good: return DS.Semantic.good
        case .warn: return DS.Semantic.warn
        case .bad: return DS.Semantic.bad
        case .neutral: return DS.Semantic.neutral
        }
    }
    var label: String {
        switch self {
        case .good: return "状态好"
        case .warn: return "注意"
        case .bad: return "要调整"
        case .neutral: return "暂无数据"
        }
    }
}

/// 小趋势线：粉彩折线 + 面积晕染 + 末点；数据不足画虚线占位，不编造
struct Sparkline: View {
    var values: [Double]
    var color: Color
    var height: CGFloat = 30
    var body: some View {
        GeometryReader { geo in
            if values.count >= 2, let lo = values.min(), let hi = values.max() {
                let span = max(hi - lo, 0.0001)
                let pts: [CGPoint] = values.enumerated().map { i, v in
                    CGPoint(x: geo.size.width * CGFloat(i) / CGFloat(values.count - 1),
                            y: geo.size.height - 3 - (geo.size.height - 6) * CGFloat((v - lo) / span))
                }
                ZStack {
                    Path { p in
                        p.move(to: CGPoint(x: pts[0].x, y: geo.size.height))
                        pts.forEach { p.addLine(to: $0) }
                        if let last = pts.last {
                            p.addLine(to: CGPoint(x: last.x, y: geo.size.height))
                        }
                        p.closeSubpath()
                    }
                    .fill(LinearGradient(colors: [color.opacity(0.28), color.opacity(0.02)],
                                         startPoint: .top, endPoint: .bottom))
                    Path { p in
                        p.move(to: pts[0])
                        pts.dropFirst().forEach { p.addLine(to: $0) }
                    }
                    .stroke(color, style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
                    if let last = pts.last {
                        Circle().fill(color).frame(width: 8, height: 8)
                            .overlay(Circle().strokeBorder(Color.white, lineWidth: 2))
                            .position(last)
                    }
                }
            } else {
                Path { p in
                    p.move(to: CGPoint(x: 0, y: geo.size.height / 2))
                    p.addLine(to: CGPoint(x: geo.size.width, y: geo.size.height / 2))
                }
                .stroke(color.opacity(0.35), style: StrokeStyle(lineWidth: 1.5, dash: [4, 4]))
            }
        }
        .frame(height: height)
    }
}

/// 数据瓷砖：粉彩晕染底 + 圆形图标 + 粗黑数字 + 柱状图/进度条，整块可点
struct DataTile: View {
    var title: String
    var systemImage: String
    var value: String
    var subtitle: String
    var color: Color
    var status: TileStatus = .neutral
    var progress: Double? = nil
    var spark: [Double] = []
    var minHeight: CGFloat = 150
    var action: () -> Void

    var body: some View {
        let tint = color == .primary ? DS.Palette.pinkDeep : color
        return Button(action: action) {
            VStack(alignment: .leading, spacing: DS.Space.s) {
                HStack(spacing: DS.Space.s) {
                    Image(systemName: systemImage)
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(tint)
                        .frame(width: 36, height: 36)
                        .background(Circle().fill(tint.opacity(0.18)))
                        .overlay(Circle().strokeBorder(Color.white.opacity(0.6), lineWidth: 1))
                    Text(title).font(DS.TypeScale.tileTitle).foregroundStyle(.secondary)
                    Spacer()
                    Circle().fill(status.color).frame(width: 9, height: 9)
                        .overlay(Circle().strokeBorder(Color.white, lineWidth: 1.5))
                }
                Text(value)
                    .font(DS.TypeScale.tileValue).kerning(-0.5).monospacedDigit()
                    .foregroundStyle(.primary)
                    .lineLimit(1).minimumScaleFactor(0.65)
                Text(subtitle)
                    .font(DS.TypeScale.caption).foregroundStyle(.secondary)
                    .lineLimit(2).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                if spark.count >= 2 {
                    PastelBarChart(values: spark, color: tint, height: 36)
                } else if let progress {
                    PaperBar(ratio: progress, color: tint)
                        .padding(.vertical, 12)
                } else {
                    PastelBarChart(values: [], color: tint, height: 36)
                }
            }
            .padding(DS.Space.l)
            .frame(maxWidth: .infinity, minHeight: minHeight, alignment: .topLeading)
            .modifier(LiquidGlassBackground(cornerRadius: DS.Radius.tile, tint: tint.opacity(0.16)))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(title) \(value)，\(subtitle)，\(status.label)，点开看详情")
    }
}

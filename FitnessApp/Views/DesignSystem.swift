import SwiftUI

/// 设计系统：扁平黑白线条 + 圆角 R 角 + 纸纹质感（无液态玻璃）。
/// 招牌特征：
/// - 纸白/墨黑底，卡片为实色填充 + 1.5pt 墨线描边 + 细阴影，表面覆一层纸纹颗粒
/// - 全部颜色为动态黑白灰阶：夜间模式自动反色（黑底白线），不强制浅色
/// - 粗黑大标题、黑胶囊主按钮（夜间白胶囊黑字）、描边胶囊次按钮/Chips
/// - 进度环/条/柱状图以灰阶深浅区分，不再使用彩色
/// 兼容说明：glassCard / liquidGlassCard / nativeGlassContainer / glassPill /
/// pastelCard / inkCard、lime/limeWash/limeDeep、sky/pink 等旧名全部保留，
/// 实现已改为扁平描边圆角卡，其它页面无需改名；主题键与玻璃开关/透明度
/// 设置不再影响渲染（保留存储键，避免旧存档解码问题）。

// MARK: - 动态色（浅色墨线纸白 / 深色自动反色）

private func dyn(_ light: (Double, Double, Double),
                 _ dark: (Double, Double, Double)) -> Color {
    Color(uiColor: UIColor { t in
        let c = t.userInterfaceStyle == .dark ? dark : light
        return UIColor(red: c.0, green: c.1, blue: c.2, alpha: 1)
    })
}

/// 灰阶动态色：light/dark 为 0（黑）~1（白）的灰度
private func dynG(_ light: Double, _ dark: Double) -> Color {
    dyn((light, light, light), (dark, dark, dark))
}

/// 带透明度的动态黑/白（描边、阴影用）
private func dynA(lightWhite: Double, lightAlpha: Double,
                  darkWhite: Double, darkAlpha: Double) -> Color {
    Color(uiColor: UIColor { t in
        t.userInterfaceStyle == .dark
            ? UIColor(white: darkWhite, alpha: darkAlpha)
            : UIColor(white: lightWhite, alpha: lightAlpha)
    })
}

// MARK: - 调色板（黑白灰阶）

extension DS {
    enum Palette {
        /// 当前主题键（设置里可调，UserDefaults 实时读取；所有主题统一渲染黑白灰）
        static var theme: String { UserDefaults.standard.string(forKey: "ui.theme") ?? "lime" }

        // 旧粉彩名兼容：现为不同深浅的灰阶填充（卡片/图标底/轮换取色）
        static let sky        = dynG(0.92, 0.18)
        static let pink       = dynG(0.88, 0.22)
        static let lavender   = dynG(0.84, 0.26)
        static let peach      = dynG(0.90, 0.20)
        static let cream      = dynG(0.96, 0.15)
        static let mint       = dynG(0.86, 0.24)
        static let greyPastel = dynG(0.94, 0.17)

        // 旧粉彩深色名兼容：现为灰阶深色版（浅底上的文字/图标/柱体；夜间转亮）
        static let skyDeep      = dynG(0.35, 0.75)
        static let pinkDeep     = dynG(0.15, 0.92)
        static let lavenderDeep = dynG(0.45, 0.68)
        static let peachDeep    = dynG(0.25, 0.85)
        static let creamDeep    = dynG(0.55, 0.60)
        static let mintDeep     = dynG(0.30, 0.80)

        /// 灰阶轮换（Chips / 瓷砖 / 装饰按序取色，深浅交替）
        static let pastelCycle: [Color] = [pink, sky, lavender, peach, cream, mint]
        static let pastelDeepCycle: [Color] = [pinkDeep, skyDeep, lavenderDeep,
                                               peachDeep, creamDeep, mintDeep]

        /// 强调色：即墨色（夜间自动反白）
        static var accent: Color { ink }
        /// 深色版强调色（浅底文字/图标）
        static var accentDeep: Color { ink }
        /// 背景晕染灰阶（兼容旧引用；背景现为纸纹，不再画彩色光晕）
        static var washes: [Color] { [sky, pink, lavender, cream] }

        // 旧名兼容（其它页面仍在引用，语义已并入黑白语言）
        static var lime: Color { accent }
        static var limeWash: Color { washes[0] }
        static var limeDeep: Color { accentDeep }

        /// 墨色：浅色近黑、夜间近白（标题/主按钮底/选中态/描边）
        static let ink = dynG(0.07, 0.96)
        static let inkSoft = dynG(0.28, 0.80)
        /// 墨色之上的前景：与 ink 相反（黑底白字 / 白底黑字）
        static let onInk = dynG(1.00, 0.07)
        /// 卡片底：浅色纯白、夜间深灰
        static let card = dynG(1.00, 0.11)
        /// 页面底：纸白 / 近黑
        static let paper = dynG(0.98, 0.06)
        /// 浅填充（图标底、次按钮、选中胶囊底）
        static let fill = dynG(0.94, 0.17)
        /// 进度轨道
        static let track = dynG(0.88, 0.23)
        /// 卡内小卡底（深浅两端都与卡面拉开一档，保证文字可读）
        static let miniCard = dynG(0.94, 0.20)
        /// 主描边：近实墨线（夜间近实白线）
        static let line = dynA(lightWhite: 0, lightAlpha: 0.88,
                               darkWhite: 1, darkAlpha: 0.88)
        /// 次描边：淡线（分隔、轨道边）
        static let lineSoft = dynA(lightWhite: 0, lightAlpha: 0.16,
                                   darkWhite: 1, darkAlpha: 0.20)
        /// 细阴影色（夜间加深，避免白卡浮在黑底上发灰）
        static let softShadow = dynA(lightWhite: 0, lightAlpha: 0.10,
                                     darkWhite: 0, darkAlpha: 0.45)
    }
}

// MARK: - 纸纹颗粒（确定性伪随机噪点 + 短纤维，无图片资源）

/// 纸纹层：细小噪点与短纤维，浅色为淡墨点、夜间为淡白点。
/// 纯 Canvas 静态绘制，不拦截触摸；ruled 时叠加笔记本横线。
struct PaperGrain: View {
    var count: Int = 420
    /// 强制颗粒明暗（反色卡用）；nil 时跟随系统外观
    var onDark: Bool? = nil
    var ruled: Bool = false
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let dark = onDark ?? (scheme == .dark)
        return Canvas { ctx, size in
            guard size.width > 1, size.height > 1 else { return }
            var seed: UInt64 = 0x9E3779B97F4A7C15
            func next() -> Double {
                seed ^= seed << 13
                seed ^= seed >> 7
                seed ^= seed << 17
                return Double(seed % 10000) / 10000.0
            }
            if ruled {
                let lineColor = dark ? Color.white.opacity(0.035)
                                     : Color.black.opacity(0.04)
                var y: CGFloat = 30
                while y < size.height {
                    var p = Path()
                    p.move(to: CGPoint(x: 0, y: y))
                    p.addLine(to: CGPoint(x: size.width, y: y))
                    ctx.stroke(p, with: .color(lineColor), lineWidth: 1)
                    y += 30
                }
            }
            let areaCount = Int(size.width * size.height / 2400)
            let n = min(900, max(60, min(count, areaCount)))
            let w = Double(size.width)
            let h = Double(size.height)
            for i in 0..<n {
                let x = next() * w
                let y = next() * h
                let a = 0.025 + next() * 0.05
                let c = dark ? Color.white.opacity(a) : Color.black.opacity(a)
                if i % 7 == 0 {
                    // 短纤维
                    let len = 3 + next() * 6
                    let ang = next() * Double.pi
                    var p = Path()
                    p.move(to: CGPoint(x: CGFloat(x), y: CGFloat(y)))
                    p.addLine(to: CGPoint(x: CGFloat(x + len * cos(ang)),
                                          y: CGFloat(y + len * sin(ang))))
                    ctx.stroke(p, with: .color(c), lineWidth: 0.7)
                } else {
                    let r = 0.5 + next() * 0.9
                    ctx.fill(Path(ellipseIn: CGRect(x: CGFloat(x), y: CGFloat(y),
                                                    width: CGFloat(r),
                                                    height: CGFloat(r))),
                             with: .color(c))
                }
            }
        }
        .allowsHitTesting(false)
    }
}

// MARK: - 背景：纸白底 + 纸纹 + 横线（夜间自动反色）

struct AppBackgroundModifier: ViewModifier {
    func body(content: Content) -> some View {
        content.background {
            ZStack {
                DS.Palette.paper
                LinearGradient(colors: [DS.Palette.fill.opacity(0.55), .clear],
                               startPoint: .top, endPoint: .center)
                PaperGrain(count: 760, ruled: true)
            }
            .ignoresSafeArea()
        }
    }
}

// MARK: - 卡片：扁平实色 + 墨线描边 + 纸纹 + 细阴影（旧玻璃 API 名保留）

/// 扁平卡底（旧名 LiquidGlassBackground 保留兼容）：实色填充、1.5pt 描边、
/// 纸纹颗粒、细阴影。tint 叠在卡底之上：不透明灰阶即整卡换灰，
/// 半透明则与卡底混合。无模糊、无反光、无任何玻璃效果。
struct LiquidGlassBackground: ViewModifier {
    var cornerRadius: CGFloat = DS.Radius.card
    var tint: Color = DS.Palette.card

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        return content.background {
            ZStack {
                shape.fill(DS.Palette.card)
                shape.fill(tint)
                PaperGrain(count: 170).clipShape(shape)
            }
            .overlay(shape.strokeBorder(DS.Palette.line, lineWidth: 1.5))
            .shadow(color: DS.Palette.softShadow, radius: 6, y: 3)
        }
    }
}

/// 旧名保留：原为 iOS 26 玻璃容器，现直通（扁平风格无需容器融合）。
struct NativeGlassContainer: ViewModifier {
    func body(content: Content) -> some View { content }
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

/// 灰阶卡（旧名 PastelCard 保留）：指定灰阶 tint 整卡填充，描边纸纹同扁平卡。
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

/// 反色锚点卡：墨底 + 反色字（夜间白底黑字），描边纸纹同扁平卡。
/// 卡内 .primary/.secondary 随反色环境自动适配。
struct InkCard: ViewModifier {
    var padding: CGFloat = 22
    @Environment(\.colorScheme) private var scheme
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: DS.Radius.hero, style: .continuous)
        let dark = scheme == .dark
        return content.padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .foregroundStyle(dark ? Color.black : Color.white)
            .environment(\.colorScheme, dark ? .light : .dark)
            .background {
                ZStack {
                    shape.fill(dark ? Color(white: 0.96) : Color(white: 0.07))
                    PaperGrain(count: 170, onDark: !dark).clipShape(shape)
                }
                .overlay(shape.strokeBorder(DS.Palette.line, lineWidth: 1.5))
                .shadow(color: DS.Palette.softShadow, radius: 8, y: 4)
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
    /// 扁平模块卡（三尺寸网格共用；旧名保留）
    func liquidGlassCard(tint: Color = DS.Palette.card,
                         cornerRadius: CGFloat = 24, padding insets: CGFloat = 18) -> some View {
        padding(insets)
            .frame(maxWidth: .infinity, alignment: .leading)
            .modifier(LiquidGlassBackground(cornerRadius: cornerRadius, tint: tint))
    }
    func appearIn(_ index: Int = 0) -> some View { modifier(AppearIn(index: index)) }
    /// 旧名保留：现直通，不再包裹任何玻璃容器
    func nativeGlassContainer() -> some View { modifier(NativeGlassContainer()) }
    /// accent 参数保留兼容旧调用；背景统一纸纹
    func appBackground(accent: Color) -> some View { modifier(AppBackgroundModifier()) }
}

// MARK: - 排版组件

/// 页面标题：描边眉题胶囊 + 粗黑大标题 + 灰副题
struct PageHeader: View {
    var eyebrow: String
    var title: String
    var subtitle: String? = nil
    var accent: Color = DS.Palette.accentDeep
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Circle().fill(DS.Palette.ink).frame(width: 8, height: 8)
                Text(eyebrow).font(.caption.weight(.bold))
            }
            .padding(.horizontal, 12).padding(.vertical, 6)
            .background(Capsule().fill(DS.Palette.card))
            .overlay(Capsule().strokeBorder(DS.Palette.line, lineWidth: 1.2))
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

/// 区块标题：描边圆形图标 + 粗黑标题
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
                    .overlay(Circle().strokeBorder(DS.Palette.line, lineWidth: 1.2))
            }
            Text(title).font(.system(size: 20, weight: .bold, design: .rounded)).kerning(-0.3)
        }
    }
}

/// 大数字指标：墨点 + 小灰标签在上、粗黑数字在下
struct StatTile: View {
    var value: String
    var label: String
    var accent: Color = .primary
    var onInk: Bool = false
    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 5) {
                Circle()
                    .fill(onInk ? DS.Palette.onInk
                          : (accent == .primary ? DS.Palette.ink : accent))
                    .frame(width: 7, height: 7)
                Text(label)
                    .font(.subheadline)
                    .foregroundStyle(onInk ? DS.Palette.onInk.opacity(0.65) : Color.secondary)
                    .lineLimit(1)
            }
            Text(value)
                .font(DS.TypeScale.statValue)
                .kerning(-0.5).monospacedDigit()
                .foregroundStyle(onInk ? DS.Palette.onInk : accent)
                .lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// 进度环：粗环圆头墨线，轨道淡灰，无辉光
struct ProgressRing: View {
    var progress: Double
    var color: Color = DS.Palette.ink
    var lineWidth: CGFloat = 13
    var trackColor: Color = DS.Palette.track
    var body: some View {
        ZStack {
            Circle().stroke(trackColor, lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: min(1, max(0, progress)))
                .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(.spring(response: 0.7, dampingFraction: 0.85), value: progress)
        }
    }
}

/// 进度条：加粗圆头墨条 + 淡描边轨道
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
            .overlay(Capsule().strokeBorder(DS.Palette.lineSoft, lineWidth: 1))
        }
        .frame(height: height)
    }
}

/// 灰阶柱状图：圆头柱，越高越浓、最高柱实墨；无数据画基线占位，不编造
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
        .overlay(alignment: .bottom) {
            Rectangle().fill(DS.Palette.lineSoft).frame(height: 1)
        }
        .animation(.spring(response: 0.6, dampingFraction: 0.85), value: values)
    }
}

/// 宏量营养块：粗黑数值 / 目标、墨条、点缀标签在下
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

/// 主按钮：墨胶囊 + 反色粗字 + 描边细影（accent 仅兼容旧调用）
struct PrimaryButtonStyle: ButtonStyle {
    var accent: Color = DS.Palette.accent
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 17, weight: .bold, design: .rounded))
            .foregroundStyle(DS.Palette.onInk)
            .padding(.vertical, 16)
            .frame(maxWidth: .infinity, minHeight: DS.minTouch)
            .background(Capsule().fill(DS.Palette.ink))
            .overlay(Capsule().strokeBorder(DS.Palette.line, lineWidth: 1.5))
            .shadow(color: DS.Palette.softShadow, radius: 6, y: 3)
            .opacity(configuration.isPressed ? 0.88 : 1)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(.spring(response: 0.3, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

/// 次按钮：纸白胶囊 + 粗黑字 + 墨线描边
struct SecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 16, weight: .bold, design: .rounded))
            .foregroundStyle(.primary)
            .padding(.horizontal, 20).padding(.vertical, 12)
            .frame(minHeight: DS.minTouch)
            .background(Capsule().fill(DS.Palette.card))
            .overlay(Capsule().strokeBorder(DS.Palette.line, lineWidth: 1.5))
            .shadow(color: DS.Palette.softShadow, radius: 5, y: 2)
            .opacity(configuration.isPressed ? 0.85 : 1)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
    }
}

/// 圆形图标按钮：实色圆底 + 墨线描边，次级动作入口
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
                .overlay(Circle().strokeBorder(DS.Palette.line, lineWidth: 1.2))
                .shadow(color: DS.Palette.softShadow, radius: 5, y: 2)
        }
        .buttonStyle(.plain)
    }
}

/// Chips：描边胶囊，选中态墨底反色字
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
            .foregroundStyle(selected ? DS.Palette.onInk : Color.primary)
            .background(Capsule().fill(selected ? DS.Palette.ink : DS.Palette.card))
            .overlay(Capsule().strokeBorder(DS.Palette.line, lineWidth: 1.2))
            .shadow(color: DS.Palette.softShadow, radius: 4, y: 2)
        }.buttonStyle(.plain)
    }
}

/// 卡内小标签：填充胶囊 + 描边 + 粗字
struct InkChip: View {
    var title: String
    var body: some View {
        Text(title)
            .font(.subheadline.weight(.bold))
            .foregroundStyle(.primary)
            .padding(.horizontal, 14).padding(.vertical, 7)
            .background(Capsule().fill(DS.Palette.fill))
            .overlay(Capsule().strokeBorder(DS.Palette.line, lineWidth: 1.2))
    }
}

/// 一周日期条：星期小字 + 日期圆，选中墨圆反色字、完成实线环、今日虚线环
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
                            .foregroundStyle(selected == d.id ? DS.Palette.onInk : Color.primary)
                            .frame(width: 44, height: 44)
                            .background(Circle().fill(selected == d.id
                                                      ? DS.Palette.ink : DS.Palette.card))
                            .overlay(Circle().strokeBorder(
                                d.done || d.isToday ? DS.Palette.line : DS.Palette.lineSoft,
                                style: StrokeStyle(lineWidth: d.done || d.isToday ? 2 : 1.2,
                                                   dash: d.isToday && !d.done ? [4, 3] : [])))
                    }
                    .padding(.vertical, 8)
                    .frame(maxWidth: .infinity)
                    .background(RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(selected == d.id ? DS.Palette.fill : Color.clear))
                    .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .strokeBorder(selected == d.id ? DS.Palette.lineSoft : Color.clear,
                                      lineWidth: 1))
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
        static let inner: CGFloat = 14
        static let tile: CGFloat = 20
        static let card: CGFloat = 24
        static let hero: CGFloat = 28
        static let pill: CGFloat = 999
    }
    /// 线宽：hairline 分隔 / regular 描边 / bold 强调环
    enum Line {
        static let hairline: CGFloat = 1
        static let regular: CGFloat = 1.5
        static let bold: CGFloat = 2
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
    /// 语义色：灰阶深浅映射（bad 最浓、warn 中灰、good 次浓；靠标签与深浅区分）
    enum Semantic {
        static let good = dynG(0.20, 0.85)
        static let warn = dynG(0.50, 0.55)
        static let bad = dynG(0.05, 0.98)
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

// MARK: - 数据瓷砖（黑白线条版）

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

/// 小趋势线：墨线折线 + 淡灰面积 + 末点描边；数据不足画虚线占位，不编造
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
                    .fill(LinearGradient(colors: [color.opacity(0.18), color.opacity(0.02)],
                                         startPoint: .top, endPoint: .bottom))
                    Path { p in
                        p.move(to: pts[0])
                        pts.dropFirst().forEach { p.addLine(to: $0) }
                    }
                    .stroke(color, style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                    if let last = pts.last {
                        Circle().fill(DS.Palette.card).frame(width: 8, height: 8)
                            .overlay(Circle().strokeBorder(color, lineWidth: 2))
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

/// 数据瓷砖：描边圆角卡 + 描边圆形图标 + 粗黑数字 + 柱状图/进度条，整块可点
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
        let tint = color == .primary ? DS.Palette.ink : color
        return Button(action: action) {
            VStack(alignment: .leading, spacing: DS.Space.s) {
                HStack(spacing: DS.Space.s) {
                    Image(systemName: systemImage)
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(tint)
                        .frame(width: 36, height: 36)
                        .background(Circle().fill(DS.Palette.fill))
                        .overlay(Circle().strokeBorder(DS.Palette.line, lineWidth: 1.2))
                    Text(title).font(DS.TypeScale.tileTitle).foregroundStyle(.secondary)
                    Spacer()
                    Circle().fill(status.color).frame(width: 9, height: 9)
                        .overlay(Circle().strokeBorder(DS.Palette.line, lineWidth: 1))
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
            .modifier(LiquidGlassBackground(cornerRadius: DS.Radius.tile,
                                            tint: DS.Palette.card))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(title) \(value)，\(subtitle)，\(status.label)，点开看详情")
    }
}

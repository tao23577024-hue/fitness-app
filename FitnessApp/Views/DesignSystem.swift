import SwiftUI

/// 设计系统：对齐 GYM Paper（designermetehan-coder/gym-paper，MIT）的视觉语言，
/// 独立实现、未复制其品牌资产，署名见 THIRD_PARTY_NOTICES.md。
/// 其招牌特征（对照仓库截图与 DESIGN.md 提炼）：
/// - 青柠绿（lime）只标记主行动：页眉一层青柠渐变洗色向下化开到纸灰底，主按钮青柠胶囊
/// - 墨色（ink #1C1C1E，无纯黑纯白）承载大卡与文字；卡片不透明纸白，深色无描边
/// - 标题 SF Bold Italic、数字 SF Heavy Italic 等宽数字；标签小灰字在上、数字在下
/// - 卡片大圆角（约 28）、内边距 20、卡间距紧凑；玻璃只给悬浮层（Tab 栏/弹层）
/// - 宏量营养固定色：蛋白玫红、碳水橄榄、脂肪蓝；进度条细而平、无渐变无阴影
/// Loopr 式数据瓷砖保留（状态点 + 小趋势，点开进详情），外观并入上述语言。

// MARK: - 调色板

extension DS {
    enum Palette {
        /// 当前主题（设置里可调，UserDefaults 实时读取；默认青柠 GYM Paper）
        static var theme: String { UserDefaults.standard.string(forKey: "ui.theme") ?? "lime" }
        /// 主行动色（随主题）
        static var lime: Color {
            switch theme {
            case "ocean": return Color(red: 0.15, green: 0.75, blue: 0.95)
            case "sunset": return Color(red: 1.00, green: 0.55, blue: 0.25)
            case "grape": return Color(red: 0.62, green: 0.45, blue: 1.00)
            case "mono": return Color(red: 0.92, green: 0.92, blue: 0.93)
            default: return Color(red: 0.72, green: 0.96, blue: 0.20)       // #B8F533
            }
        }
        /// 页眉洗色（随主题）
        static var limeWash: Color {
            switch theme {
            case "ocean": return Color(red: 0.65, green: 0.90, blue: 1.00)
            case "sunset": return Color(red: 1.00, green: 0.82, blue: 0.62)
            case "grape": return Color(red: 0.85, green: 0.78, blue: 1.00)
            case "mono": return Color(red: 0.90, green: 0.90, blue: 0.91)
            default: return Color(red: 0.84, green: 0.98, blue: 0.55)
            }
        }
        /// 深色版主色（浅底上的文字/图标，随主题）
        static var limeDeep: Color {
            switch theme {
            case "ocean": return Color(red: 0.02, green: 0.45, blue: 0.70)
            case "sunset": return Color(red: 0.85, green: 0.35, blue: 0.05)
            case "grape": return Color(red: 0.42, green: 0.25, blue: 0.85)
            case "mono": return Color(red: 0.25, green: 0.25, blue: 0.27)
            default: return Color(red: 0.35, green: 0.55, blue: 0.05)
            }
        }
        /// 墨色大卡底（深浅色一致）
        static let ink = Color(red: 0.11, green: 0.11, blue: 0.12)           // #1C1C1E
        static let inkSoft = Color(red: 0.16, green: 0.16, blue: 0.17)
        /// 纸面卡片：浅色纯白、深色墨灰，不透明
        static let card = Color(uiColor: UIColor { t in
            t.userInterfaceStyle == .dark
                ? UIColor(red: 0.11, green: 0.11, blue: 0.12, alpha: 1)
                : .white
        })
        /// 页面纸灰底
        static let paper = Color(uiColor: UIColor { t in
            t.userInterfaceStyle == .dark
                ? UIColor(red: 0.02, green: 0.03, blue: 0.01, alpha: 1)
                : UIColor(red: 0.95, green: 0.95, blue: 0.96, alpha: 1)
        })
        /// 浅灰填充（图标底、次按钮、选中胶囊）
        static let fill = Color(uiColor: UIColor { t in
            t.userInterfaceStyle == .dark
                ? UIColor(white: 1, alpha: 0.10)
                : UIColor(red: 0.93, green: 0.93, blue: 0.94, alpha: 1)
        })
        /// 进度条轨道
        static let track = Color(uiColor: UIColor { t in
            t.userInterfaceStyle == .dark
                ? UIColor(white: 1, alpha: 0.14)
                : UIColor(red: 0.90, green: 0.90, blue: 0.91, alpha: 1)
        })
    }
}

// MARK: - 背景：青柠洗色页眉 → 纸灰（深色：深橄榄 → 近黑）

struct AppBackgroundModifier: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    func body(content: Content) -> some View {
        content.background {
            ZStack {
                DS.Palette.paper
                LinearGradient(
                    colors: scheme == .dark
                        ? [Color(red: 0.16, green: 0.22, blue: 0.04), .clear]
                        : [DS.Palette.limeWash, DS.Palette.limeWash.opacity(0.35), .clear],
                    startPoint: .top, endPoint: .bottom)
                .frame(maxHeight: 460)
                .frame(maxHeight: .infinity, alignment: .top)
            }
            .ignoresSafeArea()
        }
    }
}

// MARK: - 卡片：不透明纸面（玻璃只留给悬浮层）

struct GlassBackground: ViewModifier {
    var cornerRadius: CGFloat = DS.Radius.card
    @AppStorage("ui.glassOpacity") private var glassOpacity: Double = 1.0
    func body(content: Content) -> some View {
        content.background {
            ZStack {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(.ultraThinMaterial)
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(DS.Palette.card.opacity(0.55 + 0.45 * min(1, max(0, glassOpacity))))
            }
        }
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

/// 墨色大卡：GYM Paper 每页的视觉锚点（今日训练 / 热量 / 体重）
struct InkCard: ViewModifier {
    var padding: CGFloat = 22
    func body(content: Content) -> some View {
        content.padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .foregroundStyle(.white)
            .background(RoundedRectangle(cornerRadius: DS.Radius.hero, style: .continuous)
                .fill(DS.Palette.ink))
    }
}

/// 卡片入场：轻微上浮 + 淡入，index 决定错峰
struct AppearIn: ViewModifier {
    var index: Int = 0
    @State private var shown = false
    func body(content: Content) -> some View {
        content
            .opacity(shown ? 1 : 0)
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
    func inkCard(padding: CGFloat = 22) -> some View { modifier(InkCard(padding: padding)) }
    func glassPill() -> some View { modifier(GlassBackground(cornerRadius: 999)) }
    func appearIn(_ index: Int = 0) -> some View { modifier(AppearIn(index: index)) }
    /// accent 参数保留兼容旧调用；背景统一青柠洗色（GYM Paper 式）
    func appBackground(accent: Color) -> some View { modifier(AppBackgroundModifier()) }
}

// MARK: - 排版组件

/// 页面标题：小灰眉题 + Bold Italic 大标题（中文以重字重呈现）+ 灰副题
struct PageHeader: View {
    var eyebrow: String
    var title: String
    var subtitle: String? = nil
    var accent: Color = DS.Palette.limeDeep
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(eyebrow)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.secondary)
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

/// 区块标题：GYM Paper 卡内标题式（20pt Semibold，非斜体）
struct SectionTitle: View {
    var title: String
    var systemImage: String? = nil
    var body: some View {
        HStack(spacing: 7) {
            if let systemImage {
                Image(systemName: systemImage).font(.headline)
            }
            Text(title).font(.system(size: 20, weight: .semibold)).kerning(-0.3)
        }
    }
}

/// 大数字指标：小灰标签在上、Heavy Italic 数字在下（GYM Paper 数据排版）
struct StatTile: View {
    var value: String
    var label: String
    var accent: Color = .primary
    var onInk: Bool = false
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.subheadline)
                .foregroundStyle(onInk ? Color.white.opacity(0.55) : Color.secondary)
            Text(value)
                .font(DS.TypeScale.statValue)
                .kerning(-0.5).monospacedDigit()
                .foregroundStyle(onInk ? Color.white : accent)
                .lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// 进度环：平色粗环（墨卡上青柠环），无渐变无阴影
struct ProgressRing: View {
    var progress: Double
    var color: Color = DS.Palette.lime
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

/// 细平进度条（GYM Paper 式：6pt、平色、轨道浅灰）
struct PaperBar: View {
    var ratio: Double
    var color: Color
    var height: CGFloat = 6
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

/// 宏量营养块：Heavy Italic 数值 / 目标、细条、灰标签在下（GYM Paper 三列式）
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
                    .font(.system(size: 24, weight: .heavy).italic())
                    .kerning(-0.5).monospacedDigit()
                Text("/\(Int(target.rounded())) \(unit)")
                    .font(.subheadline).foregroundStyle(.secondary).monospacedDigit()
            }
            PaperBar(ratio: ratio, color: ratio > 1 ? DS.Semantic.bad : color)
            Text(title).font(.subheadline).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// 主按钮：青柠胶囊 + 墨色 Bold Italic 字（GYM Paper 主行动）
struct PrimaryButtonStyle: ButtonStyle {
    var accent: Color = DS.Palette.lime
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 18, weight: .bold).italic())
            .foregroundStyle(DS.Palette.ink)
            .padding(.vertical, 16)
            .frame(maxWidth: .infinity, minHeight: DS.minTouch)
            .background(Capsule().fill(DS.Palette.lime))
            .opacity(configuration.isPressed ? 0.85 : 1)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(.spring(response: 0.3, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

/// 次按钮：浅灰胶囊 + 斜体字
struct SecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 16, weight: .semibold).italic())
            .foregroundStyle(.primary)
            .padding(.horizontal, 20).padding(.vertical, 12)
            .frame(minHeight: DS.minTouch)
            .background(Capsule().fill(DS.Palette.fill))
            .opacity(configuration.isPressed ? 0.8 : 1)
    }
}

/// 小胶囊（筛选/快捷指令）：浅灰底，选中态墨底白字
struct ChipButton: View {
    var title: String
    var systemImage: String? = nil
    var accent: Color = DS.Palette.lime
    var selected: Bool = false
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                if let systemImage { Image(systemName: systemImage).font(.caption) }
                Text(title).font(.subheadline.weight(.semibold))
            }
            .padding(.horizontal, 15).padding(.vertical, 10)
            .foregroundStyle(selected ? Color.white : Color.primary)
            .background(Capsule().fill(selected ? DS.Palette.ink : DS.Palette.fill))
        }.buttonStyle(.plain)
    }
}

/// 深色小标签（墨卡上的部位 chips）
struct InkChip: View {
    var title: String
    var body: some View {
        Text(title)
            .font(.subheadline.weight(.medium))
            .foregroundStyle(.white)
            .padding(.horizontal, 14).padding(.vertical, 7)
            .background(Capsule().fill(Color.white.opacity(0.14)))
    }
}

/// 一周日期条（GYM Paper Day Strip）：星期小字 + 日期圆圈，选中白底、完成绿圈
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
                            .font(.subheadline.weight(selected == d.id ? .bold : .regular))
                            .foregroundStyle(selected == d.id ? Color.primary : Color.secondary)
                        Text("\(d.dayNumber)")
                            .font(.system(size: 19, weight: .heavy).italic())
                            .monospacedDigit()
                            .foregroundStyle(.primary)
                            .frame(width: 44, height: 44)
                            .background(Circle().fill(selected == d.id ? DS.Palette.card : Color.clear))
                            .overlay(Circle().strokeBorder(
                                d.done || d.isToday ? Color(red: 0.05, green: 0.55, blue: 0.25)
                                    : Color.primary.opacity(0.14),
                                lineWidth: d.done || d.isToday ? 2.5 : 1.5))
                    }
                    .padding(.vertical, 8)
                    .frame(maxWidth: .infinity)
                    .background(RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .fill(selected == d.id ? Color.white.opacity(0.45) : Color.clear))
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
        static let section: CGFloat = 14
        static let pageH: CGFloat = 18
    }
    enum Radius {
        static let inner: CGFloat = 16
        static let tile: CGFloat = 26
        static let card: CGFloat = 28
        static let hero: CGFloat = 30
        static let pill: CGFloat = 999
    }
    enum TypeScale {
        /// Display：Bold Italic（GYM Paper 标题）
        static let pageTitle = Font.system(size: 36, weight: .bold).italic()
        static let cardTitle = Font.system(size: 28, weight: .bold).italic()
        /// Number：Heavy Italic 等宽数字
        static let heroNumber = Font.system(size: 54, weight: .heavy).italic()
        static let tileValue = Font.system(size: 27, weight: .heavy).italic()
        static let statValue = Font.system(size: 30, weight: .heavy).italic()
        static let tileTitle = Font.subheadline.weight(.medium)
        static let caption = Font.caption
    }
    /// 语义色：宏量营养按 GYM Paper 固定映射，其余克制
    enum Semantic {
        static let good = Color(red: 0.05, green: 0.60, blue: 0.28)
        static let warn = Color.orange
        static let bad = Color(red: 0.90, green: 0.23, blue: 0.37)
        static let neutral = Color.secondary
        static let calories = Color.primary
        static let protein = Color(red: 0.90, green: 0.23, blue: 0.37)   // 玫红
        static let carbs = Color(red: 0.48, green: 0.60, blue: 0.02)     // 橄榄
        static let fat = Color(red: 0.10, green: 0.52, blue: 0.90)       // 蓝
        static let steps = Color.primary
        static let sleep = Color(red: 0.35, green: 0.40, blue: 0.85)
        static let recovery = Color(red: 0.05, green: 0.60, blue: 0.28)
        static let weight = Color.primary
    }
    static let minTouch: CGFloat = 44
}

// MARK: - Loopr 式数据瓷砖（外观并入 GYM Paper 语言）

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

/// 小趋势线：平色折线 + 末点；数据不足画虚线占位，不编造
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
                        p.move(to: pts[0])
                        pts.dropFirst().forEach { p.addLine(to: $0) }
                    }
                    .stroke(color, style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                    if let last = pts.last {
                        Circle().fill(color).frame(width: 7, height: 7).position(last)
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

/// 数据瓷砖：灰图标块 + 灰标签 / Heavy Italic 大数字 / 细条或趋势，整块可点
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
        Button(action: action) {
            VStack(alignment: .leading, spacing: DS.Space.s) {
                HStack(spacing: DS.Space.s) {
                    Image(systemName: systemImage)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                        .frame(width: 32, height: 32)
                        .background(RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(DS.Palette.fill))
                    Text(title).font(DS.TypeScale.tileTitle).foregroundStyle(.secondary)
                    Spacer()
                    Circle().fill(status.color).frame(width: 8, height: 8)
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
                    Sparkline(values: spark, color: color)
                } else if let progress {
                    PaperBar(ratio: progress, color: color == .primary ? DS.Palette.ink : color)
                        .padding(.vertical, 12)
                } else {
                    Sparkline(values: [], color: color)
                }
            }
            .frame(maxWidth: .infinity, minHeight: minHeight, alignment: .topLeading)
            .glassCard(cornerRadius: DS.Radius.tile, padding: DS.Space.l)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(title) \(value)，\(subtitle)，\(status.label)，点开看详情")
    }
}

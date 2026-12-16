import SwiftUI

/// 设计系统：苹果官网式排版与质感 + GYM Paper 式 token 化
/// （颜色/间距/圆角/字阶统一成 token，组件只引用 token 不写死数值；
///  思路借鉴 GYM Paper 的 Figma 变量镜像 SwiftUI tokens，见 THIRD_PARTY_NOTICES）
/// + Loopr 式数据瓷砖（状态色 + 小趋势，点开进详情）
/// - 大标题粗体紧字距、大量留白、黑白灰 + 主题色点缀
/// - 毛玻璃卡片（iOS 26 Liquid Glass，低版本 ultraThinMaterial 回退）
/// - 渐变光晕背景、细腻阴影、卡片入场动画

// MARK: - 玻璃材质

struct GlassBackground: ViewModifier {
    var cornerRadius: CGFloat = DS.Radius.card
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content.glassEffect(.regular, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        } else {
            content
                .background {
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .fill(.ultraThinMaterial)
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .fill(LinearGradient(colors: [.white.opacity(0.18), .white.opacity(0.02)],
                                             startPoint: .topLeading, endPoint: .bottomTrailing))
                }
                .overlay(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(LinearGradient(colors: [.white.opacity(0.45), .white.opacity(0.08)],
                                                 startPoint: .topLeading, endPoint: .bottomTrailing),
                                  lineWidth: 1))
                .shadow(color: .black.opacity(0.07), radius: 24, y: 10)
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
    func glassPill() -> some View { modifier(GlassBackground(cornerRadius: 999)) }
    func appearIn(_ index: Int = 0) -> some View { modifier(AppearIn(index: index)) }

    /// 苹果官网式背景：系统底色 + 克制的主题色光晕（深浅色都干净）
    func appBackground(accent: Color) -> some View {
        background {
            ZStack {
                Color(.systemBackground)
                RadialGradient(colors: [accent.opacity(0.20), .clear],
                               center: .topLeading, startRadius: 0, endRadius: 520)
                RadialGradient(colors: [Color.teal.opacity(0.12), .clear],
                               center: .bottomTrailing, startRadius: 0, endRadius: 560)
                RadialGradient(colors: [accent.opacity(0.08), .clear],
                               center: .center, startRadius: 0, endRadius: 700)
            }.ignoresSafeArea()
        }
    }
}

// MARK: - 排版组件

/// 页面大标题（苹果官网 Hero 式）：小眉题 + 大粗体紧字距 + 副题
struct PageHeader: View {
    var eyebrow: String
    var title: String
    var subtitle: String? = nil
    var accent: Color
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(eyebrow)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(accent)
                .textCase(.uppercase)
                .kerning(1.2)
            Text(title)
                .font(DS.TypeScale.pageTitle)
                .kerning(-0.8)
                .lineSpacing(2)
            if let subtitle {
                Text(subtitle)
                    .font(.body)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 8)
        .padding(.bottom, 4)
    }
}

/// 区块小标题
struct SectionTitle: View {
    var title: String
    var systemImage: String? = nil
    var body: some View {
        HStack(spacing: 7) {
            if let systemImage {
                Image(systemName: systemImage).font(.headline)
            }
            Text(title).font(.headline).kerning(-0.2)
        }
    }
}

/// 大数字指标块
struct StatTile: View {
    var value: String
    var label: String
    var accent: Color = .primary
    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(value)
                .font(DS.TypeScale.statValue)
                .kerning(-0.5)
                .foregroundStyle(accent)
                .lineLimit(1).minimumScaleFactor(0.7)
            Text(label).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// 精致进度环：渐变描边 + 动画
struct ProgressRing: View {
    var progress: Double
    var color: Color
    var lineWidth: CGFloat = 15
    var body: some View {
        ZStack {
            Circle().stroke(Color.primary.opacity(0.07), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: min(1, max(0, progress)))
                .stroke(AngularGradient(colors: [color.opacity(0.65), color, color.opacity(0.85)],
                                        center: .center),
                        style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .shadow(color: color.opacity(0.35), radius: 8, y: 2)
                .animation(.spring(response: 0.7, dampingFraction: 0.85), value: progress)
        }
    }
}

/// 营养进度条（胶囊渐变）
struct MacroBar: View {
    var title: String
    var value: Double
    var target: Double
    var unit: String = "g"
    var color: Color
    private var ratio: Double { target > 0 ? min(1, value / target) : 0 }
    private var over: Bool { target > 0 && value > target }
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(title).font(.subheadline.weight(.medium))
                Spacer()
                Text("\(Int(value.rounded())) / \(Int(target.rounded())) \(unit)")
                    .font(.subheadline).foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.primary.opacity(0.07))
                    Capsule()
                        .fill(LinearGradient(colors: [(over ? Color.red : color).opacity(0.7),
                                                      over ? Color.red : color],
                                             startPoint: .leading, endPoint: .trailing))
                        .frame(width: max(8, geo.size.width * ratio))
                        .animation(.spring(response: 0.6, dampingFraction: 0.85), value: ratio)
                }
            }.frame(height: 9)
        }
    }
}

/// 主按钮（苹果式胶囊）
struct PrimaryButtonStyle: ButtonStyle {
    var accent: Color
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(.white)
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity)
            .background(Capsule().fill(LinearGradient(colors: [accent.opacity(0.85), accent],
                                                      startPoint: .topLeading, endPoint: .bottomTrailing)))
            .shadow(color: accent.opacity(0.35), radius: 14, y: 6)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.spring(response: 0.3, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

/// 快捷指令小胶囊
struct ChipButton: View {
    var title: String
    var systemImage: String? = nil
    var accent: Color
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                if let systemImage { Image(systemName: systemImage).font(.caption) }
                Text(title).font(.subheadline.weight(.medium))
            }
            .padding(.horizontal, 14).padding(.vertical, 9)
            .foregroundStyle(.primary)
            .background(Capsule().fill(.ultraThinMaterial))
            .overlay(Capsule().strokeBorder(accent.opacity(0.35), lineWidth: 1))
        }.buttonStyle(.plain)
    }
}

// MARK: - 设计 Token（GYM Paper 式：变量先行，组件只引用 token）

/// 全 app 唯一的设计变量来源。改风格只改这里，页面不写死数值。
enum DS {
    enum Space {
        static let xs: CGFloat = 4
        static let s: CGFloat = 8
        static let m: CGFloat = 12
        static let l: CGFloat = 16
        static let xl: CGFloat = 20
        static let xxl: CGFloat = 24
        static let section: CGFloat = 18
        static let pageH: CGFloat = 20
    }
    enum Radius {
        static let inner: CGFloat = 16
        static let tile: CGFloat = 24
        static let card: CGFloat = 28
        static let hero: CGFloat = 32
        static let pill: CGFloat = 999
    }
    enum TypeScale {
        static let pageTitle = Font.system(size: 38, weight: .bold, design: .rounded)
        static let heroNumber = Font.system(size: 40, weight: .bold, design: .rounded)
        static let tileValue = Font.system(size: 26, weight: .bold, design: .rounded)
        static let statValue = Font.system(size: 28, weight: .bold, design: .rounded)
        static let tileTitle = Font.subheadline.weight(.semibold)
        static let caption = Font.caption
    }
    /// 语义色：状态与数据类别固定映射，全 app 一致
    enum Semantic {
        static let good = Color.green
        static let warn = Color.orange
        static let bad = Color.red
        static let neutral = Color.secondary
        static let calories = Color.orange
        static let protein = Color.green
        static let steps = Color.blue
        static let sleep = Color.indigo
        static let recovery = Color.teal
        static let weight = Color.purple
    }
    /// 触控目标最小高度（GYM Paper 同款约束：不小于 44pt）
    static let minTouch: CGFloat = 44
}

// MARK: - Loopr 式数据瓷砖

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

/// 小趋势线：面积渐变 + 折线 + 末点；数据不足时画虚线占位，不编造趋势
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
                        p.move(to: CGPoint(x: 0, y: geo.size.height))
                        pts.forEach { p.addLine(to: $0) }
                        p.addLine(to: CGPoint(x: geo.size.width, y: geo.size.height))
                        p.closeSubpath()
                    }
                    .fill(LinearGradient(colors: [color.opacity(0.28), color.opacity(0.02)],
                                         startPoint: .top, endPoint: .bottom))
                    Path { p in
                        p.move(to: pts[0])
                        pts.dropFirst().forEach { p.addLine(to: $0) }
                    }
                    .stroke(color, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                    if let last = pts.last {
                        Circle().fill(color).frame(width: 6, height: 6).position(last)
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

/// 数据瓷砖：图标 + 状态点 / 大数字 / 副信息 / 小趋势或进度，整块可点进详情
struct DataTile: View {
    var title: String
    var systemImage: String
    var value: String
    var subtitle: String
    var color: Color
    var status: TileStatus = .neutral
    var progress: Double? = nil
    var spark: [Double] = []
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: DS.Space.s) {
                HStack(spacing: DS.Space.s) {
                    Image(systemName: systemImage)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(color)
                        .frame(width: 30, height: 30)
                        .background(Circle().fill(color.opacity(0.14)))
                    Text(title).font(DS.TypeScale.tileTitle).foregroundStyle(.primary)
                    Spacer()
                    Circle().fill(status.color).frame(width: 8, height: 8)
                    Image(systemName: "chevron.right")
                        .font(.caption2.bold()).foregroundStyle(.tertiary)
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
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color.primary.opacity(0.07))
                            Capsule()
                                .fill(LinearGradient(colors: [color.opacity(0.65), color],
                                                     startPoint: .leading, endPoint: .trailing))
                                .frame(width: max(8, geo.size.width * min(1, max(0, progress))))
                        }
                    }
                    .frame(height: 8)
                    .padding(.vertical, 11)
                } else {
                    Sparkline(values: [], color: color)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 152, alignment: .topLeading)
            .glassCard(cornerRadius: DS.Radius.tile, padding: DS.Space.l)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(title) \(value)，\(subtitle)，\(status.label)，点开看详情")
    }
}

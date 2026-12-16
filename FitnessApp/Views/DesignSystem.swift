import SwiftUI

/// 设计系统：苹果官网式排版与质感
/// - 大标题粗体紧字距、大量留白、黑白灰 + 主题色点缀
/// - 毛玻璃卡片（iOS 26 Liquid Glass，低版本 ultraThinMaterial 回退）
/// - 渐变光晕背景、细腻阴影、卡片入场动画

// MARK: - 玻璃材质

struct GlassBackground: ViewModifier {
    var cornerRadius: CGFloat = 28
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
    var cornerRadius: CGFloat = 28
    var padding: CGFloat = 20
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
    func glassCard(cornerRadius: CGFloat = 28, padding: CGFloat = 20) -> some View {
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
                .font(.system(size: 38, weight: .bold, design: .rounded))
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
                .font(.system(size: 28, weight: .bold, design: .rounded))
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

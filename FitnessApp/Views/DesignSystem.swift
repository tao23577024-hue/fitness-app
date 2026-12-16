import SwiftUI

/// 液态玻璃设计系统：iOS 26+ 用系统 Liquid Glass（glassEffect），
/// iOS 17–25 自动回退 ultraThinMaterial 毛玻璃。
struct GlassBackground: ViewModifier {
    var cornerRadius: CGFloat = 28
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content.glassEffect(.regular, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        } else {
            content
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(.white.opacity(0.25), lineWidth: 1))
                .shadow(color: .black.opacity(0.08), radius: 16, y: 6)
        }
    }
}

struct GlassCard: ViewModifier {
    var cornerRadius: CGFloat = 28
    var padding: CGFloat = 18
    func body(content: Content) -> some View {
        content.padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .modifier(GlassBackground(cornerRadius: cornerRadius))
    }
}

extension View {
    func glassCard(cornerRadius: CGFloat = 28, padding: CGFloat = 18) -> some View {
        modifier(GlassCard(cornerRadius: cornerRadius, padding: padding))
    }
    func glassPill() -> some View { modifier(GlassBackground(cornerRadius: 999)) }

    /// 柔和渐变背景（跟随主题强调色），透出玻璃质感
    func appBackground(accent: Color) -> some View {
        background {
            ZStack {
                LinearGradient(colors: [accent.opacity(0.35), Color.teal.opacity(0.22),
                                        Color.orange.opacity(0.25), Color(.systemBackground)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
                Circle().fill(accent.opacity(0.30)).frame(width: 320, height: 320)
                    .blur(radius: 70).offset(x: -120, y: -260)
                Circle().fill(Color.orange.opacity(0.26)).frame(width: 280, height: 280)
                    .blur(radius: 70).offset(x: 140, y: 240)
            }.ignoresSafeArea()
        }
    }
}

/// 营养进度条
struct MacroBar: View {
    var title: String
    var value: Double
    var target: Double
    var unit: String = "g"
    var color: Color
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title).font(.subheadline)
                Spacer()
                Text("\(Int(value.rounded())) / \(Int(target.rounded())) \(unit)")
                    .font(.subheadline).foregroundStyle(.secondary)
            }
            ProgressView(value: min(1, target > 0 ? value / target : 0))
                .tint(value > target && target > 0 ? Color.red : color)
        }
    }
}

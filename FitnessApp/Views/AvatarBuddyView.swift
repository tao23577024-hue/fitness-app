import SwiftUI

// MARK: - 拟人小人（黑白线条简笔画，纯 SwiftUI 矢量绘制）
//
// 设计要点：
// - 全部用 Canvas + Path 矢量形状绘制（不用图片），体型由 fatness 连续变形：
//   脸宽、躯干宽、肚子椭圆、肢体粗细、裙摆宽都随 fatness 线性变化。
// - 深色模式自适应：描边用近白、填充用墨灰（浅色则墨色描边、纸白填充），
//   青柠只作小点缀（发带/条纹/道具），对齐 GYM Paper 语言。
// - 女性长发 + 裙子，男性短发 + T 恤长裤。
// - BuddyFigure 内部 TimelineView(.animation) 驱动循环动效；
//   AvatarBuddyBackdrop 负责场景轮换（每 8 秒随机、点按切换）与想法气泡。

/// 小人场景
enum BuddyScene: String, CaseIterable {
    case typing    // 电脑打字
    case sitting   // 坐着晃腿
    case lying     // 躺平睡觉
    case running   // 跑步
    case dumbbell  // 举哑铃
    case stretch   // 拉伸
    case water     // 喝水
    case wave      // 挥手
    case rest      // 喘气擦汗
    case cheer     // 庆祝

    var label: String {
        switch self {
        case .typing: return "电脑打字"
        case .sitting: return "沙发玩手机"
        case .lying: return "躺平睡觉"
        case .running: return "跑步"
        case .dumbbell: return "举哑铃"
        case .stretch: return "拉伸"
        case .water: return "喝水"
        case .wave: return "挥手打招呼"
        case .rest: return "喘口气"
        case .cheer: return "庆祝一下"
        }
    }

    /// 定稿素材 key（rest/cheer 复用坐着/挥手图）
    var assetKey: String {
        switch self {
        case .rest: return "sitting"
        case .cheer: return "wave"
        default: return rawValue
        }
    }

    /// 运动动作：只在开启运动时显示（计时器/手动运动模式/苹果健身锻炼中）
    var isSport: Bool {
        switch self {
        case .running, .dumbbell, .stretch, .rest, .cheer: return true
        case .typing, .sitting, .lying, .water, .wave: return false
        }
    }

    var symbol: String {
        switch self {
        case .typing: return "laptopcomputer"
        case .sitting: return "chair"
        case .lying: return "bed.double"
        case .running: return "figure.run"
        case .dumbbell: return "dumbbell"
        case .stretch: return "figure.flexibility"
        case .water: return "waterbottle"
        case .wave: return "hand.wave"
        case .rest: return "wind"
        case .cheer: return "party.popper"
        }
    }
}

// MARK: - 纯小人 + 场景道具

struct BuddyFigure: View {
    var scene: BuddyScene
    /// 0 瘦 – 1 胖
    var fatness: Double
    var gender: Gender
    var height: CGFloat = 190

    @Environment(\.colorScheme) private var scheme
    /// 实际绘制用的 fatness：体重变化时弹簧插值，体型平滑变形
    @State private var shownFatness: Double = 0.35

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            Canvas { context, size in
                var ctx = context
                draw(in: &ctx, size: size, t: t)
            }
            .id(scene)
            .transition(.opacity)
        }
        .frame(width: height * 1.62, height: height)
        .animation(.easeInOut(duration: 0.25), value: scene)
        .onAppear {
            withAnimation(.spring(response: 0.9, dampingFraction: 0.8)) {
                shownFatness = clampedFatness
            }
        }
        .onChange(of: fatness) { _, _ in
            withAnimation(.spring(response: 0.9, dampingFraction: 0.8)) {
                shownFatness = clampedFatness
            }
        }
        .accessibilityHidden(true)
    }

    private var clampedFatness: Double { min(1, max(0, fatness)) }
    /// 绘制用 fatness（已夹取）
    private var f: CGFloat { CGFloat(min(1, max(0, shownFatness))) }

    // 自适应配色：浅色墨线纸面，深色白线墨面
    private var ink: Color {
        scheme == .dark ? Color(white: 0.96) : DS.Palette.ink
    }
    private var paperFill: Color {
        scheme == .dark ? Color(red: 0.17, green: 0.17, blue: 0.19) : .white
    }
    private var softFill: Color {
        scheme == .dark ? Color(white: 1, opacity: 0.12) : DS.Palette.fill
    }

    // MARK: 体型度量（全部随 fatness 变化，u = height/190 的缩放单位）

    private struct Metrics {
        var u: CGFloat
        var headRx: CGFloat   // 脸宽
        var headRy: CGFloat
        var torsoHalf: CGFloat // 躯干半宽
        var bellyHalf: CGFloat // 肚子半宽
        var bellyH: CGFloat
        var limbW: CGFloat     // 肢体粗细
        var lineW: CGFloat     // 描边粗细
    }

    private func metrics(u: CGFloat) -> Metrics {
        Metrics(
            u: u,
            headRx: (20 + 7 * f) * u,
            headRy: (22 + 3 * f) * u,
            torsoHalf: (16 + 14 * f) * u,
            bellyHalf: (17 + 18 * f) * u,
            bellyH: (34 + 18 * f) * u,
            limbW: (7 + 4.5 * f) * u,
            lineW: 3.4 * u
        )
    }

    // MARK: 关节姿态

    private struct Joints {
        var head: CGPoint
        var neck: CGPoint
        var hip: CGPoint
        var shoulderL: CGPoint
        var shoulderR: CGPoint
        var elbowL: CGPoint
        var elbowR: CGPoint
        var handL: CGPoint
        var handR: CGPoint
        var kneeL: CGPoint
        var kneeR: CGPoint
        var footL: CGPoint
        var footR: CGPoint
        var headTilt: Double = 0      // 度
        var face: BuddyFace = .smile
        var breathing: CGFloat = 0    // 肚子呼吸起伏 0…1
    }

    private enum BuddyFace {
        case smile        // 微笑
        case open         // 张嘴喘气
        case closedEyes   // 闭眼享受/睡觉
        case focused      // 专注（打字/跑步）
    }

    /// 站姿骨架：bob 为整体起伏（负=向上），leanX 为身体侧倾
    private func standing(cx: CGFloat, ground: CGFloat, m: Metrics,
                          bob: CGFloat = 0, leanX: CGFloat = 0) -> Joints {
        let u = m.u
        let hip = CGPoint(x: cx + leanX * 0.4, y: ground - 60 * u + bob)
        let neck = CGPoint(x: cx + leanX, y: hip.y - 46 * u)
        let head = CGPoint(x: neck.x, y: neck.y - (m.headRy + 7 * u))
        let sL = CGPoint(x: neck.x - m.torsoHalf * 0.92, y: neck.y + 7 * u)
        let sR = CGPoint(x: neck.x + m.torsoHalf * 0.92, y: neck.y + 7 * u)
        return Joints(
            head: head, neck: neck, hip: hip,
            shoulderL: sL, shoulderR: sR,
            elbowL: CGPoint(x: sL.x - 7 * u, y: sL.y + 27 * u),
            elbowR: CGPoint(x: sR.x + 7 * u, y: sR.y + 27 * u),
            handL: CGPoint(x: sL.x - 9 * u, y: sL.y + 52 * u),
            handR: CGPoint(x: sR.x + 9 * u, y: sR.y + 52 * u),
            kneeL: CGPoint(x: hip.x - 13 * u, y: hip.y + 29 * u),
            kneeR: CGPoint(x: hip.x + 13 * u, y: hip.y + 29 * u),
            footL: CGPoint(x: cx - 16 * u, y: ground),
            footR: CGPoint(x: cx + 16 * u, y: ground)
        )
    }

    /// 坐姿骨架：hipY 为臀部高度，膝盖向前（画面两侧展开），脚落地
    private func sitting(cx: CGFloat, ground: CGFloat, hipY: CGFloat, m: Metrics) -> Joints {
        let u = m.u
        let hip = CGPoint(x: cx, y: hipY)
        let neck = CGPoint(x: cx, y: hip.y - 46 * u)
        let head = CGPoint(x: neck.x, y: neck.y - (m.headRy + 7 * u))
        let sL = CGPoint(x: neck.x - m.torsoHalf * 0.92, y: neck.y + 7 * u)
        let sR = CGPoint(x: neck.x + m.torsoHalf * 0.92, y: neck.y + 7 * u)
        let kL = CGPoint(x: cx - 27 * u, y: hipY + 4 * u)
        let kR = CGPoint(x: cx + 27 * u, y: hipY + 4 * u)
        return Joints(
            head: head, neck: neck, hip: hip,
            shoulderL: sL, shoulderR: sR,
            elbowL: CGPoint(x: sL.x - 8 * u, y: sL.y + 26 * u),
            elbowR: CGPoint(x: sR.x + 8 * u, y: sR.y + 26 * u),
            handL: CGPoint(x: kL.x - 2 * u, y: kL.y - 4 * u),
            handR: CGPoint(x: kR.x + 2 * u, y: kR.y - 4 * u),
            kneeL: kL, kneeR: kR,
            footL: CGPoint(x: kL.x, y: ground),
            footR: CGPoint(x: kR.x, y: ground)
        )
    }

    // MARK: 主绘制

    private func draw(in ctx: inout GraphicsContext, size: CGSize, t: Double) {
        let u = size.height / 190
        let m = metrics(u: u)
        let cx = size.width / 2
        let ground = size.height - 16 * u

        // 影子 + 地面线（简笔画式）
        let shadowW: CGFloat
        switch scene {
        case .lying: shadowW = 250 * u
        case .cheer: shadowW = (96 - CGFloat(abs(sin(t * 3.4))) * 26) * u
        case .typing, .sitting: shadowW = 150 * u
        default: shadowW = 104 * u
        }
        fillEllipse(&ctx, center: CGPoint(x: cx, y: ground + 7 * u),
                    size: CGSize(width: shadowW, height: 11 * u),
                    color: ink.opacity(0.10))
        strokeLine(&ctx, points: [CGPoint(x: 16 * u, y: ground + 8 * u),
                                  CGPoint(x: size.width - 16 * u, y: ground + 8 * u)],
                   width: 3 * u, color: ink.opacity(0.28))
        for i in 0..<5 {
            let x = cx + CGFloat(i - 2) * 52 * u
            strokeLine(&ctx, points: [CGPoint(x: x, y: ground + 12 * u),
                                      CGPoint(x: x - 8 * u, y: ground + 17 * u)],
                       width: 2.4 * u, color: ink.opacity(0.18))
        }

        switch scene {
        case .lying:
            drawLying(&ctx, size: size, cx: cx, ground: ground, m: m, t: t)
        case .typing:
            drawTyping(&ctx, size: size, cx: cx, ground: ground, m: m, t: t)
        case .sitting:
            drawSitting(&ctx, cx: cx, ground: ground, m: m, t: t)
        case .running:
            drawRunning(&ctx, size: size, cx: cx, ground: ground, m: m, t: t)
        case .dumbbell:
            drawDumbbell(&ctx, cx: cx, ground: ground, m: m, t: t)
        case .stretch:
            let lean = CGFloat(sin(t * 1.35)) * 15 * u
            var j = standing(cx: cx, ground: ground, m: m, leanX: lean)
            j.elbowL = CGPoint(x: j.shoulderL.x - 17 * u, y: j.shoulderL.y - 25 * u)
            j.elbowR = CGPoint(x: j.shoulderR.x + 17 * u, y: j.shoulderR.y - 25 * u)
            j.handL = CGPoint(x: j.elbowL.x + lean * 0.55, y: j.elbowL.y - 27 * u)
            j.handR = CGPoint(x: j.elbowR.x + lean * 0.55, y: j.elbowR.y - 27 * u)
            j.headTilt = Double(lean / u) * 0.7
            j.face = .closedEyes
            j.breathing = CGFloat((sin(t * 1.35) + 1) / 2)
            drawBody(&ctx, j: j, m: m)
        case .water:
            var j = standing(cx: cx, ground: ground, m: m,
                             bob: CGFloat(sin(t * 2.0)) * 1.6 * u)
            let sip = CGFloat(sin(t * 1.6)) * 2.5 * u
            j.elbowR = CGPoint(x: j.shoulderR.x + 19 * u, y: j.shoulderR.y + 22 * u)
            j.handR = CGPoint(x: j.head.x + m.headRx * 0.62, y: j.head.y + 11 * u + sip)
            j.handL = CGPoint(x: j.hip.x - m.bellyHalf - 6 * u, y: j.hip.y - 6 * u)
            j.elbowL = CGPoint(x: j.shoulderL.x - 16 * u, y: j.shoulderL.y + 24 * u)
            j.headTilt = -9 + Double(sin(t * 1.6)) * 3
            drawBody(&ctx, j: j, m: m)
            drawBottle(&ctx, hand: j.handR, m: m, tilt: -52 + sin(t * 1.6) * 7)
            // 水滴
            for i in 0..<3 {
                let phase = (t * 0.9 + Double(i) / 3).truncatingRemainder(dividingBy: 1)
                let p = CGPoint(x: j.handR.x + (16 + CGFloat(phase) * 8) * u,
                                y: j.handR.y - (26 - CGFloat(phase) * 30) * u)
                drawDroplet(&ctx, at: p, r: 3.4 * u,
                            color: DS.Semantic.fat.opacity(0.75 * (1 - phase)))
            }
        case .wave:
            var j = standing(cx: cx, ground: ground, m: m,
                             bob: -abs(CGFloat(sin(t * 3.0))) * 3.5 * u)
            let swing = CGFloat(sin(t * 6.2)) * 11 * u
            j.elbowR = CGPoint(x: j.shoulderR.x + 21 * u, y: j.shoulderR.y - 19 * u)
            j.handR = CGPoint(x: j.elbowR.x + swing, y: j.elbowR.y - 27 * u)
            j.headTilt = Double(sin(t * 3.0)) * 4
            drawBody(&ctx, j: j, m: m)
            // 挥手弧线
            for i in 0..<2 {
                let r = (17 + CGFloat(i) * 9) * u
                var arc = Path()
                arc.addArc(center: j.elbowR, radius: r,
                           startAngle: .degrees(-118), endAngle: .degrees(-62),
                           clockwise: false)
                ctx.stroke(arc, with: .color(DS.Palette.limeDeep.opacity(0.65 - Double(i) * 0.25)),
                           style: StrokeStyle(lineWidth: 3 * u, lineCap: .round))
            }
        case .rest:
            drawRest(&ctx, cx: cx, ground: ground, m: m, t: t)
        case .cheer:
            drawCheer(&ctx, size: size, cx: cx, ground: ground, m: m, t: t)
        }
    }

    // MARK: 各场景

    private func drawTyping(_ ctx: inout GraphicsContext, size: CGSize,
                            cx: CGFloat, ground: CGFloat, m: Metrics, t: Double) {
        let u = m.u
        let seatY = ground - 44 * u
        // 椅背（两侧露出）
        fillRoundedRect(&ctx, rect: CGRect(x: cx - 46 * u, y: seatY - 74 * u,
                                           width: 92 * u, height: 78 * u),
                        radius: 14 * u, fill: softFill, stroke: ink, lineW: m.lineW * 0.85)
        var j = sitting(cx: cx, ground: ground, hipY: seatY - 6 * u, m: m)
        let deskY = ground - 56 * u
        // 双手在桌面敲击（交替起伏）
        let tapL = abs(CGFloat(sin(t * 11))) * 4.5 * u
        let tapR = abs(CGFloat(sin(t * 11 + .pi))) * 4.5 * u
        j.elbowL = CGPoint(x: j.shoulderL.x - 15 * u, y: deskY + 12 * u)
        j.elbowR = CGPoint(x: j.shoulderR.x + 15 * u, y: deskY + 12 * u)
        j.handL = CGPoint(x: cx - 26 * u, y: deskY - 3 * u - tapL)
        j.handR = CGPoint(x: cx + 26 * u, y: deskY - 3 * u - tapR)
        j.head.y += CGFloat(sin(t * 2.2)) * 1.8 * u
        j.face = .focused
        drawBody(&ctx, j: j, m: m, hideLowerBody: true)

        // 桌子
        fillRoundedRect(&ctx, rect: CGRect(x: cx - 82 * u, y: deskY,
                                           width: 164 * u, height: 9 * u),
                        radius: 4 * u, fill: paperFill, stroke: ink, lineW: m.lineW)
        for sx in [-1, 1] as [CGFloat] {
            strokeLine(&ctx, points: [CGPoint(x: cx + sx * 72 * u, y: deskY + 9 * u),
                                      CGPoint(x: cx + sx * 72 * u, y: ground)],
                       width: m.lineW, color: ink)
        }
        // 笔记本：屏幕 + 代码行 + 底座
        let screen = CGRect(x: cx - 31 * u, y: deskY - 42 * u, width: 62 * u, height: 42 * u)
        fillRoundedRect(&ctx, rect: screen, radius: 6 * u,
                        fill: paperFill, stroke: ink, lineW: m.lineW)
        for i in 0..<4 {
            let y = screen.minY + (10 + CGFloat(i) * 8.5) * u
            let w = (i % 2 == 0 ? 34 : 24) * u
            strokeLine(&ctx, points: [CGPoint(x: screen.minX + 8 * u, y: y),
                                      CGPoint(x: screen.minX + 8 * u + w, y: y)],
                       width: 3.6 * u,
                       color: i == 1 ? DS.Palette.limeDeep : ink.opacity(0.45))
        }
        fillPolygon(&ctx, points: [
            CGPoint(x: cx - 38 * u, y: deskY),
            CGPoint(x: cx + 38 * u, y: deskY),
            CGPoint(x: cx + 31 * u, y: deskY - 6 * u),
            CGPoint(x: cx - 31 * u, y: deskY - 6 * u),
        ], fill: softFill, stroke: ink, lineW: m.lineW * 0.85)
        // 咖啡杯 + 热气
        let cup = CGPoint(x: cx + 58 * u, y: deskY - 9 * u)
        fillRoundedRect(&ctx, rect: CGRect(x: cup.x - 8 * u, y: cup.y - 9 * u,
                                           width: 16 * u, height: 18 * u),
                        radius: 4 * u, fill: DS.Palette.lime, stroke: ink, lineW: m.lineW * 0.8)
        for i in 0..<2 {
            let wob = CGFloat(sin(t * 3 + Double(i) * 1.7)) * 2.4 * u
            strokeLine(&ctx, points: [
                CGPoint(x: cup.x + CGFloat(i * 7 - 3) * u, y: cup.y - 14 * u),
                CGPoint(x: cup.x + CGFloat(i * 7 - 3) * u + wob, y: cup.y - 23 * u),
            ], width: 2.4 * u, color: ink.opacity(0.4))
        }
        // 手压在桌面上（画在桌面前）
        drawHand(&ctx, at: j.handL, m: m)
        drawHand(&ctx, at: j.handR, m: m)
    }

    private func drawSitting(_ ctx: inout GraphicsContext, cx: CGFloat,
                             ground: CGFloat, m: Metrics, t: Double) {
        let u = m.u
        let seatY = ground - 46 * u
        // 椅子：靠背 + 座面 + 椅腿
        fillRoundedRect(&ctx, rect: CGRect(x: cx - 44 * u, y: seatY - 78 * u,
                                           width: 88 * u, height: 82 * u),
                        radius: 15 * u, fill: softFill, stroke: ink, lineW: m.lineW * 0.85)
        var j = sitting(cx: cx, ground: ground, hipY: seatY - 7 * u, m: m)
        // 右小腿前后晃
        let swing = CGFloat(sin(t * 2.9))
        j.footR = CGPoint(x: j.kneeR.x + swing * 15 * u,
                          y: ground - max(0, CGFloat(cos(t * 2.9))) * 7 * u)
        j.headTilt = Double(sin(t * 1.45)) * 5
        j.breathing = CGFloat((sin(t * 1.8) + 1) / 2)
        drawBody(&ctx, j: j, m: m)
        fillRoundedRect(&ctx, rect: CGRect(x: cx - 50 * u, y: seatY,
                                           width: 100 * u, height: 9 * u),
                        radius: 4 * u, fill: paperFill, stroke: ink, lineW: m.lineW)
        for sx in [-1, 1] as [CGFloat] {
            strokeLine(&ctx, points: [CGPoint(x: cx + sx * 42 * u, y: seatY + 9 * u),
                                      CGPoint(x: cx + sx * 42 * u, y: ground)],
                       width: m.lineW, color: ink)
        }
        // 音符小点缀（晃腿哼歌）
        let notePhase = (t * 0.55).truncatingRemainder(dividingBy: 1)
        let noteP = CGPoint(x: j.head.x + (m.headRx + 22 * u),
                            y: j.head.y - 16 * u - CGFloat(notePhase) * 20 * u)
        drawText(&ctx, "♪", at: noteP, size: 17 * u,
                 color: DS.Palette.limeDeep.opacity(0.85 * (1 - notePhase)))
    }

    private func drawLying(_ ctx: inout GraphicsContext, size: CGSize,
                           cx: CGFloat, ground: CGFloat, m: Metrics, t: Double) {
        let u = m.u
        let bedLeft = 30 * u
        let bedRight = size.width - 30 * u
        let mattressY = ground - 30 * u
        // 床头板 + 床垫 + 床腿
        fillRoundedRect(&ctx, rect: CGRect(x: bedLeft - 6 * u, y: mattressY - 52 * u,
                                           width: 14 * u, height: 74 * u),
                        radius: 7 * u, fill: softFill, stroke: ink, lineW: m.lineW)
        fillRoundedRect(&ctx, rect: CGRect(x: bedLeft, y: mattressY,
                                           width: bedRight - bedLeft, height: 22 * u),
                        radius: 9 * u, fill: paperFill, stroke: ink, lineW: m.lineW)
        for x in [bedLeft + 16 * u, bedRight - 16 * u] {
            strokeLine(&ctx, points: [CGPoint(x: x, y: mattressY + 22 * u),
                                      CGPoint(x: x, y: ground)],
                       width: m.lineW, color: ink)
        }
        // 枕头
        fillRoundedRect(&ctx, rect: CGRect(x: bedLeft + 8 * u, y: mattressY - 20 * u,
                                           width: 58 * u, height: 24 * u),
                        radius: 11 * u, fill: softFill, stroke: ink, lineW: m.lineW * 0.85)

        let breathe = CGFloat((sin(t * 1.5) + 1) / 2) * 3.5 * u
        let headC = CGPoint(x: bedLeft + 40 * u, y: mattressY - 30 * u)
        // 被子：肚子处隆起，隆起高度随 fatness + 呼吸
        let bellyBump = (12 + 20 * f) * u + breathe
        var blanket = Path()
        blanket.move(to: CGPoint(x: headC.x + m.headRx * 0.7, y: mattressY - 6 * u))
        blanket.addQuadCurve(
            to: CGPoint(x: cx + 6 * u, y: mattressY - 16 * u - bellyBump),
            control: CGPoint(x: cx - 52 * u, y: mattressY - 18 * u - bellyBump))
        blanket.addQuadCurve(
            to: CGPoint(x: bedRight - 26 * u, y: mattressY - 20 * u),
            control: CGPoint(x: cx + 62 * u, y: mattressY - 14 * u - bellyBump * 0.55))
        blanket.addLine(to: CGPoint(x: bedRight - 8 * u, y: mattressY + 4 * u))
        blanket.addLine(to: CGPoint(x: headC.x + m.headRx * 0.7, y: mattressY + 4 * u))
        blanket.closeSubpath()
        ctx.fill(blanket, with: .color(DS.Palette.lime.opacity(scheme == .dark ? 0.85 : 0.75)))
        ctx.stroke(blanket, with: .color(ink),
                   style: StrokeStyle(lineWidth: m.lineW, lineJoin: .round))
        // 被子褶皱线
        strokeLine(&ctx, points: [CGPoint(x: cx + 40 * u, y: mattressY - 12 * u - bellyBump * 0.6),
                                  CGPoint(x: cx + 52 * u, y: mattressY + 2 * u)],
                   width: 2.4 * u, color: ink.opacity(0.35))
        // 脚丫隆起
        fillEllipse(&ctx, center: CGPoint(x: bedRight - 30 * u, y: mattressY - 22 * u),
                    size: CGSize(width: 26 * u, height: 17 * u),
                    color: paperFill, stroke: ink, lineW: m.lineW * 0.85)
        // 露在被子外的手臂
        strokeLine(&ctx, points: [CGPoint(x: headC.x + m.headRx + 12 * u, y: mattressY - 14 * u - bellyBump * 0.5),
                                  CGPoint(x: cx - 18 * u, y: mattressY - 10 * u - bellyBump * 0.72)],
                   width: m.limbW, color: ink)
        drawHand(&ctx, at: CGPoint(x: cx - 16 * u, y: mattressY - 10 * u - bellyBump * 0.72), m: m)
        // 头（闭眼微笑，长发摊在枕头上）
        if gender == .female {
            fillEllipse(&ctx, center: CGPoint(x: headC.x - 8 * u, y: headC.y + 8 * u),
                        size: CGSize(width: (m.headRx + 15 * u) * 2, height: m.headRy * 1.7),
                        color: ink)
        }
        drawHead(&ctx, center: headC, tilt: -6, face: .closedEyes, m: m)
        // Zzz 漂浮
        for i in 0..<3 {
            let phase = (t / 2.6 + Double(i) / 3).truncatingRemainder(dividingBy: 1)
            let p = CGPoint(x: headC.x + (34 + CGFloat(phase) * 42) * u,
                            y: headC.y - (34 + CGFloat(phase) * 52) * u)
            drawText(&ctx, "Z", at: p, size: (14 + CGFloat(phase) * 15) * u,
                     color: DS.Palette.limeDeep.opacity(0.9 * (1 - phase)))
        }
        // 月亮
        let moonC = CGPoint(x: size.width - 52 * u, y: 34 * u)
        var moon = Path()
        moon.addArc(center: moonC, radius: 14 * u,
                    startAngle: .degrees(55), endAngle: .degrees(305), clockwise: false)
        moon.addQuadCurve(to: CGPoint(x: moonC.x + 8 * u, y: moonC.y + 11.5 * u),
                          control: CGPoint(x: moonC.x - 3 * u, y: moonC.y))
        moon.closeSubpath()
        ctx.fill(moon, with: .color(DS.Palette.lime))
        ctx.stroke(moon, with: .color(ink),
                   style: StrokeStyle(lineWidth: m.lineW * 0.8, lineJoin: .round))
    }

    private func drawRunning(_ ctx: inout GraphicsContext, size: CGSize,
                             cx: CGFloat, ground: CGFloat, m: Metrics, t: Double) {
        let u = m.u
        // 速度线（向后流动）
        for i in 0..<4 {
            let speed = (t * 130 + Double(i) * 37).truncatingRemainder(dividingBy: 64)
            let x = cx - (58 + CGFloat(speed)) * u
            let y = ground - CGFloat(38 + i * 30) * u
            strokeLine(&ctx, points: [CGPoint(x: x, y: y),
                                      CGPoint(x: x + 30 * u, y: y)],
                       width: 3.4 * u, color: ink.opacity(0.30))
        }
        let phase = t * 7.2
        let s = CGFloat(sin(phase))
        let c = CGFloat(cos(phase))
        var j = standing(cx: cx + 8 * u, ground: ground, m: m,
                         bob: -abs(c) * 6 * u, leanX: 13 * u)
        // 双腿交替跨步（膝盖弯曲）
        j.kneeL = CGPoint(x: j.hip.x + s * 26 * u - 4 * u, y: j.hip.y + 30 * u - max(0, c) * 9 * u)
        j.footL = CGPoint(x: j.hip.x + s * 40 * u, y: ground - max(0, -c) * 20 * u)
        j.kneeR = CGPoint(x: j.hip.x - s * 26 * u - 4 * u, y: j.hip.y + 30 * u - max(0, -c) * 9 * u)
        j.footR = CGPoint(x: j.hip.x - s * 40 * u, y: ground - max(0, c) * 20 * u)
        // 双臂与腿反向摆动
        j.elbowL = CGPoint(x: j.shoulderL.x - s * 15 * u, y: j.shoulderL.y + 25 * u)
        j.handL = CGPoint(x: j.elbowL.x + 15 * u + s * 9 * u, y: j.elbowL.y - 13 * u)
        j.elbowR = CGPoint(x: j.shoulderR.x + s * 15 * u, y: j.shoulderR.y + 25 * u)
        j.handR = CGPoint(x: j.elbowR.x + 15 * u - s * 9 * u, y: j.elbowR.y - 13 * u)
        j.headTilt = 6
        j.face = .focused
        drawBody(&ctx, j: j, m: m)
        // 汗滴飞溅
        for i in 0..<3 {
            let p = (t * 2.1 + Double(i) / 3).truncatingRemainder(dividingBy: 1)
            let pos = CGPoint(x: j.head.x - m.headRx - CGFloat(p) * 30 * u,
                              y: j.head.y - 8 * u - CGFloat(p) * 14 * u + CGFloat(p * p) * 22 * u)
            drawDroplet(&ctx, at: pos, r: 3.6 * u,
                        color: DS.Semantic.fat.opacity(0.85 * (1 - p)))
        }
    }

    private func drawDumbbell(_ ctx: inout GraphicsContext, cx: CGFloat,
                              ground: CGFloat, m: Metrics, t: Double) {
        let u = m.u
        var j = standing(cx: cx, ground: ground, m: m,
                         bob: CGFloat(sin(t * 2.6)) * 2 * u)
        // 双臂交替弯举：curl 0=放下 1=举起
        let curlL = CGFloat((sin(t * 2.6) + 1) / 2)
        let curlR = CGFloat((sin(t * 2.6 + .pi) + 1) / 2)
        j.elbowL = CGPoint(x: j.shoulderL.x - 10 * u, y: j.shoulderL.y + 29 * u)
        j.elbowR = CGPoint(x: j.shoulderR.x + 10 * u, y: j.shoulderR.y + 29 * u)
        j.handL = CGPoint(x: j.elbowL.x - (3 - curlL * 9) * u,
                          y: j.elbowL.y + (27 - curlL * 42) * u)
        j.handR = CGPoint(x: j.elbowR.x + (3 - curlR * 9) * u,
                          y: j.elbowR.y + (27 - curlR * 42) * u)
        // 用力表情随节奏
        j.face = (curlL > 0.85 || curlR > 0.85) ? .open : .focused
        drawBody(&ctx, j: j, m: m)
        drawDumbbellProp(&ctx, at: j.handL, m: m)
        drawDumbbellProp(&ctx, at: j.handR, m: m)
        // 用力小弧线
        if curlL > 0.7 || curlR > 0.7 {
            for sx in [-1, 1] as [CGFloat] {
                let c = CGPoint(x: j.head.x + sx * (m.headRx + 13 * u), y: j.head.y - 14 * u)
                strokeLine(&ctx, points: [CGPoint(x: c.x, y: c.y),
                                          CGPoint(x: c.x + sx * 7 * u, y: c.y - 7 * u)],
                           width: 3 * u, color: DS.Palette.limeDeep.opacity(0.8))
            }
        }
    }

    private func drawRest(_ ctx: inout GraphicsContext, cx: CGFloat,
                          ground: CGFloat, m: Metrics, t: Double) {
        let u = m.u
        // 小板凳
        let seatY = ground - 34 * u
        fillRoundedRect(&ctx, rect: CGRect(x: cx - 42 * u, y: seatY,
                                           width: 84 * u, height: 9 * u),
                        radius: 4 * u, fill: paperFill, stroke: ink, lineW: m.lineW)
        for sx in [-1, 1] as [CGFloat] {
            strokeLine(&ctx, points: [CGPoint(x: cx + sx * 34 * u, y: seatY + 9 * u),
                                      CGPoint(x: cx + sx * 38 * u, y: ground)],
                       width: m.lineW, color: ink)
        }
        var j = sitting(cx: cx, ground: ground, hipY: seatY - 6 * u, m: m)
        // 身体前倾喘气：头和肩下沉前探
        let pant = CGFloat(sin(t * 4.4))
        j.neck.x += 7 * u
        j.neck.y += 5 * u + pant * 1.6 * u
        j.head.x += 9 * u
        j.head.y += 8 * u + pant * 2 * u
        j.shoulderL.x += 7 * u; j.shoulderL.y += 5 * u
        j.shoulderR.x += 7 * u; j.shoulderR.y += 5 * u
        // 右手擦汗（额头前来回）
        let wipe = CGFloat(sin(t * 5.2)) * 7 * u
        j.elbowR = CGPoint(x: j.shoulderR.x + 22 * u, y: j.shoulderR.y + 6 * u)
        j.handR = CGPoint(x: j.head.x + m.headRx * 0.55 + wipe,
                          y: j.head.y - m.headRy * 0.62)
        j.face = .open
        j.breathing = CGFloat((sin(t * 4.4) + 1) / 2)
        drawBody(&ctx, j: j, m: m)
        // 擦汗的手在额头前（重绘于头之上）
        drawHand(&ctx, at: j.handR, m: m)
        // 毛巾搭在脖子上
        strokeLine(&ctx, points: [CGPoint(x: j.neck.x - m.torsoHalf * 0.8, y: j.neck.y + 10 * u),
                                  CGPoint(x: j.neck.x - m.torsoHalf * 0.8 - 3 * u, y: j.neck.y + 34 * u)],
                   width: 9 * u, color: DS.Palette.lime)
        // 汗滴
        for i in 0..<3 {
            let p = (t * 1.4 + Double(i) / 3).truncatingRemainder(dividingBy: 1)
            let pos = CGPoint(x: j.head.x + m.headRx + (6 + CGFloat(p) * 16) * u,
                              y: j.head.y - 6 * u + CGFloat(p) * 26 * u)
            drawDroplet(&ctx, at: pos, r: 3.6 * u,
                        color: DS.Semantic.fat.opacity(0.85 * (1 - p)))
        }
    }

    private func drawCheer(_ ctx: inout GraphicsContext, size: CGSize,
                           cx: CGFloat, ground: CGFloat, m: Metrics, t: Double) {
        let u = m.u
        let jump = abs(CGFloat(sin(t * 3.4)))
        var j = standing(cx: cx, ground: ground, m: m, bob: -jump * 10 * u)
        // 双臂上举 V 字，随跳跃摆动
        let sway = CGFloat(sin(t * 6.8)) * 6 * u
        j.elbowL = CGPoint(x: j.shoulderL.x - 19 * u, y: j.shoulderL.y - 20 * u)
        j.elbowR = CGPoint(x: j.shoulderR.x + 19 * u, y: j.shoulderR.y - 20 * u)
        j.handL = CGPoint(x: j.elbowL.x - 8 * u + sway, y: j.elbowL.y - 24 * u)
        j.handR = CGPoint(x: j.elbowR.x + 8 * u + sway, y: j.elbowR.y - 24 * u)
        // 腿弯曲收起
        j.kneeL = CGPoint(x: j.hip.x - 19 * u, y: j.hip.y + 27 * u)
        j.kneeR = CGPoint(x: j.hip.x + 19 * u, y: j.hip.y + 27 * u)
        j.footL = CGPoint(x: j.hip.x - 13 * u, y: ground - jump * 13 * u)
        j.footR = CGPoint(x: j.hip.x + 13 * u, y: ground - jump * 13 * u)
        j.face = .open
        drawBody(&ctx, j: j, m: m)
        // 星星闪烁
        let stars: [(CGFloat, CGFloat)] = [(-74, -128), (76, -138), (-92, -74),
                                           (94, -66), (-52, -158), (54, -162)]
        for (i, s) in stars.enumerated() {
            let tw = CGFloat((sin(t * 4.6 + Double(i) * 1.3) + 1) / 2)
            let p = CGPoint(x: cx + s.0 * u, y: ground + s.1 * u)
            drawStar(&ctx, at: p, r: (6 + tw * 5) * u,
                     color: DS.Palette.limeDeep.opacity(0.35 + 0.65 * Double(tw)))
        }
    }

    // MARK: 身体绘制（姿态无关部分）

    private func drawBody(_ ctx: inout GraphicsContext, j: Joints, m: Metrics,
                          hideLowerBody: Bool = false) {
        let u = m.u
        // 女性长发（身体后层）
        if gender == .female {
            fillEllipse(&ctx,
                        center: CGPoint(x: j.head.x, y: j.head.y + m.headRy * 0.85),
                        size: CGSize(width: (m.headRx + 9 * u) * 2,
                                     height: m.headRy * 2 + 46 * u),
                        color: ink)
        }
        if !hideLowerBody {
            // 腿：男性长裤更粗，女性裙下细腿
            let legW = gender == .male ? m.limbW + 4.5 * u : max(4.5 * u, m.limbW - 1.5 * u)
            strokeLine(&ctx, points: [j.hip, j.kneeL, j.footL], width: legW, color: ink)
            strokeLine(&ctx, points: [j.hip, j.kneeR, j.footR], width: legW, color: ink)
            // 鞋
            for foot in [j.footL, j.footR] {
                fillEllipse(&ctx, center: CGPoint(x: foot.x + 4 * u, y: foot.y - 2.5 * u),
                            size: CGSize(width: 19 * u, height: 8.5 * u),
                            color: paperFill, stroke: ink, lineW: m.lineW * 0.85)
            }
        }
        // 躯干
        let waistHalf = m.bellyHalf * 0.84
        let torsoTop = j.neck.y + 2 * u
        fillPolygon(&ctx, points: [
            CGPoint(x: j.neck.x - m.torsoHalf, y: torsoTop),
            CGPoint(x: j.neck.x + m.torsoHalf, y: torsoTop),
            CGPoint(x: j.hip.x + waistHalf, y: j.hip.y + 6 * u),
            CGPoint(x: j.hip.x - waistHalf, y: j.hip.y + 6 * u),
        ], fill: paperFill, stroke: ink, lineW: m.lineW)
        // 肚子椭圆（随 fatness + 呼吸）
        let bellyW = m.bellyHalf * 2 * (1 + j.breathing * 0.045)
        fillEllipse(&ctx,
                    center: CGPoint(x: (j.neck.x + j.hip.x) / 2, y: j.hip.y - 13 * u),
                    size: CGSize(width: bellyW, height: m.bellyH),
                    color: paperFill, stroke: ink, lineW: m.lineW * 0.9)
        if gender == .male {
            // T 恤青柠条纹
            let stripeY = j.neck.y + 17 * u
            let stripeHalf = m.torsoHalf * 0.72
            strokeLine(&ctx, points: [CGPoint(x: j.neck.x - stripeHalf, y: stripeY),
                                      CGPoint(x: j.neck.x + stripeHalf, y: stripeY)],
                       width: 5.5 * u, color: DS.Palette.lime)
        } else {
            // 裙子：腰到膝上，裙摆宽随 fatness
            let hemHalf = m.bellyHalf + 15 * u
            let hemY = j.hip.y + 36 * u
            if !hideLowerBody {
                fillPolygon(&ctx, points: [
                    CGPoint(x: j.hip.x - waistHalf, y: j.hip.y - 8 * u),
                    CGPoint(x: j.hip.x + waistHalf, y: j.hip.y - 8 * u),
                    CGPoint(x: j.hip.x + hemHalf, y: hemY),
                    CGPoint(x: j.hip.x - hemHalf, y: hemY),
                ], fill: paperFill, stroke: ink, lineW: m.lineW)
                // 裙摆青柠边
                strokeLine(&ctx, points: [CGPoint(x: j.hip.x - hemHalf + 3 * u, y: hemY - 5 * u),
                                          CGPoint(x: j.hip.x + hemHalf - 3 * u, y: hemY - 5 * u)],
                           width: 4.5 * u, color: DS.Palette.lime)
            }
        }
        // 手臂 + 手
        strokeLine(&ctx, points: [j.shoulderL, j.elbowL, j.handL], width: m.limbW, color: ink)
        strokeLine(&ctx, points: [j.shoulderR, j.elbowR, j.handR], width: m.limbW, color: ink)
        drawHand(&ctx, at: j.handL, m: m)
        drawHand(&ctx, at: j.handR, m: m)
        // 头
        drawHead(&ctx, center: j.head, tilt: j.headTilt, face: j.face, m: m)
    }

    private func drawHead(_ ctx: inout GraphicsContext, center: CGPoint,
                          tilt: Double, face: BuddyFace, m: Metrics) {
        let u = m.u
        var c = ctx
        c.translateBy(x: center.x, y: center.y)
        c.rotate(by: .degrees(tilt))
        c.translateBy(x: -center.x, y: -center.y)

        // 脸
        fillEllipse(&c, center: center,
                    size: CGSize(width: m.headRx * 2, height: m.headRy * 2),
                    color: paperFill, stroke: ink, lineW: m.lineW)
        // 头发：男性短发盖，女性刘海 + 两侧发束
        var hair = Path()
        hair.addArc(center: CGPoint(x: center.x, y: center.y - 2 * u),
                    radius: m.headRx + 1.5 * u,
                    startAngle: .degrees(178), endAngle: .degrees(362),
                    clockwise: false)
        hair.addQuadCurve(to: CGPoint(x: center.x - m.headRx - 1.5 * u, y: center.y - 2 * u),
                          control: CGPoint(x: center.x, y: center.y - m.headRy * 0.52))
        hair.closeSubpath()
        c.fill(hair, with: .color(ink))
        if gender == .female {
            for sx in [-1, 1] as [CGFloat] {
                strokeLine(&c, points: [
                    CGPoint(x: center.x + sx * (m.headRx - 1 * u), y: center.y - 6 * u),
                    CGPoint(x: center.x + sx * (m.headRx + 3 * u), y: center.y + m.headRy + 17 * u),
                ], width: 8 * u, color: ink)
            }
            // 青柠发夹
            fillEllipse(&c, center: CGPoint(x: center.x + m.headRx * 0.62,
                                            y: center.y - m.headRy * 0.68),
                        size: CGSize(width: 9 * u, height: 9 * u),
                        color: DS.Palette.lime, stroke: ink, lineW: 2 * u)
        } else {
            // 青柠运动发带
            strokeLine(&c, points: [
                CGPoint(x: center.x - m.headRx * 0.94, y: center.y - m.headRy * 0.58),
                CGPoint(x: center.x + m.headRx * 0.94, y: center.y - m.headRy * 0.58),
            ], width: 5.5 * u, color: DS.Palette.lime)
        }
        // 腮红
        for sx in [-1, 1] as [CGFloat] {
            fillEllipse(&c, center: CGPoint(x: center.x + sx * m.headRx * 0.58,
                                            y: center.y + 7 * u),
                        size: CGSize(width: 11 * u, height: 7 * u),
                        color: Color.pink.opacity(0.38))
        }
        // 眼睛
        let eyeY = center.y - 1 * u
        let eyeDX = m.headRx * 0.37
        switch face {
        case .closedEyes:
            for sx in [-1, 1] as [CGFloat] {
                var arc = Path()
                arc.addArc(center: CGPoint(x: center.x + sx * eyeDX, y: eyeY - 3 * u),
                           radius: 4.6 * u,
                           startAngle: .degrees(15), endAngle: .degrees(165),
                           clockwise: false)
                c.stroke(arc, with: .color(ink),
                         style: StrokeStyle(lineWidth: 2.8 * u, lineCap: .round))
            }
        case .focused:
            for sx in [-1, 1] as [CGFloat] {
                fillEllipse(&c, center: CGPoint(x: center.x + sx * eyeDX, y: eyeY),
                            size: CGSize(width: 5 * u, height: 6.5 * u), color: ink)
                // 眉毛下压
                strokeLine(&c, points: [
                    CGPoint(x: center.x + sx * eyeDX - sx * 5 * u, y: eyeY - 8.5 * u),
                    CGPoint(x: center.x + sx * eyeDX + sx * 5 * u, y: eyeY - 6.5 * u),
                ], width: 2.8 * u, color: ink)
            }
        case .smile, .open:
            for sx in [-1, 1] as [CGFloat] {
                fillEllipse(&c, center: CGPoint(x: center.x + sx * eyeDX, y: eyeY),
                            size: CGSize(width: 5.2 * u, height: 7 * u), color: ink)
            }
        }
        // 嘴
        switch face {
        case .open:
            fillEllipse(&c, center: CGPoint(x: center.x, y: center.y + 10.5 * u),
                        size: CGSize(width: 10 * u, height: 12 * u),
                        color: ink)
        case .focused:
            strokeLine(&c, points: [CGPoint(x: center.x - 4.5 * u, y: center.y + 10.5 * u),
                                    CGPoint(x: center.x + 4.5 * u, y: center.y + 10.5 * u)],
                       width: 2.8 * u, color: ink)
        case .smile, .closedEyes:
            var arc = Path()
            arc.addArc(center: CGPoint(x: center.x, y: center.y + 4.5 * u),
                       radius: 7.5 * u,
                       startAngle: .degrees(20), endAngle: .degrees(160),
                       clockwise: false)
            c.stroke(arc, with: .color(ink),
                     style: StrokeStyle(lineWidth: 2.9 * u, lineCap: .round))
        }
    }

    // MARK: 道具

    private func drawHand(_ ctx: inout GraphicsContext, at p: CGPoint, m: Metrics) {
        let r = (5.5 + 1.6 * f) * m.u
        fillEllipse(&ctx, center: p, size: CGSize(width: r * 2, height: r * 2),
                    color: paperFill, stroke: ink, lineW: m.lineW * 0.8)
    }

    private func drawDumbbellProp(_ ctx: inout GraphicsContext, at hand: CGPoint, m: Metrics) {
        let u = m.u
        // 杠
        strokeLine(&ctx, points: [CGPoint(x: hand.x - 19 * u, y: hand.y),
                                  CGPoint(x: hand.x + 19 * u, y: hand.y)],
                   width: 4.5 * u, color: ink)
        // 杠铃片（青柠大片 + 墨色小片）
        for sx in [-1, 1] as [CGFloat] {
            fillRoundedRect(&ctx, rect: CGRect(x: hand.x + sx * 13 * u - 3.5 * u,
                                               y: hand.y - 12 * u,
                                               width: 7 * u, height: 24 * u),
                            radius: 3 * u, fill: DS.Palette.lime, stroke: ink,
                            lineW: m.lineW * 0.8)
            fillRoundedRect(&ctx, rect: CGRect(x: hand.x + sx * 19.5 * u - 2.5 * u,
                                               y: hand.y - 8.5 * u,
                                               width: 5 * u, height: 17 * u),
                            radius: 2.5 * u, fill: ink, stroke: ink, lineW: 1)
        }
    }

    private func drawBottle(_ ctx: inout GraphicsContext, hand: CGPoint,
                            m: Metrics, tilt: Double) {
        let u = m.u
        var c = ctx
        c.translateBy(x: hand.x, y: hand.y)
        c.rotate(by: .degrees(tilt))
        c.translateBy(x: -hand.x, y: -hand.y)
        // 瓶身（瓶口朝嘴）
        fillRoundedRect(&c, rect: CGRect(x: hand.x - 8.5 * u, y: hand.y - 34 * u,
                                         width: 17 * u, height: 32 * u),
                        radius: 7 * u, fill: DS.Semantic.fat.opacity(0.85),
                        stroke: ink, lineW: m.lineW * 0.85)
        // 水位线
        strokeLine(&c, points: [CGPoint(x: hand.x - 7 * u, y: hand.y - 16 * u),
                                CGPoint(x: hand.x + 7 * u, y: hand.y - 16 * u)],
                   width: 2.6 * u, color: Color.white.opacity(0.75))
        // 瓶盖
        fillRoundedRect(&c, rect: CGRect(x: hand.x - 4.5 * u, y: hand.y - 42 * u,
                                         width: 9 * u, height: 9 * u),
                        radius: 3 * u, fill: DS.Palette.lime, stroke: ink,
                        lineW: m.lineW * 0.8)
    }

    private func drawDroplet(_ ctx: inout GraphicsContext, at p: CGPoint,
                             r: CGFloat, color: Color) {
        var path = Path()
        path.move(to: CGPoint(x: p.x, y: p.y - r * 1.7))
        path.addQuadCurve(to: CGPoint(x: p.x + r, y: p.y + r * 0.5),
                          control: CGPoint(x: p.x + r * 0.9, y: p.y - r * 0.4))
        path.addQuadCurve(to: CGPoint(x: p.x - r, y: p.y + r * 0.5),
                          control: CGPoint(x: p.x, y: p.y + r * 1.5))
        path.addQuadCurve(to: CGPoint(x: p.x, y: p.y - r * 1.7),
                          control: CGPoint(x: p.x - r * 0.9, y: p.y - r * 0.4))
        path.closeSubpath()
        ctx.fill(path, with: .color(color))
    }

    private func drawStar(_ ctx: inout GraphicsContext, at p: CGPoint,
                          r: CGFloat, color: Color) {
        var path = Path()
        for i in 0..<10 {
            let radius = i % 2 == 0 ? r : r * 0.45
            let angle = -Double.pi / 2 + Double(i) * Double.pi / 5
            let point = CGPoint(x: p.x + CGFloat(cos(angle)) * radius,
                                y: p.y + CGFloat(sin(angle)) * radius)
            if i == 0 { path.move(to: point) } else { path.addLine(to: point) }
        }
        path.closeSubpath()
        ctx.fill(path, with: .color(color))
    }

    // MARK: 基础图元

    private func strokeLine(_ ctx: inout GraphicsContext, points: [CGPoint],
                            width: CGFloat, color: Color) {
        guard points.count > 1 else { return }
        var path = Path()
        path.move(to: points[0])
        for p in points.dropFirst() { path.addLine(to: p) }
        ctx.stroke(path, with: .color(color),
                   style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
    }

    private func fillEllipse(_ ctx: inout GraphicsContext, center: CGPoint,
                             size: CGSize, color: Color,
                             stroke: Color? = nil, lineW: CGFloat = 3) {
        let rect = CGRect(x: center.x - size.width / 2, y: center.y - size.height / 2,
                          width: size.width, height: size.height)
        let path = Path(ellipseIn: rect)
        ctx.fill(path, with: .color(color))
        if let stroke {
            ctx.stroke(path, with: .color(stroke),
                       style: StrokeStyle(lineWidth: lineW, lineJoin: .round))
        }
    }

    private func fillPolygon(_ ctx: inout GraphicsContext, points: [CGPoint],
                             fill: Color, stroke: Color, lineW: CGFloat) {
        guard points.count > 2 else { return }
        var path = Path()
        path.move(to: points[0])
        for p in points.dropFirst() { path.addLine(to: p) }
        path.closeSubpath()
        ctx.fill(path, with: .color(fill))
        ctx.stroke(path, with: .color(stroke),
                   style: StrokeStyle(lineWidth: lineW, lineJoin: .round))
    }

    private func fillRoundedRect(_ ctx: inout GraphicsContext, rect: CGRect,
                                 radius: CGFloat, fill: Color,
                                 stroke: Color, lineW: CGFloat) {
        let path = Path(roundedRect: rect, cornerRadius: radius)
        ctx.fill(path, with: .color(fill))
        ctx.stroke(path, with: .color(stroke),
                   style: StrokeStyle(lineWidth: lineW, lineJoin: .round))
    }

    private func drawText(_ ctx: inout GraphicsContext, _ string: String,
                          at point: CGPoint, size: CGFloat, color: Color) {
        var resolved = ctx.resolve(
            Text(string).font(.system(size: size, weight: .heavy).italic()))
        resolved.shading = .color(color)
        ctx.draw(resolved, at: point)
    }
}

// MARK: - 首页卡片

/// 小人随机事件：克制频率触发，气泡文案 + 小图标配合
enum BuddyEvent: CaseIterable {
    case yawn        // 打哈欠
    case stretchUp   // 伸懒腰
    case sipWater    // 喝口水
    case phone       // 看手机
    case daydream    // 发呆
    case celebrate   // 小庆祝
    case resistFood  // 被食物诱惑又忍住
    case mirror      // 照镜子

    var symbol: String {
        switch self {
        case .yawn: return "zzz"
        case .stretchUp: return "figure.flexibility"
        case .sipWater: return "drop.fill"
        case .phone: return "iphone"
        case .daydream: return "cloud"
        case .celebrate: return "party.popper.fill"
        case .resistFood: return "hand.raised.fill"
        case .mirror: return "person.crop.circle"
        }
    }
    var thought: String {
        switch self {
        case .yawn: return "哈——欠…昨晚睡够了吗？"
        case .stretchUp: return "伸个懒腰，肩颈都松了"
        case .sipWater: return "咕咚咕咚，补水打卡"
        case .phone: return "刷一下手机…就一下下"
        case .daydream: return "发会儿呆，脑子放空一下"
        case .celebrate: return "小小庆祝，今天没摆烂！"
        case .resistFood: return "炸鸡在向我招手…我忍住了！"
        case .mirror: return "照照镜子，好像瘦了一点？"
        }
    }
    /// 事件偏好的动作（运动事件只在运动时触发，见触发逻辑）
    var preferredScene: BuddyScene {
        switch self {
        case .yawn, .daydream: return .lying
        case .stretchUp: return .stretch
        case .sipWater: return .water
        case .phone, .mirror: return .sitting
        case .celebrate: return .cheer
        case .resistFood: return .wave
        }
    }
}

/// 小人舞台：限定在首页左上区域（约左半屏）内完整显示，自动轮换动作；
/// tapTick 由舞台区点按递增，触发弹跳 + 换动作 + 气泡反应。
struct AvatarBuddyBackdrop: View {
    @AppStorage("ui.glassEnabled") private var glassEnabled: Bool = true
    @Binding var tapTick: Int
    /// 点 GO 确认后：小人切跑步姿态，沿斜向跑道加速跑出屏幕（父级动画驱动 offset）
    var runAway: Bool = false
    @EnvironmentObject var store: AppStore
    @EnvironmentObject var health: HealthKitManager

    @State private var scene: BuddyScene = .wave
    @State private var thoughtIndex = 0
    /// 轮换计时器 id：每次切换递增，.task(id:) 重启，点按也重置 8 秒
    @State private var cycleTick = 0
    /// 当前随机事件（触发时气泡文案配合事件，几秒后自动消失）
    @State private var activeEvent: BuddyEvent?
    /// 事件小图标弹跳相位
    @State private var eventBounce = false
    /// 点按互动弹跳缩放
    @State private var tapBounceScale: CGFloat = 1

    /// 运动状态：计时器进行中 / 手动运动模式 / 苹果健身检测到锻炼
    private var sportActive: Bool {
        store.workoutModeOn || store.manualSportMode || health.snapshot.isWorkoutActive
    }
    /// 实际显示场景：跑出屏幕时强制跑步姿态
    private var shownScene: BuddyScene { runAway ? .running : scene }
    /// 当前允许出现的动作池（运动门控）
    private var allowedScenes: [BuddyScene] {
        BuddyScene.allCases.filter { sportActive || !$0.isSport }
    }

    var body: some View {
        VStack(spacing: 0) {
            thoughtBubble
                .opacity(runAway ? 0 : 1)
            buddyImage
        }
        .frame(maxWidth: .infinity)
        .scaleEffect(tapBounceScale, anchor: .bottom)
        // 沿马路/GO 箭头同方向（右上斜向）跑出屏幕；返回时原路跑回
        .offset(x: runAway ? 640 : 0, y: runAway ? -210 : 0)
        .task(id: cycleTick) {
            try? await Task.sleep(for: .seconds(8))
            guard !Task.isCancelled else { return }
            advance()
        }
        .onChange(of: tapTick) { _, _ in
            // 点人物互动：先压一下再弹起，同时换动作 + 气泡反应
            withAnimation(.spring(response: 0.16, dampingFraction: 0.55)) {
                tapBounceScale = 0.93
            }
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(130))
                withAnimation(.spring(response: 0.42, dampingFraction: 0.42)) {
                    tapBounceScale = 1.05
                }
                try? await Task.sleep(for: .milliseconds(190))
                withAnimation(.spring(response: 0.4, dampingFraction: 0.7)) {
                    tapBounceScale = 1
                }
            }
            advance()
        }
        .onChange(of: sportActive) { _, active in
            if !active && scene.isSport {
                withAnimation(.spring(response: 0.5, dampingFraction: 0.8)) {
                    scene = allowedScenes.randomElement() ?? .wave
                }
            }
            if active && !scene.isSport {
                withAnimation(.spring(response: 0.5, dampingFraction: 0.75)) {
                    scene = [.running, .dumbbell].randomElement() ?? .dumbbell
                }
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("拟人小人，\(currentThought)")
    }

    /// 定稿素材图：白底用 multiply 融进粉彩背景（线条保留、白底消失），
    /// 待机呼吸/摇摆 + 各场景专属动效叠加，切换弹性过渡。
    private var buddyImage: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            let speed = sportActive ? 2.8 : 1.15
            let breath = 1 + sin(t * speed) * (sportActive ? 0.020 : 0.011)
            let bob: CGFloat = shownScene == .running
                ? abs(sin(t * 7)) * -7
                : sin(t * speed) * (sportActive ? 3.0 : 2.0)
            let sway = sin(t * speed * 0.7) * (shownScene == .sitting ? 1.6 : 0.7)
            let runX: CGFloat = shownScene == .running && !runAway ? sin(t * 3.5) * 14 : 0
            ZStack {
                BuddyRoad()
                if let img = BuddyAssets.image(shownScene.assetKey) {
                    Image(uiImage: img)
                        .resizable().scaledToFit()
                        .frame(maxWidth: .infinity)
                        .frame(height: 216)
                        .blendMode(.multiply)
                        .scaleEffect(x: (1 + fatness * 0.26) * breath, y: breath, anchor: .bottom)
                        .rotationEffect(.degrees(sway), anchor: .bottom)
                        .offset(x: runX, y: bob)
                        .id(shownScene)
                        .transition(.opacity.combined(with: .scale(scale: 0.88, anchor: .bottom))
                            .combined(with: .offset(y: 14)))
                } else {
                    BuddyFigure(scene: shownScene, fatness: fatness,
                                gender: store.profile.gender, height: 216)
                }
                sceneMotion(t: t)
            }
        }
        .frame(maxWidth: .infinity)
        .overlay(alignment: .topTrailing) {
            if let event = activeEvent {
                Image(systemName: event.symbol)
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(DS.Palette.ink)
                    .frame(width: 38, height: 38)
                    .background(Circle().fill(glassEnabled ? Color.white.opacity(0.45) : Color.white))
                    .overlay(Circle().strokeBorder(Color.white.opacity(0.8), lineWidth: 1.2))
                    .scaleEffect(eventBounce ? 1.18 : 0.9)
                    .offset(x: -2, y: 2)
                    .transition(.scale.combined(with: .opacity))
            }
        }
        .animation(.spring(response: 0.5, dampingFraction: 0.62), value: shownScene)
        .animation(.spring(response: 0.8, dampingFraction: 0.85), value: fatness)
        .animation(.spring(response: 0.4, dampingFraction: 0.6), value: activeEvent)
    }

    /// 各场景专属动效层（线条感小元素，叠在素材上让小人「活」起来）
    @ViewBuilder
    private func sceneMotion(t: Double) -> some View {
        switch shownScene {
        case .typing:
            // 键盘敲击点：三颗小点轮流跳 + 偶尔冒星
            VStack {
                Spacer()
                HStack(spacing: 10) {
                    ForEach(0..<3, id: \.self) { i in
                        Circle().fill(DS.Palette.ink.opacity(0.75))
                            .frame(width: 6, height: 6)
                            .offset(y: -abs(sin(t * 9 + Double(i) * 2.1)) * 7)
                    }
                }
                .padding(.bottom, 46).padding(.leading, 34)
            }
        case .sitting:
            // 沙发晃腿弧线 + 手机微光呼吸
            VStack {
                Spacer()
                HStack(spacing: 26) {
                    ForEach(0..<2, id: \.self) { i in
                        Image(systemName: "iphone")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(DS.Palette.skyDeep)
                            .opacity(i == 0 ? 0.45 + 0.4 * sin(t * 2.2) : 0)
                            .rotationEffect(.degrees(sin(t * 2.2) * 8))
                    }
                    Image(systemName: "wind")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(DS.Palette.ink.opacity(0.5))
                        .offset(x: sin(t * 3.2) * 6)
                        .opacity(0.35 + 0.3 * sin(t * 3.2))
                }
                .padding(.bottom, 30)
            }
        case .lying:
            // Zzz 飘升
            VStack {
                HStack {
                    Spacer()
                    ZStack {
                        ForEach(0..<3, id: \.self) { i in
                            let phase = (t * 0.45 + Double(i) * 0.33)
                                .truncatingRemainder(dividingBy: 1)
                            Text("Z")
                                .font(.system(size: 15 + CGFloat(i) * 6, weight: .heavy,
                                              design: .rounded))
                                .foregroundStyle(DS.Palette.lavenderDeep)
                                .opacity(1 - phase)
                                .offset(x: CGFloat(phase) * 22, y: -CGFloat(phase) * 44)
                        }
                    }
                    .padding(.trailing, 30).padding(.top, 18)
                }
                Spacer()
            }
        case .running:
            // 马路中线虚线沿跑道方向流动（两条边线见 roadLines）
            VStack {
                Spacer()
                HStack(spacing: 16) {
                    ForEach(0..<6, id: \.self) { _ in
                        Capsule().fill(DS.Palette.ink.opacity(0.55))
                            .frame(width: 26, height: 3.5)
                    }
                }
                .offset(x: -CGFloat((t * 1.6).truncatingRemainder(dividingBy: 1)) * 42)
                .rotationEffect(.degrees(BuddyRoad.angle))
                .padding(.bottom, 16)
            }
            .clipped()
        case .dumbbell, .rest:
            // 汗滴下落 + 呼气
            VStack {
                HStack(spacing: 16) {
                    ForEach(0..<3, id: \.self) { i in
                        let phase = (t * 0.9 + Double(i) * 0.33)
                            .truncatingRemainder(dividingBy: 1)
                        Image(systemName: "drop.fill")
                            .font(.system(size: 11))
                            .foregroundStyle(DS.Palette.skyDeep)
                            .opacity(1 - phase)
                            .offset(y: CGFloat(phase) * 30)
                    }
                    Text("呼——")
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                        .foregroundStyle(DS.Palette.ink.opacity(0.65))
                        .opacity(0.4 + 0.6 * abs(sin(t * 2.6)))
                        .offset(x: abs(sin(t * 2.6)) * 8)
                }
                .padding(.top, 18)
                Spacer()
            }
        case .stretch, .wave, .cheer, .water:
            // 挥手/拉伸/庆祝/喝水：小星星环绕闪烁
            VStack {
                HStack(spacing: 24) {
                    ForEach(0..<3, id: \.self) { i in
                        Image(systemName: "sparkle")
                            .font(.system(size: 14 + CGFloat(i) * 3, weight: .bold))
                            .foregroundStyle(DS.Palette.creamDeep)
                            .opacity(0.35 + 0.6 * abs(sin(t * 2.4 + Double(i) * 2.0)))
                            .scaleEffect(0.8 + 0.35 * abs(sin(t * 2.4 + Double(i) * 2.0)))
                            .rotationEffect(.degrees(sin(t * 1.8 + Double(i)) * 24))
                    }
                }
                .padding(.top, 14)
                Spacer()
            }
        }
    }

    /// 当前体型阶段序号 0…3（按目标进度）
    private var stageIndex: Int {
        min(3, max(0, Int(targetProgress * 4)))
    }

    // MARK: 想法气泡

    /// 碎碎念气泡：手绘线条云朵描边（非实心色块）+ 手写感字体，轻微歪斜
    private var thoughtBubble: some View {
        VStack(spacing: 2) {
            Text(currentThought)
                .font(.custom("HannotateSC-W5", size: 16))
                .foregroundStyle(DS.Palette.ink)
                .multilineTextAlignment(.center)
                .lineLimit(3)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 18)
                .padding(.vertical, 14)
                // 限宽成正常云朵比例（不再扁长椭圆），长句自动换行不溢出
                .frame(width: 168)
                .frame(minHeight: 64)
                .background {
                    HandDrawnCloud()
                        .fill(Color.white.opacity(glassEnabled ? 0.55 : 0.96))
                        .overlay(HandDrawnCloud().stroke(
                            DS.Palette.ink.opacity(0.82),
                            style: StrokeStyle(lineWidth: 1.9, lineCap: .round,
                                               lineJoin: .round)))
                }
                .rotationEffect(.degrees(-1.1))
                .id(currentThought)
                .transition(.opacity.combined(with: .scale(scale: 0.9))
                    .combined(with: .offset(y: 6)))
            // 气泡小尾巴：两个线条空心圆
            Circle().strokeBorder(DS.Palette.ink.opacity(0.75), lineWidth: 1.6)
                .background(Circle().fill(Color.white.opacity(0.4)))
                .frame(width: 11, height: 11).offset(x: 14)
            Circle().strokeBorder(DS.Palette.ink.opacity(0.65), lineWidth: 1.4)
                .background(Circle().fill(Color.white.opacity(0.35)))
                .frame(width: 7, height: 7).offset(x: 22)
        }
        .frame(maxWidth: .infinity, alignment: .center)
        .animation(.spring(response: 0.45, dampingFraction: 0.72), value: currentThought)
    }

    // MARK: 数据计算

    private var currentKg: Double { store.latestWeightKg }
    /// 初始体重：最早一条记录，无记录则当前体重
    private var initialKg: Double {
        store.weights.sorted { $0.date < $1.date }.first?.kg ?? store.latestWeightKg
    }
    private var targetKg: Double { store.profile.targetKg }
    /// 已减斤数（可为负 = 比初始重）
    private var lostJin: Double { (initialKg - currentKg) * 2 }
    /// 还差斤数（不为负）
    private var remainJin: Double { max(0, (currentKg - targetKg) * 2) }
    /// 每减 5 斤一个阶段
    private var stage: Int { lostJin > 0 ? Int(lostJin / 5) + 1 : 1 }
    private var stageLine: String {
        if lostJin >= 0 {
            return "第\(stage)阶段 · 已减\(fmtJin(lostJin))斤"
        }
        return "第\(stage)阶段 · 比初始重\(fmtJin(-lostJin))斤"
    }
    /// 到目标的进度 0…1
    private var targetProgress: Double {
        let total = initialKg - targetKg
        if total > 0.01 { return min(1, max(0, (initialKg - currentKg) / total)) }
        return currentKg <= targetKg ? 1 : 0
    }
    /// BMI → fatness：18.5→0，32→1 线性夹取
    private var fatness: Double {
        let heightM = store.profile.heightCm / 100
        guard heightM > 0.5 else { return 0.35 }
        let bmi = currentKg / (heightM * heightM)
        return min(1, max(0, (bmi - 18.5) / (32 - 18.5)))
    }

    /// 连续记录天数（meals 按天连续；今天还没记则从昨天起算，不断签）
    private var mealStreak: Int {
        let cal = Calendar.current
        let days = Set(store.meals.map { cal.startOfDay(for: $0.date) })
        var cursor = cal.startOfDay(for: Date())
        if !days.contains(cursor) {
            guard let yesterday = cal.date(byAdding: .day, value: -1, to: cursor) else { return 0 }
            cursor = yesterday
        }
        var streak = 0
        while days.contains(cursor) {
            streak += 1
            guard let prev = cal.date(byAdding: .day, value: -1, to: cursor) else { break }
            cursor = prev
        }
        return streak
    }

    private var todayTraining: (done: Int, total: Int, title: String) {
        guard store.plan.indices.contains(store.todayPlanIndex) else { return (0, 0, "") }
        let day = store.plan[store.todayPlanIndex]
        return (day.exercises.filter { store.isDone($0) }.count,
                day.exercises.count, day.title)
    }

    // MARK: 想法文案（结合真实数据轮换）

    private var currentThought: String {
        if let event = activeEvent { return event.thought }
        if scene == .typing {
            // 碎碎念池（65 句）：画图日常 / 久坐提醒 / 减脂自嘲 / 打气
            let mutter = [
                "这图还没画完…", "甲方爸爸又改需求了…", "这个柜子再挪两公分",
                "灯光再调亮一点点", "材质贴错了，重来", "渲染排队中，等等吧",
                "户型图越看越顺眼", "这个背景墙有点意思", "尺寸对上了，舒服",
                "保存一下，别白画", "快捷键又忘了…", "鼠标点得手都酸了",
                "这版效果图能交了", "再改最后一版，真的", "灵感来了，赶紧记下",
                "参考图翻到眼花", "配色纠结中…", "这个角度最出片",
                "腰酸了，起来动动", "眼睛好干，看看远处", "久坐一小时了，站起来！",
                "脖子转一转，咔咔响", "肩膀沉下去，别耸着", "起来倒杯水再画",
                "坐姿坐姿，挺直腰背", "远眺二十秒，护眼", "手腕甩一甩放松",
                "深呼吸，氧气跟上", "站起来伸个懒腰", "活动活动脚踝",
                "画完这张就去练背", "今天的训练别想逃", "蛋白还差一点，记着",
                "奶茶忍住，换美式", "肚子上的肉在抗议", "减脂期，嘴要管住",
                "一斤一斤往下掉", "裤腰松了就是胜利", "称重前先深呼吸",
                "今天步数还不够", "晚上散步半小时", "肌肉在悄悄生长",
                "汗水不会骗人", "自律使我自由", "管住嘴，迈开腿",
                "咖啡续命，灵感快来", "再坐一会儿就起来走走", "专注模式，勿扰",
                "键盘敲出火星子", "思路顺了，手速跟上", "这活儿干得漂亮",
                "慢慢来，比较快", "今天也要稳稳推进", "小目标先完成一个",
                "状态不错，继续保持", "累了就歇五分钟", "喝口水，润润嗓子",
                "窗外天气不错啊", "想想晚饭吃什么", "周末去哪儿走走呢",
                "新技能又学了一招", "这图发抖音能火吗", "粉丝又涨了，开心",
                "收工前检查一遍", "明天也要加油鸭",
            ]
            // 乘数与句数互质：跳着轮换，看起来随机且一轮内不重复
            let idx = ((thoughtIndex * 37 + 11) % mutter.count + mutter.count) % mutter.count
            return mutter[idx]
        }
        if scene == .sitting { return "沙发上刷刷手机，放松一下" }
        if scene == .lying { return "躺平充电，恢复也是训练" }
        if sportActive { return "运动模式开启，燃起来！" }
        let list = thoughts
        guard !list.isEmpty else { return "今天也要加油！" }
        return list[((thoughtIndex % list.count) + list.count) % list.count]
    }

    private var thoughts: [String] {
        var list: [String] = []
        // 已减 / 还差
        if lostJin >= 0.1 {
            list.append("已经减掉 \(fmtJin(lostJin)) 斤啦，继续冲！")
        } else if lostJin <= -0.1 {
            list.append("比初始重了 \(fmtJin(-lostJin)) 斤，没关系，重新出发")
        } else {
            list.append("新阶段开始，一斤一斤慢慢来")
        }
        if remainJin > 0.05 {
            list.append("离目标还差 \(fmtJin(remainJin)) 斤，我陪你")
            let toNextStage = 5 - (max(0, lostJin).truncatingRemainder(dividingBy: 5))
            list.append("再减 \(fmtJin(toNextStage)) 斤就进下一阶段")
        } else {
            list.append("目标达成！保持住就是胜利")
        }
        // 连续记录
        if mealStreak >= 2 {
            list.append("连续记录 \(mealStreak) 天了，习惯养成中")
        } else if mealStreak == 1 {
            list.append("今天记了饮食，明天继续保持")
        } else {
            list.append("记一餐吧，记录就是自律的开始")
        }
        // 今日训练
        let training = todayTraining
        if training.total > 0 {
            if training.done >= training.total {
                list.append("今日训练全完成，帅！")
            } else if training.done > 0 {
                list.append("训练完成 \(training.done)/\(training.total)，就差一点")
            } else {
                list.append("今天练「\(training.title)」，动起来")
            }
        } else {
            list.append("今天休息日，散散步也很好")
        }
        // 今日蛋白
        let totals = store.totals(on: Date())
        let proteinTarget = Double(store.profile.proteinTargetG)
        if totals.kcal == 0 {
            list.append("还没吃东西？记得补充蛋白质")
        } else if totals.protein >= proteinTarget {
            list.append("蛋白质达标 \(Int(totals.protein.rounded()))g，肌肉在长")
        } else {
            list.append("蛋白质还差 \(Int((proteinTarget - totals.protein).rounded()))g，来个鸡蛋？")
        }
        // 喝水
        if store.profile.waterGoalMl > 0 {
            if store.waterMlToday >= store.profile.waterGoalMl {
                list.append("今天水喝够了，皮肤都在发光")
            } else if store.waterMlToday > 0 {
                list.append("已喝水 \(store.waterMlToday)ml，再来一杯")
            }
        }
        // 纯激励
        list += [
            "慢就是快，坚持就是答案",
            "今天的汗水是明天的线条",
            "不用和别人比，比昨天好就行",
            "想放弃的时候，想想为什么开始",
            "每一餐的选择都在塑造我",
            "睡个好觉，恢复也是训练",
            "点点我，换个动作陪你",
        ]
        return list
    }

    // MARK: 轮换

    private func advance() {
        // 随机事件：约 1/4 概率触发，克制不刷屏；运动事件遵守门控
        let pool = allowedScenes
        withAnimation(.spring(response: 0.45, dampingFraction: 0.68)) {
            if Int.random(in: 0..<4) == 0 {
                let events = BuddyEvent.allCases.filter {
                    sportActive || !$0.preferredScene.isSport
                }
                if let event = events.randomElement() {
                    activeEvent = event
                    scene = event.preferredScene
                    eventBounce = false
                    thoughtIndex += 1
                }
            } else {
                activeEvent = nil
                var next = pool.randomElement() ?? .wave
                while next == scene && pool.count > 1 {
                    next = pool.randomElement() ?? .wave
                }
                scene = next
                thoughtIndex += 1
            }
        }
        if activeEvent != nil {
            withAnimation(.spring(response: 0.35, dampingFraction: 0.45).repeatCount(3, autoreverses: true)) {
                eventBounce = true
            }
        }
        cycleTick += 1
    }

    // MARK: 格式化

    /// kg → "150斤"（整数不带小数）
    private func jin(_ kg: Double) -> String { "\(fmtJin(kg * 2))斤" }
    private func fmtJin(_ value: Double) -> String {
        let rounded = (value * 10).rounded() / 10
        if rounded == rounded.rounded() { return String(Int(rounded)) }
        return String(format: "%.1f", rounded)
    }
}


/// 手绘云朵气泡形状：沿椭圆一圈起伏的贝塞尔，带一点手抖的不规则
struct HandDrawnCloud: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let bumps = 9
        let cx = rect.midX, cy = rect.midY
        let rx = rect.width / 2 - 3, ry = rect.height / 2 - 3
        func point(_ i: Int, scale: CGFloat) -> CGPoint {
            let a = Double(i) / Double(bumps) * 2 * .pi
            let wobble = 1 + 0.055 * sin(a * 3 + 1.3) + 0.035 * cos(a * 5)
            return CGPoint(x: cx + CGFloat(cos(a)) * rx * scale * CGFloat(wobble),
                           y: cy + CGFloat(sin(a)) * ry * scale * CGFloat(wobble))
        }
        path.move(to: point(0, scale: 1))
        for i in 1...bumps {
            let prev = point(i - 1, scale: 1)
            let cur = point(i, scale: 1)
            let mid = CGPoint(x: (prev.x + cur.x) / 2, y: (prev.y + cur.y) / 2)
            // 控制点向外拱，成云朵瓣
            let ctrl = CGPoint(x: cx + (mid.x - cx) * 1.16,
                               y: cy + (mid.y - cy) * 1.22)
            path.addQuadCurve(to: cur, control: ctrl)
        }
        path.closeSubpath()
        return path
    }
}

/// 斜向跑道：两条线示意马路，方向与 GO 下方手绘箭头一致（右上斜向）
struct BuddyRoad: View {
    /// 跑道倾角（度，负 = 右上斜），GO 箭头与跑出方向都对齐它
    static let angle: Double = -18
    var width: CGFloat = 330

    var body: some View {
        VStack(spacing: 15) {
            Capsule().fill(DS.Palette.ink.opacity(0.85))
                .frame(width: width, height: 3.5)
            Capsule().fill(DS.Palette.ink.opacity(0.5))
                .frame(width: width, height: 3.5)
        }
        .rotationEffect(.degrees(Self.angle))
        .offset(y: 92)
        .accessibilityHidden(true)
    }
}

/// 手绘箭头（GO 下方）：弯曲箭身 + 箭头，方向与跑道一致
struct HandDrawnArrow: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let w = rect.width, h = rect.height
        // 箭身：左下到右上的弯线
        path.move(to: CGPoint(x: w * 0.04, y: h * 0.86))
        path.addQuadCurve(to: CGPoint(x: w * 0.94, y: h * 0.30),
                          control: CGPoint(x: w * 0.52, y: h * 0.78))
        // 箭头两翼
        path.move(to: CGPoint(x: w * 0.94, y: h * 0.30))
        path.addLine(to: CGPoint(x: w * 0.66, y: h * 0.34))
        path.move(to: CGPoint(x: w * 0.94, y: h * 0.30))
        path.addLine(to: CGPoint(x: w * 0.88, y: h * 0.62))
        return path
    }
}

/// 夸张扁平大字 GO：手绘涂鸦粗黑字 + 运动小图标 + 手绘箭头，
/// 无按钮框、无阴影，直接排在界面上（今日热量卡正上方右侧）。
struct BigGoButton: View {
    var action: () -> Void
    @State private var pressed = false

    var body: some View {
        Button {
            withAnimation(.spring(response: 0.22, dampingFraction: 0.45)) {
                pressed = true
            }
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(150))
                withAnimation(.spring(response: 0.35, dampingFraction: 0.55)) {
                    pressed = false
                }
            }
            action()
        } label: {
            ZStack(alignment: .topLeading) {
                Text("GO")
                    .font(.custom("HannotateSC-W5", size: 104))
                    .foregroundStyle(DS.Palette.ink)
                    .rotationEffect(.degrees(-5))
                Image(systemName: "figure.run")
                    .font(.system(size: 30, weight: .black))
                    .foregroundStyle(DS.Palette.ink)
                    .rotationEffect(.degrees(-8))
                    .offset(x: -16, y: 2)
                HandDrawnArrow()
                    .stroke(DS.Palette.ink,
                            style: StrokeStyle(lineWidth: 7, lineCap: .round,
                                               lineJoin: .round))
                    .frame(width: 150, height: 44)
                    .offset(x: 6, y: 104)
            }
            .frame(width: 168, height: 152, alignment: .topLeading)
            .scaleEffect(pressed ? 1.12 : 1, anchor: .center)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("GO，进入训练")
    }
}

/// 训练界面里在跑的小人：跑步素材 + 斜向跑道 + 云朵气泡「跑起来！」
struct TrainingBuddyRunner: View {
    @AppStorage("ui.glassEnabled") private var glassEnabled: Bool = true
    @EnvironmentObject var store: AppStore

    private var fatness: Double {
        let heightM = store.profile.heightCm / 100
        guard heightM > 0.5 else { return 0.35 }
        let bmi = store.latestWeightKg / (heightM * heightM)
        return min(1, max(0, (bmi - 18.5) / (32 - 18.5)))
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            ZStack {
                BuddyRoad(width: 360)
                if let img = BuddyAssets.image(BuddyScene.running.assetKey) {
                    Image(uiImage: img)
                        .resizable().scaledToFit()
                        .frame(height: 168)
                        .blendMode(.multiply)
                        .scaleEffect(x: 1 + fatness * 0.26, y: 1, anchor: .bottom)
                        .offset(x: sin(t * 3.5) * 16, y: abs(sin(t * 7)) * -7)
                } else {
                    BuddyFigure(scene: .running, fatness: fatness,
                                gender: store.profile.gender, height: 168)
                }
                // 跑道中线虚线流动
                HStack(spacing: 16) {
                    ForEach(0..<6, id: \.self) { _ in
                        Capsule().fill(DS.Palette.ink.opacity(0.55))
                            .frame(width: 26, height: 3.5)
                    }
                }
                .offset(x: -CGFloat((t * 1.6).truncatingRemainder(dividingBy: 1)) * 42,
                        y: 92)
                .rotationEffect(.degrees(BuddyRoad.angle))
                // 云朵气泡
                Text("跑起来！")
                    .font(.custom("HannotateSC-W5", size: 17))
                    .foregroundStyle(DS.Palette.ink)
                    .padding(.horizontal, 20).padding(.vertical, 13)
                    .background {
                        HandDrawnCloud()
                            .fill(Color.white.opacity(glassEnabled ? 0.55 : 0.96))
                            .overlay(HandDrawnCloud().stroke(
                                DS.Palette.ink.opacity(0.82),
                                style: StrokeStyle(lineWidth: 1.9, lineCap: .round,
                                                   lineJoin: .round)))
                    }
                    .rotationEffect(.degrees(-1.1))
                    .offset(x: 74, y: -88)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 196)
        }
        .accessibilityLabel("小人在跑步，运动中")
    }
}

// MARK: - 预览

#Preview("小人场景") {
    ScrollView {
        VStack(spacing: 12) {
            ForEach(BuddyScene.allCases, id: \.self) { scene in
                VStack(spacing: 2) {
                    BuddyFigure(scene: scene, fatness: 0.55, gender: .male, height: 150)
                    Text(scene.label).font(.caption).foregroundStyle(.secondary)
                }
            }
            BuddyFigure(scene: .wave, fatness: 0.15, gender: .female, height: 170)
            BuddyFigure(scene: .cheer, fatness: 0.9, gender: .female, height: 170)
        }
        .padding()
    }
}

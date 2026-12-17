import SwiftUI
import ImageIO
import UIKit

// MARK: - 22 支小人动画（编号与定稿动作图 1–22 一一对应）
//
// 素材打包在 FitnessApp/Resources/anim/ 下，以 base64 文本进仓库
// （文件名沿用 01-jingdeng.mp4.b64，内容为透明底 GIF，约 3MB/22支）。
// 自带气泡已在素材里擦除，碎碎念只用云朵气泡一处，不再双气泡。

/// 天气强度三档（雨/雪/风共用）
enum BuddyIntensity: String, CaseIterable {
    case small, medium, large
    var label: String {
        switch self {
        case .small: return "小"
        case .medium: return "中"
        case .large: return "大"
        }
    }
}

enum BuddyAnim: Int, CaseIterable, Identifiable {
    case jingdeng = 1   // 静等
    case taitou = 2     // 抬头
    case zoulu = 3      // 正常走路
    case shengdun = 4   // 深蹲
    case xieqi = 5      // 歇气
    case heshui = 6     // 喝水
    case qing = 7       // 晴
    case duoyun = 8     // 多云
    case yu = 9         // 雨天撑伞（小/中/大共用一支，碎碎念分档）
    case xue = 10       // 雪天搓手哈气（同上）
    case feng = 11      // 大风（同上）
    case yewan = 12     // 夜晚
    case huishou = 13   // 挥手
    case kanshouji = 14 // 看手机
    case dazi = 15      // 打字
    case shafa = 16     // 沙发
    case shuijiao = 17  // 睡觉
    case qingzhu = 18   // 庆祝
    case paodao = 19    // 跑道加速（GO 跑出）
    case daiming = 20   // 待命热身（训练页）
    case peipao = 21    // 陪跑
    case zanting = 22   // 暂停叉腰

    var id: Int { rawValue }

    /// 素材文件基名（不含扩展名），与 Resources/anim/ 内文件名一致
    var fileBase: String {
        switch self {
        case .jingdeng: return "01-jingdeng"
        case .taitou: return "02-taitou"
        case .zoulu: return "03-zoulu"
        case .shengdun: return "04-shengdun"
        case .xieqi: return "05-xieqi"
        case .heshui: return "06-heshui"
        case .qing: return "07-qing"
        case .duoyun: return "08-duoyun"
        case .yu: return "09-yu"
        case .xue: return "10-xue"
        case .feng: return "11-feng"
        case .yewan: return "12-yewan"
        case .huishou: return "13-huishou"
        case .kanshouji: return "14-kanshouji"
        case .dazi: return "15-dazi"
        case .shafa: return "16-shafa"
        case .shuijiao: return "17-shuijiao"
        case .qingzhu: return "18-qingzhu"
        case .paodao: return "19-paodao"
        case .daiming: return "20-daiming"
        case .peipao: return "21-peipao"
        case .zanting: return "22-zanting"
        }
    }

    var label: String {
        switch self {
        case .jingdeng: return "静等"
        case .taitou: return "抬头"
        case .zoulu: return "走路"
        case .shengdun: return "深蹲"
        case .xieqi: return "歇气"
        case .heshui: return "喝水"
        case .qing: return "晴天"
        case .duoyun: return "多云"
        case .yu: return "雨天"
        case .xue: return "雪天"
        case .feng: return "大风"
        case .yewan: return "夜晚"
        case .huishou: return "挥手"
        case .kanshouji: return "看手机"
        case .dazi: return "打字"
        case .shafa: return "沙发"
        case .shuijiao: return "睡觉"
        case .qingzhu: return "庆祝"
        case .paodao: return "跑道加速"
        case .daiming: return "待命"
        case .peipao: return "陪跑"
        case .zanting: return "暂停"
        }
    }

    /// 日常轮播池：1–6、13–18（天气 7–12 由真实天气插入，19–22 为训练流程专用）
    static let dailyPool: [BuddyAnim] = [
        .jingdeng, .taitou, .zoulu, .shengdun, .xieqi, .heshui,
        .huishou, .kanshouji, .dazi, .shafa, .shuijiao, .qingzhu,
    ]

    var isWeather: Bool { (7...12).contains(rawValue) }
}

// MARK: - Bundle 资源查找（不依赖子目录是否被 Xcode 保留）

enum BuddyResources {
    /// 在 Bundle 里递归按文件名找资源：anim/ 子目录保留或被拍平到根目录都能命中。
    static func url(named fileName: String) -> URL? {
        // 先走标准 API（常见子目录都试一遍），命中最快
        let ns = fileName as NSString
        let base = ns.deletingPathExtension
        let ext = ns.pathExtension
        for sub in ["anim", "Resources/anim", "Resources", nil] as [String?] {
            if let url = Bundle.main.url(forResource: base, withExtension: ext,
                                         subdirectory: sub) {
                return url
            }
        }
        // 兜底：递归扫描整个 bundle（文件不多，扫描一次的代价可忽略）
        guard let root = Bundle.main.resourceURL,
              let enumerator = FileManager.default.enumerator(
                at: root, includingPropertiesForKeys: nil) else { return nil }
        for case let url as URL in enumerator where url.lastPathComponent == fileName {
            return url
        }
        return nil
    }
}

// MARK: - 视频文件解析 / base64 解码缓存

/// 负责把 BuddyAnim 解析成透明 GIF 数据（actor 后台解码，不卡主线程）。
actor BuddyVideoLoader {
    static let shared = BuddyVideoLoader()
    private var cache: [BuddyAnim: Data] = [:]

    /// 透明 GIF 数据：Resources/anim/<base>.mp4.b64 内实际为透明 GIF 的 base64
    /// （沿用旧文件名以覆盖旧视频素材，不增包体积；22 支共约 3MB）
    func data(for anim: BuddyAnim) -> Data? {
        if let cached = cache[anim] { return cached }
        guard let url = BuddyResources.url(named: "\(anim.fileBase).mp4.b64"),
              let text = try? String(contentsOf: url, encoding: .utf8),
              let data = Data(base64Encoded: text,
                              options: [.ignoreUnknownCharacters]),
              !data.isEmpty else { return nil }
        cache[anim] = data
        return data
    }

    nonisolated func prefetch(_ anims: [BuddyAnim]) {
        Task.detached(priority: .utility) {
            for anim in anims { _ = await BuddyVideoLoader.shared.data(for: anim) }
        }
    }
}

// MARK: - 透明 GIF 循环播放视图

struct BuddyVideoView: View {
    var anim: BuddyAnim
    var isPlaying: Bool = true
    var background: Color = Color(white: 0.96)

    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.colorScheme) private var scheme
    @State private var frames: [UIImage] = []
    @State private var duration: Double = 1
    @State private var loadFinished = false

    /// 播放降速：待机/睡觉最慢，日常动作放慢，跑步只略放慢，避免 10fps 素材显得急促。
    private var durationMultiplier: Double {
        switch anim {
        case .jingdeng, .yewan, .shuijiao: return 1.75
        case .paodao, .peipao: return 1.20
        case .daiming, .zanting: return 1.55
        default: return 1.45
        }
    }

    var body: some View {
        ZStack {
            if !frames.isEmpty {
                BuddyGifView(frames: frames, duration: duration,
                             isPlaying: isPlaying && scenePhase == .active)
            } else if loadFinished {
                VStack(spacing: 6) {
                    Image(systemName: "figure.walk")
                        .font(.system(size: 34, weight: .semibold))
                        .foregroundStyle(.secondary)
                    Text("小人动画素材未找到（\(anim.fileBase)）")
                        .font(.caption).foregroundStyle(.secondary)
                }
                .padding()
            }
        }
        .task(id: "\(anim.rawValue)-\(scheme == .dark)") {
            loadFinished = false
            frames = []
            if let data = await BuddyVideoLoader.shared.data(for: anim) {
                let decoded = Self.decode(data, invert: scheme == .dark)
                frames = decoded.frames
                duration = decoded.duration * durationMultiplier
            }
            loadFinished = true
        }
        .accessibilityHidden(true)
    }

    /// GIF 逐帧解码（保留 alpha 透明底）；夜间把黑线反为白线
    private static func decode(_ data: Data, invert: Bool)
        -> (frames: [UIImage], duration: Double) {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else {
            return ([], 1)
        }
        var frames: [UIImage] = []
        var total: Double = 0
        let ctx = CIContext()
        for i in 0..<CGImageSourceGetCount(source) {
            guard let cg = CGImageSourceCreateImageAtIndex(source, i, nil) else { continue }
            if invert,
               let f = CIFilter(name: "CIColorInvert",
                                parameters: [kCIInputImageKey: CIImage(cgImage: cg)]),
               let out = f.outputImage,
               let rendered = ctx.createCGImage(out, from: out.extent) {
                frames.append(UIImage(cgImage: rendered))
            } else {
                frames.append(UIImage(cgImage: cg))
            }
            if let props = CGImageSourceCopyPropertiesAtIndex(source, i, nil)
                as? [String: Any],
               let gif = props[kCGImagePropertyGIFDictionary as String]
                as? [String: Any],
               let delay = gif[kCGImagePropertyGIFUnclampedDelayTime as String]
                as? Double, delay > 0 {
                total += delay
            } else {
                total += 0.1
            }
        }
        return (frames, max(total, 0.1))
    }
}

/// 透明 GIF 循环播放（UIImageView animatedImages，alpha 直接透出页面底）
private struct BuddyGifView: UIViewRepresentable {
    var frames: [UIImage]
    var duration: Double
    var isPlaying: Bool

    func makeUIView(context: Context) -> UIImageView {
        let view = UIImageView()
        view.backgroundColor = .clear
        view.isOpaque = false
        view.contentMode = .scaleAspectFit
        view.isUserInteractionEnabled = false
        return view
    }

    func updateUIView(_ view: UIImageView, context: Context) {
        if view.animationImages?.count != frames.count
            || view.animationImages?.first !== frames.first {
            view.animationImages = frames
            view.image = frames.first
        }
        if abs(view.animationDuration - duration) > 0.001 {
            let wasAnimating = view.isAnimating
            view.animationDuration = duration
            view.animationRepeatCount = 0
            if wasAnimating { view.startAnimating() }
        }
        if isPlaying {
            if !view.isAnimating { view.startAnimating() }
        } else {
            view.stopAnimating()
        }
    }
}

// MARK: - 碎碎念词库（Resources/murmurs.json，共 725 句）
//
// 日常 13 类 × 40 + 天气：晴/多云/雨/雪各 40、风小/中/大各 15。
// 雨天/雪天各 40 句在代码里按强度拆三档（小 13 / 中 14 / 大 13）。
// 每类词池洗牌成一副牌，抽完才重洗，且重洗后第一句不与上一句相同——不重复刷屏。

@MainActor
final class MurmurDeck {
    static let shared = MurmurDeck()

    private let library: [String: [String]]
    private var decks: [String: [String]] = [:]
    private var lastDrawn: [String: String] = [:]

    private init() {
        if let url = BuddyResources.url(named: "murmurs.json"),
           let data = try? Data(contentsOf: url),
           let decoded = try? JSONDecoder().decode([String: [String]].self, from: data) {
            library = decoded
        } else {
            library = [:]
        }
    }

    /// 词库总句数（自检用，应为 725）
    var totalCount: Int { library.values.reduce(0) { $0 + $1.count } }

    /// 按当前动画（+天气强度）抽一句碎碎念
    func next(for anim: BuddyAnim, intensity: BuddyIntensity? = nil) -> String {
        let (key, pool) = pool(for: anim, intensity: intensity)
        guard !pool.isEmpty else { return "今天也要稳稳推进" }
        if decks[key]?.isEmpty ?? true {
            var shuffled = pool.shuffled()
            // 重洗后避免与上一句撞车
            if shuffled.count > 1, shuffled.first == lastDrawn[key] {
                shuffled.swapAt(0, shuffled.count - 1)
            }
            decks[key] = shuffled
        }
        let line = decks[key]!.removeLast()
        lastDrawn[key] = line
        return line
    }

    /// 动画 → 碎碎念词池（key 用于分开记牌堆）
    private func pool(for anim: BuddyAnim,
                      intensity: BuddyIntensity?) -> (String, [String]) {
        func lines(_ categories: [String]) -> [String] {
            categories.flatMap { library[$0] ?? [] }
        }
        switch anim {
        case .jingdeng:
            return ("jingdeng", lines(["静", "喜", "哀", "乐", "减脂日常"]))
        case .taitou:
            return ("taitou", lines(["抬头想吃的", "喜", "乐", "静"]))
        case .zoulu:
            return ("zoulu", lines(["喜", "乐", "减脂日常", "静"]))
        case .shengdun:
            return ("shengdun", lines(["运动中", "减脂日常"]))
        case .xieqi:
            return ("xieqi", lines(["运动中", "哀", "静"]))
        case .heshui:
            return ("heshui", lines(["喝水提醒"]))
        case .qing:
            return ("qing", lines(["晴天", "喜", "乐"]))
        case .duoyun:
            return ("duoyun", lines(["多云", "静"]))
        case .yu:
            let tier = intensity ?? .small
            return ("yu-\(tier.rawValue)", tierSlice(library["雨天"] ?? [], tier))
        case .xue:
            let tier = intensity ?? .small
            return ("xue-\(tier.rawValue)", tierSlice(library["雪天"] ?? [], tier))
        case .feng:
            let tier = intensity ?? .small
            let category: String
            switch tier {
            case .small: category = "小风"
            case .medium: category = "中风"
            case .large: category = "大风"
            }
            return ("feng-\(tier.rawValue)", lines([category]))
        case .yewan:
            return ("yewan", lines(["夜晚"]))
        case .huishou:
            return ("huishou", lines(["喜", "乐"]))
        case .kanshouji:
            return ("kanshouji", lines(["看手机"]))
        case .dazi:
            return ("dazi", lines(["打字工作"]))
        case .shafa:
            return ("shafa", lines(["沙发瘫"]))
        case .shuijiao:
            return ("shuijiao", lines(["夜晚", "静", "哀"]))
        case .qingzhu:
            return ("qingzhu", lines(["喜", "乐", "运动中"]))
        case .paodao:
            return ("paodao", lines(["运动中"]))
        case .daiming:
            return ("daiming", lines(["运动中", "减脂日常"]))
        case .peipao:
            return ("peipao", lines(["运动中"]))
        case .zanting:
            return ("zanting", lines(["运动中", "静"]))
        }
    }

    /// 40 句按强度拆三档：小 0..<13，中 13..<27，大 27..<40
    private func tierSlice(_ all: [String], _ tier: BuddyIntensity) -> [String] {
        guard !all.isEmpty else { return [] }
        let third = all.count / 3
        switch tier {
        case .small: return Array(all[0..<min(third, all.count)])
        case .medium:
            let lo = min(third, all.count)
            let hi = min(third * 2 + (all.count % 3 == 2 ? 1 : 0), all.count)
            return Array(all[lo..<max(lo, hi)])
        case .large:
            let lo = min(third * 2 + (all.count % 3 == 2 ? 1 : 0), all.count)
            return Array(all[lo..<all.count])
        }
    }
}



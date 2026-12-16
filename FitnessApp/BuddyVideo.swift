import SwiftUI
import AVFoundation
import UIKit

// MARK: - 22 支小人动画（编号与定稿动作图 1–22 一一对应）
//
// 素材打包在 FitnessApp/Resources/anim/ 下，实际以 base64 文本
// （01-jingdeng.mp4.b64 等）进仓库；若同名 .mp4 直接打包则优先用它。
// 加载顺序：Bundle 内同名 .mp4 → 同名 .mp4.b64 解码到 Caches/anim/ 后播放。
// poster 不单独打包：用视频首帧，首帧出来前是灰白底。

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

/// 负责把 BuddyAnim 解析成可播放的本地 mp4 URL：
/// 1) Bundle 里有同名 .mp4 直接用；
/// 2) 否则读同名 .mp4.b64，解码写入 Caches/anim/<同名>.mp4 后用，
///    之后命中缓存不再解码。全部在 actor 后台执行，不卡主线程。
actor BuddyVideoLoader {
    static let shared = BuddyVideoLoader()

    private var resolved: [BuddyAnim: URL] = [:]
    private var posters: [BuddyAnim: UIImage] = [:]

    func resolve(_ anim: BuddyAnim) -> URL? {
        if let cached = resolved[anim],
           FileManager.default.fileExists(atPath: cached.path) {
            return cached
        }
        // 1) 直接打包的 mp4
        if let bundled = BuddyResources.url(named: "\(anim.fileBase).mp4") {
            resolved[anim] = bundled
            return bundled
        }
        // 2) Caches 里已解码过
        let cacheURL = Self.cacheURL(for: anim)
        if let size = try? FileManager.default.attributesOfItem(atPath: cacheURL.path)[.size] as? Int,
           size > 0 {
            resolved[anim] = cacheURL
            return cacheURL
        }
        // 3) 读 .mp4.b64 解码写入 Caches
        guard let b64URL = BuddyResources.url(named: "\(anim.fileBase).mp4.b64"),
              let text = try? String(contentsOf: b64URL, encoding: .utf8),
              let data = Data(base64Encoded: text,
                              options: [.ignoreUnknownCharacters]),
              !data.isEmpty else {
            return nil
        }
        do {
            try FileManager.default.createDirectory(
                at: cacheURL.deletingLastPathComponent(),
                withIntermediateDirectories: true)
            try data.write(to: cacheURL, options: .atomic)
        } catch {
            return nil
        }
        resolved[anim] = cacheURL
        return cacheURL
    }

    /// 后台预解码（当前支 + 下一支），切换时零等待
    nonisolated func prefetch(_ anims: [BuddyAnim]) {
        Task.detached(priority: .utility) {
            for anim in anims { _ = await BuddyVideoLoader.shared.resolve(anim) }
        }
    }

    /// poster = 视频首帧（生成一次后内存缓存）
    func poster(for anim: BuddyAnim) async -> UIImage? {
        if let cached = posters[anim] { return cached }
        guard let url = resolve(anim) else { return nil }
        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 480, height: 900)
        guard let cg = try? await generator.image(at: CMTime(seconds: 0.5, preferredTimescale: 600)).image else { return nil }
        let image = UIImage(cgImage: cg)
        posters[anim] = image
        return image
    }

    private static func cacheURL(for anim: BuddyAnim) -> URL {
        let caches = FileManager.default.urls(for: .cachesDirectory,
                                              in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        return caches.appendingPathComponent("anim-v212", isDirectory: true)
            .appendingPathComponent("\(anim.fileBase).mp4")
    }
}

// MARK: - 循环播放视图（静音、cover 等效 resizeAspectFill）

struct BuddyVideoView: View {
    var anim: BuddyAnim
    var isPlaying: Bool = true
    /// 灰白底（夜间深灰由父级按 colorScheme 传入）
    var background: Color = Color(white: 0.96)

    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.colorScheme) private var scheme
    @State private var fileURL: URL?
    @State private var poster: UIImage?
    @State private var ready = false
    @State private var loadFinished = false

    var body: some View {
        ZStack {
            // 去框化：无底色，multiply/screen 混合融进页面纸纹
            if let poster {
                Image(uiImage: poster)
                    .resizable()
                    .scaledToFit()
                    .modifier(InvertIfDark(dark: scheme == .dark))
                    .opacity(ready ? 0 : 1)
            }
            if let fileURL {
                BuddyPlayerLayerView(url: fileURL,
                                     isPlaying: isPlaying && scenePhase == .active,
                                     inverted: scheme == .dark) {
                    withAnimation(.easeOut(duration: 0.25)) { ready = true }
                }
                .opacity(1) // 不等 ready：模板 item 状态永不就绪会让视频层永远透明
            }
            if loadFinished && fileURL == nil {
                // 素材缺失兜底：灰白底 + 小字，不黑屏不崩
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
        .blendMode(scheme == .dark ? .screen : .multiply)
        .mask(FeatherMask())
        .task(id: anim) {
            ready = false
            loadFinished = false
            fileURL = nil
            poster = await BuddyVideoLoader.shared.poster(for: anim)
            fileURL = await BuddyVideoLoader.shared.resolve(anim)
            loadFinished = true
        }
        .accessibilityHidden(true)
    }
}

/// 夜间把浅底小人素材反色为深底白线
private struct InvertIfDark: ViewModifier {
    var dark: Bool
    func body(content: Content) -> some View {
        if dark { content.colorInvert() } else { content }
    }
}

/// AVPlayerLayer 载体：AVQueuePlayer + AVPlayerLooper 无缝循环，静音
private struct BuddyPlayerLayerView: UIViewRepresentable {
    var url: URL
    var isPlaying: Bool
    var inverted: Bool = false
    var onReady: () -> Void

    final class PlayerUIView: UIView {
        override static var layerClass: AnyClass { AVPlayerLayer.self }
        var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
    }

    final class Coordinator {
        var player: AVQueuePlayer?
        var looper: AVPlayerLooper?
        var currentURL: URL?
        var statusObservation: NSKeyValueObservation?

        func load(url: URL, into view: PlayerUIView, onReady: @escaping () -> Void) {
            guard currentURL != url else { return }
            currentURL = url
            statusObservation?.invalidate()
            let item = AVPlayerItem(url: url)
            let queue = AVQueuePlayer()
            queue.isMuted = true
            queue.volume = 0
            queue.actionAtItemEnd = .advance
            queue.preventsDisplaySleepDuringVideoPlayback = false
            looper = AVPlayerLooper(player: queue, templateItem: item)
            player = queue
            view.playerLayer.player = queue
            view.playerLayer.videoGravity = .resizeAspect // 全身完整小尺寸，不裁头脚
            // 观察队列当前 item（Looper 复制件），模板 item 本身永不进播放器
            statusObservation = queue.observe(\.currentItem?.status, options: [.new]) { player, _ in
                if player.currentItem?.status == .readyToPlay {
                    DispatchQueue.main.async { onReady() }
                }
            }
            DispatchQueue.main.async { onReady() }
        }

        func setPlaying(_ playing: Bool) {
            if playing { player?.play() } else { player?.pause() }
        }

        func teardown() {
            statusObservation?.invalidate()
            looper?.disableLooping()
            player?.pause()
            player = nil
            looper = nil
            currentURL = nil
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> PlayerUIView {
        let view = PlayerUIView()
        view.backgroundColor = .clear
        view.isUserInteractionEnabled = false
        return view
    }

    func updateUIView(_ view: PlayerUIView, context: Context) {
        view.playerLayer.filters = inverted
            ? [CIFilter(name: "CIColorInvert")].compactMap { $0 } : nil
        context.coordinator.load(url: url, into: view, onReady: onReady)
        context.coordinator.setPlaying(isPlaying)
    }

    static func dismantleUIView(_ view: PlayerUIView, coordinator: Coordinator) {
        coordinator.teardown()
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


/// 四边羽化遮罩：视频边缘渐隐到页面背景，无框感
struct FeatherMask: View {
    var body: some View {
        LinearGradient(stops: [.init(color: .clear, location: 0),
                               .init(color: .black, location: 0.10),
                               .init(color: .black, location: 0.90),
                               .init(color: .clear, location: 1)],
                       startPoint: .leading, endPoint: .trailing)
        .mask(
            LinearGradient(stops: [.init(color: .clear, location: 0),
                                   .init(color: .black, location: 0.08),
                                   .init(color: .black, location: 0.92),
                                   .init(color: .clear, location: 1)],
                           startPoint: .top, endPoint: .bottom)
        )
    }
}

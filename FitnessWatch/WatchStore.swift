import Foundation
import WatchConnectivity
#if os(watchOS)
import WatchKit
#endif


/// 震动反馈（仅 watchOS 有 WatchKit；被 iOS SDK 误编时静默跳过，防 CI -sdk 强制问题）
func watchHaptic(_ type: String) {
    #if os(watchOS)
    let map: [String: WKHapticType] = ["notification": .notification, "start": .start, "stop": .stop, "click": .click, "success": .success]
    if let t = map[type] { WKInterfaceDevice.current().play(t) }
    #endif
}

/// 手表端状态 + 同步。无配对/手机不可达时完全本地可用：
/// 喝水、体重、计时都在本机记，指令排队（transferUserInfo）等手机可达时送达；
/// 今日摘要显示上次同步缓存（UserDefaults），没有缓存时显示占位与本地数据。
///
/// 字典 key 与手机端 `FitnessApp/WatchSync.swift` 及 FitnessAppApp 里的摘要组装保持一致，
/// 改一处要改两处。
enum WatchKeys {
    // 今日摘要（手机 → 手表，applicationContext）
    static let date = "date"                 // yyyy-MM-dd
    static let kcalTarget = "kcalTarget"
    static let kcalEaten = "kcalEaten"
    static let proteinTarget = "proteinTarget"
    static let proteinEaten = "proteinEaten" // Double, g
    static let waterMl = "waterMl"
    static let waterGoalMl = "waterGoalMl"
    static let weightKg = "weightKg"
    static let initialKg = "initialKg"
    static let targetKg = "targetKg"
    static let useJin = "useJin"
    static let updatedAt = "updatedAt"       // TimeInterval
    // 指令（手表 → 手机）
    static let cmd = "cmd"
    static let ml = "ml"
    static let kg = "kg"
    static let action = "action"
}

/// 训练计时阶段（手表本地计时，与手机训练计时器相互独立；
/// 指令只同步给手机切换运动模式小人，不驱动手机的组间计时）
enum WatchTimerPhase: String {
    case idle, running, paused, resting
}

@MainActor
final class WatchStore: NSObject, ObservableObject {

    // MARK: 今日摘要（来自手机，无同步时为默认值 + 本地数据）

    @Published var hasSummary = false
    @Published var summaryIsToday = false
    @Published var kcalTarget = 0
    @Published var kcalEaten = 0
    @Published var proteinTarget = 0
    @Published var proteinEaten: Double = 0
    @Published var waterGoalMl = 2000
    @Published var weightKg: Double = 0
    @Published var initialKg: Double = 0
    @Published var targetKg: Double = 0
    @Published var useJin = true

    /// 今日喝水（本地即时更新；手机摘要更新且不早于本地最后一次记水时以手机为准）
    @Published var waterMlToday = 0
    /// 记体重输入值（kg，表冠/步进调整，保存后同步手机）
    @Published var weightInputKg: Double = 70
    @Published var phoneReachable = false
    @Published var lastActionText = ""

    var kcalRemaining: Int { kcalTarget - kcalEaten }
    var proteinRatio: Double {
        proteinTarget > 0 ? min(1, proteinEaten / Double(proteinTarget)) : 0
    }
    var kcalRatio: Double {
        kcalTarget > 0 ? min(1, Double(kcalEaten) / Double(kcalTarget)) : 0
    }
    /// 已减斤数（与手机小人同口径：初始 - 当前）
    var lostJin: Double { (initialKg - weightKg) * 2 }
    /// 每减 5 斤一个阶段（与手机 AvatarBuddyView 同口径）
    var stage: Int { lostJin > 0 ? Int(lostJin / 5) + 1 : 1 }
    /// 4 档体型阶段序号 0…3（按到目标进度，与手机阶段条同口径）
    var stageIndex: Int {
        let total = initialKg - targetKg
        let progress: Double
        if total > 0.01 {
            progress = min(1, max(0, (initialKg - weightKg) / total))
        } else {
            progress = (targetKg > 0 && weightKg <= targetKg) ? 1 : 0
        }
        return min(3, max(0, Int(progress * 4)))
    }
    var stageName: String { ["圆肚子", "微胖", "正常", "清瘦"][stageIndex] }
    var remainJin: Double { max(0, (weightKg - targetKg) * 2) }

    func displayWeight(_ kg: Double) -> String {
        useJin ? String(format: "%.1f斤", kg * 2) : String(format: "%.1fkg", kg)
    }
    /// 表冠/步进的单步（斤制 0.1斤 = 0.05kg，kg 制 0.1kg）
    var weightStepKg: Double { useJin ? 0.05 : 0.1 }

    // MARK: 训练计时（本地）

    @Published var timerPhase: WatchTimerPhase = .idle
    /// 已累计训练秒数（不含当前进行中的一段）
    private var accumulatedSec: TimeInterval = 0
    /// 当前 running/resting 段的开始时刻
    private var segmentStart: Date?
    /// 休息总时长（秒），默认 60，可在休息页切换 30/60/90
    @Published var restTotalSec: Int = 60
    private var restEndNotified = false

    /// 当前显示的训练已用秒数
    func elapsedSec(now: Date = Date()) -> Int {
        var total = accumulatedSec
        if timerPhase == .running, let start = segmentStart {
            total += now.timeIntervalSince(start)
        }
        return max(0, Int(total))
    }
    /// 休息剩余秒数（resting 时有效）
    func restRemainingSec(now: Date = Date()) -> Int {
        guard timerPhase == .resting, let start = segmentStart else { return restTotalSec }
        return max(0, restTotalSec - Int(now.timeIntervalSince(start)))
    }
    /// 界面每秒调用：休息到点震动并自动回到训练计时
    func tick(now: Date = Date()) {
        guard timerPhase == .resting, restRemainingSec(now: now) <= 0, !restEndNotified else { return }
        restEndNotified = true
        watchHaptic("notification")
        timerPhase = .running
        segmentStart = now
        sendTimerCommand("start")
    }

    func startTimer() {
        timerPhase = .running
        segmentStart = Date()
        watchHaptic("start")
        sendTimerCommand("start")
    }
    func pauseTimer() {
        if timerPhase == .running, let start = segmentStart {
            accumulatedSec += Date().timeIntervalSince(start)
        }
        timerPhase = .paused
        segmentStart = nil
        watchHaptic("stop")
        sendTimerCommand("pause")
    }
    func startRest(seconds: Int) {
        if timerPhase == .running, let start = segmentStart {
            accumulatedSec += Date().timeIntervalSince(start)
        }
        restTotalSec = seconds
        restEndNotified = false
        timerPhase = .resting
        segmentStart = Date()
        watchHaptic("click")
        sendTimerCommand("rest")
    }
    func resetTimer() {
        timerPhase = .idle
        accumulatedSec = 0
        segmentStart = nil
        sendTimerCommand("reset")
    }

    // MARK: 本地持久化

    private let defaults = UserDefaults.standard
    private var lastLocalWaterAt: TimeInterval = 0

    override init() {
        super.init()
        loadLocal()
        startSession()
    }

    private func loadLocal() {
        // 喝水：只认今天的
        if defaults.string(forKey: "watch.waterDate") == Self.todayString() {
            waterMlToday = defaults.integer(forKey: "watch.waterMl")
            lastLocalWaterAt = defaults.double(forKey: "watch.waterAt")
        }
        // 上次摘要缓存（离线也能看）
        if let data = defaults.data(forKey: "watch.summaryCache"),
           let dict = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            applySummary(dict, fromCache: true)
        }
        if weightKg > 0 {
            weightInputKg = weightKg
        } else if defaults.double(forKey: "watch.weightKg") > 0 {
            weightKg = defaults.double(forKey: "watch.weightKg")
            weightInputKg = weightKg
        }
    }

    private func saveWaterLocal() {
        defaults.set(waterMlToday, forKey: "watch.waterMl")
        defaults.set(Self.todayString(), forKey: "watch.waterDate")
        defaults.set(lastLocalWaterAt, forKey: "watch.waterAt")
    }

    static func todayString(_ date: Date = Date()) -> String {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: date)
    }

    // MARK: 用户动作

    func addWater250() {
        waterMlToday += 250
        lastLocalWaterAt = Date().timeIntervalSince1970
        saveWaterLocal()
        watchHaptic("click")
        lastActionText = phoneReachable ? "已记水 +250ml" : "已记水 +250ml（待同步）"
        sendCommand([WatchKeys.cmd: "water", WatchKeys.ml: 250])
    }

    func saveWeight() {
        let kg = (weightInputKg * 100).rounded() / 100
        guard kg > 20, kg < 400 else { return }
        weightKg = kg
        if initialKg <= 0 { initialKg = kg }
        defaults.set(kg, forKey: "watch.weightKg")
        watchHaptic("success")
        lastActionText = phoneReachable
            ? "体重 \(displayWeight(kg)) 已同步"
            : "体重 \(displayWeight(kg)) 已记（待同步）"
        sendCommand([WatchKeys.cmd: "weight", WatchKeys.kg: kg])
    }

    private func sendTimerCommand(_ action: String) {
        sendCommand([WatchKeys.cmd: "timer", WatchKeys.action: action])
    }

    /// 可达走即时消息，不可达走排队（记水/记体重不丢；计时指令排队送达时
    /// 手机只切换运动模式，无副作用）。完全无配对时 transferUserInfo 也只是
    /// 本机排队，不影响本地使用。
    private func sendCommand(_ command: [String: Any]) {
        guard WCSession.isSupported() else { return }
        let session = WCSession.default
        guard session.activationState == .activated else {
            session.transferUserInfo(command)
            return
        }
        if session.isReachable {
            session.sendMessage(command, replyHandler: nil) { _ in
                session.transferUserInfo(command)
            }
        } else {
            session.transferUserInfo(command)
        }
    }

    // MARK: 摘要接收

    fileprivate func applySummary(_ dict: [String: Any], fromCache: Bool = false) {
        guard dict[WatchKeys.kcalTarget] != nil else { return }
        hasSummary = true
        summaryIsToday = (dict[WatchKeys.date] as? String) == Self.todayString()
        kcalTarget = (dict[WatchKeys.kcalTarget] as? NSNumber)?.intValue ?? kcalTarget
        kcalEaten = (dict[WatchKeys.kcalEaten] as? NSNumber)?.intValue ?? kcalEaten
        proteinTarget = (dict[WatchKeys.proteinTarget] as? NSNumber)?.intValue ?? proteinTarget
        proteinEaten = (dict[WatchKeys.proteinEaten] as? NSNumber)?.doubleValue ?? proteinEaten
        waterGoalMl = (dict[WatchKeys.waterGoalMl] as? NSNumber)?.intValue ?? waterGoalMl
        if let w = (dict[WatchKeys.weightKg] as? NSNumber)?.doubleValue, w > 0 {
            weightKg = w
            weightInputKg = w
        }
        if let v = (dict[WatchKeys.initialKg] as? NSNumber)?.doubleValue, v > 0 { initialKg = v }
        if let v = (dict[WatchKeys.targetKg] as? NSNumber)?.doubleValue, v > 0 { targetKg = v }
        if let v = dict[WatchKeys.useJin] as? Bool { useJin = v }
        // 喝水以手机为准，但手机摘要若早于手表本地最后一次记水
        // （指令还在排队），保留本地值，避免刚记的水被旧摘要冲掉。
        let summaryAt = (dict[WatchKeys.updatedAt] as? NSNumber)?.doubleValue ?? 0
        if summaryIsToday, let w = (dict[WatchKeys.waterMl] as? NSNumber)?.intValue,
           summaryAt >= lastLocalWaterAt {
            waterMlToday = w
            saveWaterLocal()
        }
        if !fromCache, let data = try? JSONSerialization.data(withJSONObject: dict) {
            defaults.set(data, forKey: "watch.summaryCache")
        }
    }

    private func startSession() {
        guard WCSession.isSupported() else { return }
        let session = WCSession.default
        session.delegate = self
        session.activate()
        // 冷启动先读系统里已存的最新摘要（手机之前推的）
        applySummary(session.receivedApplicationContext)
    }

    fileprivate func refreshReachability() {
        phoneReachable = WCSession.isSupported() && WCSession.default.isReachable
    }
}

// MARK: - WCSessionDelegate（回调在后台队列，统一跳回主线程）

extension WatchStore: WCSessionDelegate {

    nonisolated func session(_ session: WCSession,
                             activationDidCompleteWith activationState: WCSessionActivationState,
                             error: Error?) {
        let context = session.receivedApplicationContext
        Task { @MainActor in
            self.refreshReachability()
            self.applySummary(context)
        }
    }

    nonisolated func session(_ session: WCSession,
                             didReceiveApplicationContext applicationContext: [String: Any]) {
        Task { @MainActor in self.applySummary(applicationContext) }
    }

    nonisolated func sessionReachabilityDidChange(_ session: WCSession) {
        Task { @MainActor in self.refreshReachability() }
    }
}

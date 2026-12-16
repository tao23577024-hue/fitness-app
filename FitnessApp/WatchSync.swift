import Foundation
import WatchConnectivity

/// 手机 ↔ Apple Watch 同步（WatchConnectivity）。
///
/// 设计：本文件不直接依赖 AppStore，全部通过闭包注入（在 FitnessAppApp 里接线），
/// 避免与 AppStore 的并行改动互相踩踏。
///
/// - 手机 → 手表：`updateApplicationContext` 推送「今日摘要」字典
///   （剩余热量 / 蛋白进度 / 喝水 / 体重与小人阶段），手表离线时系统只保留最新一份，
///   手表打开即读到，不需要手机 App 在前台。
/// - 手表 → 手机：指令字典 `["cmd": ...]`，手表可达时走 `sendMessage`（即时），
///   不可达时走 `transferUserInfo`（系统排队，手机 App 下次激活时送达）。
///   指令：`water`（ml 增量）/ `weight`（kg）/ `timer`（start·pause·rest·reset）。
///   timer 指令另经 `WatchTimerSignal` 广播（NotificationCenter + UserDefaults
///   待消费信号），TrainingView 据此自动打开计时器、WorkoutTimerView 执行对应
///   开始/暂停/休息/结束；排队超过 3 分钟才送达的 timer 指令视为陈旧丢弃，
///   避免几小时后突然自动开练（记水/记体重不受影响，照常落账）。
/// - 手机 → 手表计时状态：WorkoutTimerView 每次开始/阶段切换/暂停/结束调用
///   `sendPhoneTimer`，即时消息 + 合并进 applicationContext（与今日摘要同一份，
///   手表冷启动也能对齐）；手表幂等应用且不回发指令，无回声循环。
///
/// 说明：未采用 HealthKit mirrored workout session（HKWorkoutSession 镜像）——
/// 那需要手表 target 增加 HealthKit entitlement 与用量说明，自签证书的
/// provisioning profile 往往不含该能力，容易导致手表 App 装不上；WCSession
/// 路径无任何 entitlement 要求，与现有自签方式完全兼容，故优先此路径。
///
/// 字典 key 与手表端 `FitnessWatch/WatchStore.swift` 的 `WatchKeys` 保持一致，改一处要改两处。
@MainActor
final class WatchSync: NSObject, ObservableObject {

    // MARK: 闭包注入（FitnessAppApp 接线到 AppStore）

    /// 生成今日摘要字典；返回 nil 表示暂不推送
    var summaryProvider: (() -> [String: Any])?
    /// 手表记水：增量 ml（正数）
    var onWater: ((Int) -> Void)?
    /// 手表记体重：kg
    var onWeight: ((Double) -> Void)?
    /// 手表训练计时指令：start / pause / rest / reset
    var onTimerCommand: ((String) -> Void)?

    /// 是否已配对手表且手表装了本 App（仅供调试/后续设置页展示）
    @Published private(set) var watchAppInstalled = false

    private var started = false

    /// 最近一份已合并的 applicationContext（摘要 + 计时），供计时状态单独更新时合并
    fileprivate static var lastSummaryContext: [String: Any] = [:]
    /// 手机当前计时状态字典（键与手表 WatchKeys.phoneTimer* 一致）
    fileprivate static var phoneTimerContext: [String: Any]?
    fileprivate static var phoneTimerSeq = 0

    /// 启动 WCSession（App 启动时调用一次即可，重复调用无副作用）
    func start() {
        guard !started, WCSession.isSupported() else { return }
        started = true
        let session = WCSession.default
        session.delegate = self
        session.activate()
    }

    /// 推送最新今日摘要到手表。未激活 / 未配对 / 手表没装 App 时静默跳过，
    /// 等激活完成或手表状态变化时会自动再推（见 delegate 回调）。
    func pushSummary() {
        guard WCSession.isSupported() else { return }
        let session = WCSession.default
        watchAppInstalled = session.isPaired && session.isWatchAppInstalled
        guard session.activationState == .activated,
              session.isPaired, session.isWatchAppInstalled,
              let summary = summaryProvider?(), !summary.isEmpty else { return }
        // 今日摘要与手机计时状态共用同一份 applicationContext，合并后推送，
        // 避免摘要推送把计时状态冲掉（手表冷启动靠它对齐训练状态）
        var merged = summary
        if let timer = Self.phoneTimerContext {
            merged.merge(timer) { _, new in new }
        }
        Self.lastSummaryContext = merged
        do {
            try session.updateApplicationContext(merged)
        } catch {
            // applicationContext 只保留最新一份，失败多为会话未就绪；
            // 下次数据变化或会话状态变化时会再推，不打扰用户。
        }
    }

    /// 处理手表指令（sendMessage 与 transferUserInfo 共用）
    fileprivate func handle(command: [String: Any]) {
        switch command["cmd"] as? String {
        case "water":
            if let ml = (command["ml"] as? NSNumber)?.intValue, ml > 0 {
                onWater?(ml)
            }
        case "weight":
            if let kg = (command["kg"] as? NSNumber)?.doubleValue, kg > 20, kg < 400 {
                onWeight?(kg)
            }
        case "timer":
            guard let action = command["action"] as? String,
                  ["start", "pause", "rest", "reset"].contains(action),
                  (command["origin"] as? String) != "phone" else { break }
            // transferUserInfo 排队送达的旧指令不执行：手表几小时前点的开始，
            // 手机现在才收到时自动开练只会吓人。旧版手表不带 sentAt，按新鲜处理。
            let sentAt = (command["sentAt"] as? NSNumber)?.doubleValue ?? 0
            if sentAt > 0, Date().timeIntervalSince1970 - sentAt > 180 { break }
            WatchTimerSignal.record(action: action)
            onTimerCommand?(action)
        default:
            break
        }
        // 指令改变了手机数据（喝水/体重），立刻把新摘要推回手表对齐显示
        pushSummary()
    }
}

// MARK: - WCSessionDelegate（回调在后台队列，统一跳回主线程）

extension WatchSync: WCSessionDelegate {

    nonisolated func session(_ session: WCSession,
                             activationDidCompleteWith activationState: WCSessionActivationState,
                             error: Error?) {
        Task { @MainActor in self.pushSummary() }
    }

    /// iOS 端必须实现：会话失效后重新激活，才能切换到新手表
    nonisolated func sessionDidBecomeInactive(_ session: WCSession) {}

    nonisolated func sessionDidDeactivate(_ session: WCSession) {
        session.activate()
    }

    /// 配对/安装状态变化（如刚在手表上装好 App）时补推一份摘要
    nonisolated func sessionWatchStateDidChange(_ session: WCSession) {
        Task { @MainActor in self.pushSummary() }
    }

    /// 手表即时消息（手机 App 在前台/后台可达时）
    nonisolated func session(_ session: WCSession,
                             didReceiveMessage message: [String: Any],
                             replyHandler: @escaping ([String: Any]) -> Void) {
        Task { @MainActor in
            self.handle(command: message)
            replyHandler(["ok": true])
        }
    }

    /// 手表排队指令（手机当时不可达，系统稍后送达；记水/记体重不丢）
    nonisolated func session(_ session: WCSession,
                             didReceiveUserInfo userInfo: [String: Any] = [:]) {
        Task { @MainActor in self.handle(command: userInfo) }
    }
}

// MARK: - 手表计时指令信号（WatchSync → TrainingView / WorkoutTimerView）

extension Notification.Name {
    /// 手表 timer 指令到达；userInfo: action(String) / seq(Int)
    static let fitnessRemoteTimerCommand =
        Notification.Name("fitness.remoteTimerCommand")
}

/// 手表计时指令的待消费信号：NotificationCenter 负责即时广播，
/// UserDefaults 留一份最新指令，覆盖「指令先于视图出现到达」
/// （如 WatchConnectivity 后台唤醒 App）时 TrainingView onAppear 补消费。
/// seq 单调递增，消费方各自记已处理 seq 去重。
enum WatchTimerSignal {
    private static let actionKey = "watchTimer.pendingAction"
    private static let seqKey = "watchTimer.pendingSeq"
    private static let atKey = "watchTimer.pendingAt"
    private static let consumedKey = "watchTimer.consumedSeq"

    static func record(action: String) {
        let defaults = UserDefaults.standard
        let seq = defaults.integer(forKey: seqKey) + 1
        defaults.set(action, forKey: actionKey)
        defaults.set(seq, forKey: seqKey)
        defaults.set(Date().timeIntervalSince1970, forKey: atKey)
        NotificationCenter.default.post(
            name: .fitnessRemoteTimerCommand, object: nil,
            userInfo: ["action": action, "seq": seq])
    }

    /// 尚未被消费、且在 3 分钟内的最新指令（过期视为陈旧，不自动开练）
    static func pending() -> (action: String, seq: Int)? {
        let defaults = UserDefaults.standard
        let seq = defaults.integer(forKey: seqKey)
        guard seq > defaults.integer(forKey: consumedKey),
              let action = defaults.string(forKey: actionKey),
              Date().timeIntervalSince1970 - defaults.double(forKey: atKey) <= 180
        else { return nil }
        return (action, seq)
    }

    static func markConsumed(seq: Int) {
        let defaults = UserDefaults.standard
        if seq > defaults.integer(forKey: consumedKey) {
            defaults.set(seq, forKey: consumedKey)
        }
    }
}

// MARK: - 手机 → 手表计时状态

extension WatchSync {

    /// 手机训练状态变化时同步给手表：start / rest / pause / reset。
    /// 可达时 sendMessage 即时送达；同时合并进 applicationContext，
    /// 手表 App 冷启动 / 重新打开时读最新状态对齐。未配对/未装手表 App 时静默跳过。
    /// 静态方法：WorkoutTimerView 不持有 WatchSync 实例（由 App 持有接线），
    /// 发送不依赖实例状态，会话 delegate 仍由实例负责。
    static func sendPhoneTimer(action: String, phaseTitle: String,
                               setText: String, elapsedSec: Int,
                               endDate: Date?) {
        phoneTimerSeq += 1
        let state: [String: Any] = [
            "phoneTimerAction": action,
            "phoneTimerTitle": phaseTitle,
            "phoneTimerSet": setText,
            "phoneTimerElapsed": elapsedSec,
            "phoneTimerEnd": endDate?.timeIntervalSince1970 ?? 0,
            "phoneTimerSeq": phoneTimerSeq,
            "phoneTimerSentAt": Date().timeIntervalSince1970
        ]
        phoneTimerContext = state
        guard WCSession.isSupported() else { return }
        let session = WCSession.default
        guard session.activationState == .activated,
              session.isPaired, session.isWatchAppInstalled else { return }
        if session.isReachable {
            var message = state
            message["cmd"] = "phoneTimer"
            session.sendMessage(message, replyHandler: nil, errorHandler: nil)
        }
        // 摘要还没推过时不单独占 applicationContext，避免手表冷启动丢今日摘要；
        // 下一次 pushSummary 会把计时状态一并合并推送。
        if !lastSummaryContext.isEmpty {
            var merged = lastSummaryContext
            merged.merge(state) { _, new in new }
            lastSummaryContext = merged
            try? session.updateApplicationContext(merged)
        }
    }
}

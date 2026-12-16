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
        do {
            try session.updateApplicationContext(summary)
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
            if let action = command["action"] as? String {
                onTimerCommand?(action)
            }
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

import Foundation
import Security
import UIKit

// MARK: - AI 估算结果（先确认、再入账，借鉴 fud-ai 的 confirm-before-save 思路）

struct MealEstimate: Equatable {
    var name: String
    var kcal: Int
    var proteinG: Double
    var carbsG: Double
    var fatG: Double
    var note: String = ""
    var isLocalEstimate: Bool = false
}

enum AIError: LocalizedError {
    case badURL, badResponse(String), http(Int, String), parseFailed, noConfig
    var errorDescription: String? {
        switch self {
        case .badURL: return "接口地址无效，请检查后重试（示例：http://192.168.1.10:7863/v1）"
        case .badResponse(let s): return "接口返回异常：\(s)"
        case .http(let code, let body): return "接口请求失败（HTTP \(code)）：\(Self.serverMessage(body))"
        case .parseFailed: return "没能解析 AI 返回的营养数据，请换个说法或手动填写"
        case .noConfig: return "尚未配置 AI 接口，已改用本地规则估算"
        }
    }
}

extension AIError {
    /// 从服务端返回体里提取具体原因（智谱/硅基/百炼/OpenAI 格式都兼容），
    /// 让用户看到真实报错（如模型不存在、图片过大、限流），而不是笼统的请求失败
    static func serverMessage(_ body: String) -> String {
        if let data = body.data(using: .utf8),
           let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            if let err = obj["error"] as? [String: Any] {
                let msg = (err["message"] as? String) ?? ""
                let code = (err["code"] as? String) ?? (err["code"] as? Int).map(String.init) ?? ""
                if !msg.isEmpty { return code.isEmpty ? msg : "[\(code)] \(msg)" }
            }
            if let msg = obj["message"] as? String, !msg.isEmpty {
                let code = (obj["code"] as? String) ?? (obj["code"] as? Int).map(String.init) ?? ""
                return code.isEmpty ? msg : "[\(code)] \(msg)"
            }
        }
        let trimmed = body.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "服务端无返回内容" : String(trimmed.prefix(400))
    }
}

// MARK: - Keychain（API Key 只存本机钥匙串，不进 UserDefaults / 源码）

enum KeychainStore {
    private static let service = "com.fitness.app.ai"
    private static let account = "apiKey"

    static func save(_ value: String) {
        let data = Data(value.utf8)
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                    kSecAttrService as String: service,
                                    kSecAttrAccount as String: account]
        SecItemDelete(query as CFDictionary)
        guard !value.isEmpty else { return }
        var add = query
        add[kSecValueData as String] = data
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        SecItemAdd(add as CFDictionary, nil)
    }

    static func load() -> String {
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                    kSecAttrService as String: service,
                                    kSecAttrAccount as String: account,
                                    kSecReturnData as String: true,
                                    kSecMatchLimit as String: kSecMatchLimitOne]
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data else { return "" }
        return String(decoding: data, as: UTF8.self)
    }
}

// MARK: - BYOK AI 服务（OpenAI 兼容协议，用户自带 Key / 自备接口）

/// 设计借鉴开源项目 fud-ai（MIT，作者 Apoorv Darshan）的 BYOK 与
/// “拍照/文字估算 → 用户确认 → 入账”流程；本文件为独立实现。
/// 本 App 不内置任何反代、账号登录或积分系统，接口与 Key 完全由用户自行提供。
@MainActor
final class AIService: ObservableObject {
    @Published var baseURL: String {
        didSet { UserDefaults.standard.set(baseURL, forKey: "ai.baseURL") }
    }
    @Published var model: String {
        didSet { UserDefaults.standard.set(model, forKey: "ai.model") }
    }
    /// 仅用于界面回显是否已保存；明文只在 Keychain 中
    @Published var hasKey: Bool

    init() {
        baseURL = UserDefaults.standard.string(forKey: "ai.baseURL") ?? ""
        model = UserDefaults.standard.string(forKey: "ai.model") ?? ""
        hasKey = !KeychainStore.load().isEmpty
    }

    var isConfigured: Bool {
        !baseURL.trimmingCharacters(in: .whitespaces).isEmpty
            && !model.trimmingCharacters(in: .whitespaces).isEmpty
    }

    func saveKey(_ key: String) {
        KeychainStore.save(key.trimmingCharacters(in: .whitespacesAndNewlines))
        hasKey = !KeychainStore.load().isEmpty
    }

    /// 规范化地址：无版本后缀时补 /v1（智谱等以 /v4 结尾的地址保持原样）、
    /// 去掉尾部斜杠与误填的 /chat/completions
    private func normalizedBase() throws -> String {
        var s = baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        while s.hasSuffix("/") { s.removeLast() }
        if s.hasSuffix("/chat/completions") { s = String(s.dropLast("/chat/completions".count)) }
        if s.hasSuffix("/models") { s = String(s.dropLast("/models".count)) }
        guard s.hasPrefix("http://") || s.hasPrefix("https://") else { throw AIError.badURL }
        // 已带 /v1、/v4 等版本段（如智谱 https://open.bigmodel.cn/api/paas/v4）不再补 /v1
        let lastSegment = s.split(separator: "/").last.map(String.init) ?? ""
        let hasVersionSuffix = lastSegment.count >= 2 && lastSegment.hasPrefix("v")
            && lastSegment.dropFirst().allSatisfy { $0.isNumber }
        if !hasVersionSuffix { s += "/v1" }
        guard URL(string: s) != nil else { throw AIError.badURL }
        return s
    }

    private func request(path: String, method: String = "GET", body: Data? = nil) async throws -> Data {
        let base = try normalizedBase()
        guard let url = URL(string: base + path) else { throw AIError.badURL }
        var req = URLRequest(url: url)
        req.httpMethod = method
        req.timeoutInterval = 60
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let key = KeychainStore.load()
        if !key.isEmpty { req.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization") }
        req.httpBody = body
        let (data, response) = try await URLSession.shared.data(for: req)
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            throw AIError.http(http.statusCode, String(decoding: data, as: UTF8.self))
        }
        return data
    }

    /// 获取模型列表 GET /v1/models
    func fetchModels() async throws -> [String] {
        let data = try await request(path: "/models")
        struct Resp: Decodable { struct Item: Decodable { let id: String }; let data: [Item] }
        guard let resp = try? JSONDecoder().decode(Resp.self, from: data) else {
            throw AIError.badResponse("模型列表格式不兼容 OpenAI 协议")
        }
        return resp.data.map(\.id).sorted()
    }

    /// 测试连接：能拉到模型列表即视为通；个别接口不支持 /models 时退回发一条极短对话
    func testConnection() async throws -> String {
        do {
            let models = try await fetchModels()
            return "连接成功，接口返回 \(models.count) 个模型"
        } catch let e as AIError {
            if case .http(let code, _) = e, code == 404 || code == 405 {
                _ = try await chat(messages: [["role": "user", "content": "ping"]], maxTokens: 1)
                return "连接成功（该接口不支持模型列表，已用对话接口验证）"
            }
            throw e
        }
    }

    private func chat(messages: [[String: Any]], maxTokens: Int = 800,
                      temperature: Double = 0.2) async throws -> String {
        let payload: [String: Any] = ["model": model, "messages": messages,
                                      "temperature": temperature, "max_tokens": maxTokens]
        let body = try JSONSerialization.data(withJSONObject: payload)
        let data = try await request(path: "/chat/completions", method: "POST", body: body)
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let choices = obj["choices"] as? [[String: Any]],
              let message = choices.first?["message"] as? [String: Any] else {
            throw AIError.badResponse(AIError.serverMessage(String(decoding: data, as: UTF8.self)))
        }
        if let text = message["content"] as? String, !text.isEmpty { return text }
        if let parts = message["content"] as? [[String: Any]] {
            let text = parts.compactMap { $0["text"] as? String }.joined()
            if !text.isEmpty { return text }
        }
        if let text = message["reasoning_content"] as? String, !text.isEmpty { return text }
        throw AIError.badResponse("模型返回为空：\(AIError.serverMessage(String(decoding: data, as: UTF8.self)))")
    }

    // MARK: AI 教练对话（智能体，复用用户已配置的预设/Key）

    /// 多轮对话：system 注入用户真实数据摘要，history 为最近对话（role/content）
    func coachReply(system: String, history: [(role: String, content: String)]) async throws -> String {
        var messages: [[String: Any]] = [["role": "system", "content": system]]
        for turn in history.suffix(16) {
            messages.append(["role": turn.role, "content": turn.content])
        }
        return try await chat(messages: messages, maxTokens: 1200, temperature: 0.6)
    }

    // MARK: 拍照 + 文字 / 纯文字估算

    func estimate(text: String, imageData: Data?) async throws -> MealEstimate {
        let supplement = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard isConfigured else { return Self.localEstimate(text: supplement) }
        // 图文搭配：图片与文字放在同一条多模态消息里（image_url 在前、text 在后，
        // 硅基/百炼/智谱/DeepSeek/自定义 OpenAI 兼容接口共用此格式）。
        // 文字补充优先修正照片看不出的分量与做法，冲突时以文字为准。
        let prompt: String
        if imageData != nil && !supplement.isEmpty {
            prompt = """
            你是营养估算助手。结合照片和用户的文字补充，估算这一餐实际吃掉的总营养。
            先从照片识别食材和大致份量，再用文字补充修正：分量（如半碗、只吃一半）、
            做法与去留（如去皮、少油、汤没喝、没吃完）以文字补充为准，
            与照片判断冲突时也以文字补充为准，不要把补充里说没吃/去掉的部分计入。
            用户文字补充：\(supplement)
            只返回一个 JSON 对象，不要解释、不要 markdown：
            {"name":"简短餐名","kcal":整数千卡,"protein":蛋白质克,"carbs":碳水克,"fat":脂肪克,"note":"一句话依据，并说明按文字补充修正了什么"}
            """
        } else if imageData != nil {
            prompt = """
            你是营养估算助手。根据照片估算这一餐的总营养（用户无文字补充，只看照片）。
            只返回一个 JSON 对象，不要解释、不要 markdown：
            {"name":"简短餐名","kcal":整数千卡,"protein":蛋白质克,"carbs":碳水克,"fat":脂肪克,"note":"一句话依据"}
            """
        } else {
            prompt = """
            你是营养估算助手。根据文字描述估算这一餐的总营养。
            描述：\(supplement)
            只返回一个 JSON 对象，不要解释、不要 markdown：
            {"name":"简短餐名","kcal":整数千卡,"protein":蛋白质克,"carbs":碳水克,"fat":脂肪克,"note":"一句话依据"}
            """
        }
        func makeContent(maxSide: CGFloat) -> [[String: Any]] {
            var content: [[String: Any]] = []
            // 图片放前面：智谱 GLM 视觉等接口对 image_url 在 text 之前的顺序兼容更好
            if let imageData, let jpeg = Self.resizedJPEG(imageData, maxSide: maxSide) {
                content.append(["type": "image_url",
                                "image_url": ["url": "data:image/jpeg;base64,\(jpeg.base64EncodedString())"]])
            }
            content.append(["type": "text", "text": prompt])
            return content
        }
        do {
            let reply = try await chat(messages: [["role": "user", "content": makeContent(maxSide: 1024)]],
                                       maxTokens: 1024)
            return try Self.parseEstimate(reply)
        } catch let e as AIError {
            // 图片过大/格式被拒时缩小再试一次（智谱等对单图大小有限制）
            if imageData != nil, case .http(let code, _) = e, code == 400 || code == 413 {
                let reply = try await chat(messages: [["role": "user", "content": makeContent(maxSide: 640)]],
                                           maxTokens: 1024)
                return try Self.parseEstimate(reply)
            }
            throw e
        }
    }

    /// 拍照原图动辄几 MB，base64 后易超各平台单图限制；统一缩到最长边 maxSide 再编码
    static func resizedJPEG(_ data: Data, maxSide: CGFloat) -> Data? {
        guard let img = UIImage(data: data) else { return nil }
        let longest = max(img.size.width, img.size.height)
        guard longest > maxSide else { return img.jpegData(compressionQuality: 0.7) }
        let scale = maxSide / longest
        let size = CGSize(width: img.size.width * scale, height: img.size.height * scale)
        let renderer = UIGraphicsImageRenderer(size: size)
        let resized = renderer.image { _ in img.draw(in: CGRect(origin: .zero, size: size)) }
        return resized.jpegData(compressionQuality: 0.7)
    }

    static func parseEstimate(_ reply: String) throws -> MealEstimate {
        guard let start = reply.firstIndex(of: "{"), let end = reply.lastIndex(of: "}"),
              start < end,
              let data = String(reply[start...end]).data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw AIError.parseFailed
        }
        func num(_ keys: [String]) -> Double {
            for k in keys {
                if let v = obj[k] as? Double { return v }
                if let v = obj[k] as? Int { return Double(v) }
                if let v = obj[k] as? String, let d = Double(v) { return d }
            }
            return 0
        }
        let kcal = num(["kcal", "calories", "energy"])
        guard kcal > 0 else { throw AIError.parseFailed }
        return MealEstimate(name: (obj["name"] as? String) ?? "这一餐",
                            kcal: Int(kcal.rounded()),
                            proteinG: num(["protein", "proteinG"]),
                            carbsG: num(["carbs", "carbohydrates", "carbsG"]),
                            fatG: num(["fat", "fatG"]),
                            note: (obj["note"] as? String) ?? "")
    }

    // MARK: 无 Key 时的本地规则估算（离线兜底，结果可编辑确认）

    static func localEstimate(text: String) -> MealEstimate {
        let t = text.lowercased()
        // 关键词 → (每份千卡, 蛋白, 碳水, 脂肪) 粗估
        let rules: [(String, Int, Double, Double, Double)] = [
            ("鸡胸", 165, 31, 0, 4), ("鸡蛋", 78, 6.5, 0.6, 5.3), ("米饭", 232, 5, 52, 0.6),
            ("面条", 330, 11, 66, 1.5), ("馒头", 223, 7, 47, 1.1), ("牛肉", 250, 26, 0, 15),
            ("猪肉", 290, 25, 0, 20), ("鱼", 180, 28, 0, 7), ("虾", 99, 24, 0.2, 0.3),
            ("豆腐", 120, 12, 3, 7), ("牛奶", 150, 8, 12, 8), ("酸奶", 100, 10, 6, 3),
            ("沙拉", 150, 5, 12, 8), ("青菜", 60, 2, 6, 3), ("土豆", 160, 4, 36, 0.2),
            ("红薯", 172, 3, 40, 0.2), ("燕麦", 150, 5, 27, 3), ("面包", 160, 6, 28, 3),
            ("苹果", 95, 0.5, 25, 0.3), ("香蕉", 105, 1.3, 27, 0.4), ("蛋白粉", 120, 24, 3, 1),
            ("汉堡", 550, 25, 45, 28), ("披萨", 285, 12, 36, 10), ("火锅", 800, 40, 30, 55),
            ("烧烤", 700, 45, 20, 45), ("奶茶", 350, 3, 55, 12), ("咖啡", 5, 0.3, 0, 0),
            ("粥", 150, 3, 30, 1), ("包子", 230, 8, 38, 5), ("饺子", 420, 18, 48, 16),
            ("炒饭", 550, 12, 75, 20), ("盖饭", 650, 25, 85, 20), ("炸鸡", 450, 28, 20, 28)
        ]
        var kcal = 0; var p = 0.0; var c = 0.0; var f = 0.0; var hits: [String] = []
        for (kw, k, pp, cc, ff) in rules where t.contains(kw) {
            kcal += k; p += pp; c += cc; f += ff; hits.append(kw)
        }
        if hits.isEmpty {
            return MealEstimate(name: text.isEmpty ? "这一餐" : String(text.prefix(20)),
                                kcal: 500, proteinG: 25, carbsG: 60, fatG: 15,
                                note: "本地粗估（未识别出具体食物，按一餐约500千卡），请核对修改；配置 AI 接口后更准",
                                isLocalEstimate: true)
        }
        return MealEstimate(name: hits.joined(separator: "+"), kcal: kcal,
                            proteinG: p, carbsG: c, fatG: f,
                            note: "本地规则估算（识别：\(hits.joined(separator: "、"))），份量不同请修改",
                            isLocalEstimate: true)
    }

    // MARK: AI 每日建议（有接口走 AI，无接口走本地规则）

    func dailyAdvice(profile: Profile, eatenKcal: Int, proteinG: Double,
                     waterMl: Int, steps: Int) async -> String {
        let local = Self.localAdvice(profile: profile, eatenKcal: eatenKcal,
                                     proteinG: proteinG, waterMl: waterMl, steps: steps)
        guard isConfigured else { return local }
        let prompt = """
        你是健身教练，用中文给一句到三句今日建议，不要客套。
        目标：\(profile.goal.rawValue)，热量预算\(profile.calorieTarget)千卡，已吃\(eatenKcal)千卡，
        蛋白质目标\(profile.proteinTargetG)g已摄入\(Int(proteinG))g，喝水\(waterMl)/\(profile.waterGoalMl)ml，步数\(steps)。
        """
        if let reply = try? await chat(messages: [["role": "user", "content": prompt]], maxTokens: 300),
           !reply.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return reply.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return local
    }

    static func localAdvice(profile: Profile, eatenKcal: Int, proteinG: Double,
                            waterMl: Int, steps: Int) -> String {
        let remain = profile.calorieTarget - eatenKcal
        let proteinGap = profile.proteinTargetG - Int(proteinG)
        var parts: [String] = []
        switch profile.goal {
        case .loseFat:
            parts.append(remain > 0 ? "还剩 \(remain) 千卡预算，晚餐清淡些就能稳住缺口。"
                                    : "已超出预算 \(abs(remain)) 千卡，今天多走走、明天拉回来即可，别节食补偿。")
        case .buildMuscle:
            parts.append(remain > 0 ? "还差 \(remain) 千卡才到增肌盈余，加一餐高蛋白加餐。"
                                    : "热量已达标，训练后注意休息和睡眠。")
        case .maintain:
            parts.append(abs(remain) <= 150 ? "热量控制得正好，继续保持。" : "与维持预算差 \(abs(remain)) 千卡，下一餐微调即可。")
        }
        if proteinGap > 20 { parts.append("蛋白质还差约 \(proteinGap)g，优先补鸡胸、鸡蛋、鱼虾或蛋白粉。") }
        else if proteinGap > 0 { parts.append("蛋白质快达标了，再补一点即可。") }
        if waterMl < profile.waterGoalMl / 2 { parts.append("喝水偏少，记得分次补到 \(profile.waterGoalMl)ml。") }
        if steps > 0 && steps < profile.stepGoal / 2 { parts.append("步数还差不少，饭后散步 20 分钟。") }
        return parts.joined()
    }
}

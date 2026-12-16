import Foundation
import SwiftUI

// MARK: - 基础枚举

enum Gender: String, Codable, CaseIterable, Identifiable {
    case male = "男"
    case female = "女"
    var id: String { rawValue }
}

enum GoalType: String, Codable, CaseIterable, Identifiable {
    case loseFat = "减脂"
    case buildMuscle = "增肌"
    case maintain = "维持"
    var id: String { rawValue }
}

enum ActivityLevel: String, Codable, CaseIterable, Identifiable {
    case sedentary = "久坐（办公室，几乎不运动）"
    case light = "轻度（每周运动1–3次）"
    case moderate = "中度（每周运动3–5次）"
    case active = "活跃（每周运动6–7次）"
    case athlete = "高强度（体力工作/一天两练）"
    var id: String { rawValue }
    var factor: Double {
        switch self {
        case .sedentary: return 1.2
        case .light: return 1.375
        case .moderate: return 1.55
        case .active: return 1.725
        case .athlete: return 1.9
        }
    }
}

enum MealType: String, Codable, CaseIterable, Identifiable {
    case breakfast = "早餐"
    case lunch = "午餐"
    case dinner = "晚餐"
    case snack = "加餐"
    var id: String { rawValue }
}

enum AccentTheme: String, Codable, CaseIterable, Identifiable {
    case green = "活力绿"
    case orange = "燃脂橙"
    case blue = "天空蓝"
    case purple = "葡萄紫"
    case pink = "樱花粉"
    case teal = "湖水青"
    var id: String { rawValue }
    var color: Color {
        switch self {
        case .green: return DS.Palette.lime
        case .orange: return .orange
        case .blue: return .blue
        case .purple: return .purple
        case .pink: return .pink
        case .teal: return .teal
        }
    }
}

enum TrainingSplit: String, Codable, CaseIterable, Identifiable {
    case pushPullLegs = "推拉腿"
    case upperLower = "上下肢"
    case fullBody = "全身"
    case bodyPart = "部位分化"
    var id: String { rawValue }
    var summary: String {
        switch self {
        case .pushPullLegs: return "推 / 拉 / 腿循环，每周3–6练"
        case .upperLower: return "上肢 / 下肢交替，每周4练"
        case .fullBody: return "每次练全身，每周3练，适合新手/忙碌"
        case .bodyPart: return "胸背肩腿手臂分开，每周5练"
        }
    }
}

// MARK: - 个人档案与目标计算

struct Profile: Codable {
    var onboarded: Bool = false
    var gender: Gender = .male
    var age: Int = 30
    var heightCm: Double = 170
    var startKg: Double = 70
    var targetKg: Double = 65
    var goal: GoalType = .loseFat
    var activity: ActivityLevel = .light
    /// 手动覆盖（nil = 用公式自动算）
    var customKcal: Int? = nil
    var customProteinG: Int? = nil
    var accent: AccentTheme = .green
    var useJin: Bool = true
    var split: TrainingSplit = .pushPullLegs
    var waterGoalMl: Int = 2000
    var stepGoal: Int = 8000

    /// Mifflin-St Jeor 基础代谢
    var bmr: Double {
        let base = 10 * startKg + 6.25 * heightCm - 5 * Double(age)
        return gender == .male ? base + 5 : base - 161
    }
    /// 每日总消耗 TDEE
    var tdee: Double { bmr * activity.factor }

    /// 公式热量目标：减脂 -500（不低于1200），增肌 +300，维持 = TDEE
    var formulaKcal: Int {
        switch goal {
        case .loseFat: return max(1200, Int((tdee - 500).rounded()))
        case .buildMuscle: return Int((tdee + 300).rounded())
        case .maintain: return Int(tdee.rounded())
        }
    }
    var calorieTarget: Int { customKcal ?? formulaKcal }

    /// 公式蛋白质：减脂按目标体重2.0g/kg，增肌按当前体重2.0g/kg，维持1.6g/kg
    var formulaProteinG: Int {
        switch goal {
        case .loseFat: return Int((targetKg * 2.0).rounded())
        case .buildMuscle: return Int((startKg * 2.0).rounded())
        case .maintain: return Int((startKg * 1.6).rounded())
        }
    }
    var proteinTargetG: Int { customProteinG ?? formulaProteinG }
    /// 脂肪约占热量25%，碳水补齐剩余
    var fatTargetG: Int { Int((Double(calorieTarget) * 0.25 / 9).rounded()) }
    var carbsTargetG: Int {
        let rest = Double(calorieTarget) - Double(proteinTargetG) * 4 - Double(fatTargetG) * 9
        return max(0, Int((rest / 4).rounded()))
    }

    func displayWeight(_ kg: Double) -> String {
        useJin ? String(format: "%.1f斤", kg * 2) : String(format: "%.1fkg", kg)
    }
    var weightUnitName: String { useJin ? "斤" : "kg" }
    /// 把用户输入（按当前单位）换算成 kg
    func inputToKg(_ value: Double) -> Double { useJin ? value / 2 : value }
    func kgToInput(_ kg: Double) -> Double { useJin ? kg * 2 : kg }
}

// MARK: - 饮食 / 体重记录

struct MealEntry: Identifiable, Codable {
    var id = UUID()
    var date: Date
    var type: MealType
    var name: String
    var kcal: Int
    var proteinG: Double
    var carbsG: Double
    var fatG: Double
    var note: String = ""
    var photoData: Data? = nil
    var syncedToHealth: Bool = false
}

struct WeightEntry: Identifiable, Codable {
    var id = UUID()
    var date: Date
    var kg: Double
    var bodyFatPercent: Double? = nil
}

// MARK: - 食物库（可增删改）

struct FoodItem: Identifiable, Codable, Hashable {
    var id = UUID()
    var name: String
    var kcalPer100g: Double
    var proteinPer100g: Double
    var carbsPer100g: Double
    var fatPer100g: Double
}

enum DefaultFoods {
    static let items: [FoodItem] = [
        .init(name: "米饭（熟）", kcalPer100g: 116, proteinPer100g: 2.6, carbsPer100g: 25.9, fatPer100g: 0.3),
        .init(name: "面条（熟）", kcalPer100g: 110, proteinPer100g: 3.5, carbsPer100g: 22, fatPer100g: 0.5),
        .init(name: "馒头", kcalPer100g: 223, proteinPer100g: 7, carbsPer100g: 47, fatPer100g: 1.1),
        .init(name: "鸡蛋", kcalPer100g: 144, proteinPer100g: 13.3, carbsPer100g: 2.8, fatPer100g: 8.8),
        .init(name: "鸡胸肉", kcalPer100g: 133, proteinPer100g: 24.6, carbsPer100g: 0.6, fatPer100g: 3.9),
        .init(name: "瘦牛肉", kcalPer100g: 150, proteinPer100g: 22, carbsPer100g: 1, fatPer100g: 6),
        .init(name: "瘦猪肉", kcalPer100g: 175, proteinPer100g: 20.3, carbsPer100g: 1.5, fatPer100g: 9.8),
        .init(name: "鱼肉", kcalPer100g: 105, proteinPer100g: 18.6, carbsPer100g: 0, fatPer100g: 3.4),
        .init(name: "虾仁", kcalPer100g: 48, proteinPer100g: 10.4, carbsPer100g: 0.8, fatPer100g: 0.4),
        .init(name: "豆腐", kcalPer100g: 84, proteinPer100g: 8.1, carbsPer100g: 3.8, fatPer100g: 3.7),
        .init(name: "牛奶", kcalPer100g: 65, proteinPer100g: 3.3, carbsPer100g: 5, fatPer100g: 3.6),
        .init(name: "无糖酸奶", kcalPer100g: 72, proteinPer100g: 9, carbsPer100g: 4, fatPer100g: 2),
        .init(name: "青菜（炒）", kcalPer100g: 45, proteinPer100g: 1.8, carbsPer100g: 4, fatPer100g: 2.5),
        .init(name: "土豆", kcalPer100g: 81, proteinPer100g: 2, carbsPer100g: 17.8, fatPer100g: 0.2),
        .init(name: "红薯", kcalPer100g: 86, proteinPer100g: 1.6, carbsPer100g: 20.1, fatPer100g: 0.1),
        .init(name: "燕麦", kcalPer100g: 377, proteinPer100g: 15, carbsPer100g: 61.6, fatPer100g: 6.7),
        .init(name: "全麦面包", kcalPer100g: 246, proteinPer100g: 9, carbsPer100g: 43, fatPer100g: 3.4),
        .init(name: "苹果", kcalPer100g: 53, proteinPer100g: 0.4, carbsPer100g: 13.7, fatPer100g: 0.2),
        .init(name: "香蕉", kcalPer100g: 93, proteinPer100g: 1.4, carbsPer100g: 22, fatPer100g: 0.2),
        .init(name: "花生", kcalPer100g: 574, proteinPer100g: 24.8, carbsPer100g: 21.7, fatPer100g: 44.3),
        .init(name: "蛋白粉", kcalPer100g: 400, proteinPer100g: 80, carbsPer100g: 8, fatPer100g: 4),
        .init(name: "豆浆（无糖）", kcalPer100g: 31, proteinPer100g: 3, carbsPer100g: 1.2, fatPer100g: 1.6)
    ]
}

// MARK: - 训练计划（可增删改动作/组数/次数/重量）

struct Exercise: Identifiable, Codable {
    var id = UUID()
    var name: String
    var sets: Int = 4
    var reps: Int = 12
    var weightKg: Double = 0
    /// 对应动作库 id（从动作库添加时写入，可看演示与要领）
    var libraryId: String? = nil
}

struct PlanDay: Identifiable, Codable {
    var id = UUID()
    var weekday: String
    var title: String
    var exercises: [Exercise] = []
}

enum DefaultPlans {
    private static func ex(_ name: String, _ sets: Int, _ reps: Int) -> Exercise {
        Exercise(name: name, sets: sets, reps: reps)
    }

    static func plan(for split: TrainingSplit) -> [PlanDay] {
        switch split {
        case .pushPullLegs:
            return [
                PlanDay(weekday: "周一", title: "推（胸肩三头）", exercises: [
                    ex("卧推", 4, 10), ex("上斜哑铃推举", 3, 12), ex("侧平举", 4, 15), ex("绳索下压", 3, 12)]),
                PlanDay(weekday: "周二", title: "拉（背二头）", exercises: [
                    ex("高位下拉", 4, 12), ex("坐姿划船", 4, 12), ex("反向飞鸟", 3, 15), ex("哑铃弯举", 3, 12)]),
                PlanDay(weekday: "周三", title: "腿", exercises: [
                    ex("深蹲", 4, 10), ex("腿举", 3, 12), ex("罗马尼亚硬拉", 3, 10), ex("提踵", 4, 15)]),
                PlanDay(weekday: "周四", title: "休息 / 有氧", exercises: [ex("爬坡走（分钟）", 1, 30)]),
                PlanDay(weekday: "周五", title: "推（胸肩三头）", exercises: [
                    ex("哑铃卧推", 4, 12), ex("肩推", 4, 10), ex("夹胸", 3, 15), ex("侧平举", 4, 15)]),
                PlanDay(weekday: "周六", title: "拉（背二头）", exercises: [
                    ex("引体向上/辅助引体", 4, 8), ex("杠铃划船", 4, 10), ex("面拉", 3, 15), ex("锤式弯举", 3, 12)]),
                PlanDay(weekday: "周日", title: "休息", exercises: [])
            ]
        case .upperLower:
            return [
                PlanDay(weekday: "周一", title: "上肢", exercises: [
                    ex("卧推", 4, 10), ex("高位下拉", 4, 12), ex("肩推", 3, 12), ex("弯举", 3, 12), ex("绳索下压", 3, 12)]),
                PlanDay(weekday: "周二", title: "下肢", exercises: [
                    ex("深蹲", 4, 10), ex("罗马尼亚硬拉", 3, 10), ex("腿举", 3, 12), ex("提踵", 4, 15)]),
                PlanDay(weekday: "周三", title: "休息 / 有氧", exercises: [ex("快走（分钟）", 1, 30)]),
                PlanDay(weekday: "周四", title: "上肢", exercises: [
                    ex("上斜推举", 4, 12), ex("坐姿划船", 4, 12), ex("侧平举", 4, 15), ex("锤式弯举", 3, 12)]),
                PlanDay(weekday: "周五", title: "下肢", exercises: [
                    ex("硬拉", 4, 8), ex("弓步蹲", 3, 12), ex("腿弯举", 3, 12), ex("提踵", 4, 15)]),
                PlanDay(weekday: "周六", title: "有氧", exercises: [ex("爬坡走（分钟）", 1, 40)]),
                PlanDay(weekday: "周日", title: "休息", exercises: [])
            ]
        case .fullBody:
            let day = [ex("深蹲", 3, 10), ex("卧推", 3, 10), ex("高位下拉", 3, 12),
                       ex("罗马尼亚硬拉", 3, 10), ex("侧平举", 3, 15), ex("平板支撑（秒）", 3, 45)]
            return [
                PlanDay(weekday: "周一", title: "全身 A", exercises: day),
                PlanDay(weekday: "周二", title: "休息 / 散步", exercises: []),
                PlanDay(weekday: "周三", title: "全身 B", exercises: [
                    ex("腿举", 3, 12), ex("哑铃肩推", 3, 12), ex("坐姿划船", 3, 12),
                    ex("上斜推举", 3, 12), ex("弯举", 3, 12), ex("卷腹", 3, 15)]),
                PlanDay(weekday: "周四", title: "休息 / 散步", exercises: []),
                PlanDay(weekday: "周五", title: "全身 A", exercises: day),
                PlanDay(weekday: "周六", title: "有氧", exercises: [ex("爬坡走（分钟）", 1, 30)]),
                PlanDay(weekday: "周日", title: "休息", exercises: [])
            ]
        case .bodyPart:
            return [
                PlanDay(weekday: "周一", title: "胸", exercises: [
                    ex("卧推", 4, 10), ex("上斜哑铃推举", 4, 12), ex("夹胸", 3, 15), ex("双杠臂屈伸", 3, 12)]),
                PlanDay(weekday: "周二", title: "背", exercises: [
                    ex("引体向上/高位下拉", 4, 10), ex("杠铃划船", 4, 10), ex("坐姿划船", 3, 12), ex("直臂下压", 3, 15)]),
                PlanDay(weekday: "周三", title: "肩", exercises: [
                    ex("肩推", 4, 10), ex("侧平举", 5, 15), ex("反向飞鸟", 3, 15), ex("耸肩", 3, 12)]),
                PlanDay(weekday: "周四", title: "休息 / 有氧", exercises: [ex("爬坡走（分钟）", 1, 30)]),
                PlanDay(weekday: "周五", title: "腿", exercises: [
                    ex("深蹲", 4, 8), ex("罗马尼亚硬拉", 3, 10), ex("腿举", 3, 12), ex("提踵", 4, 15)]),
                PlanDay(weekday: "周六", title: "手臂", exercises: [
                    ex("杠铃弯举", 4, 12), ex("绳索下压", 4, 12), ex("锤式弯举", 3, 12), ex("仰卧臂屈伸", 3, 12)]),
                PlanDay(weekday: "周日", title: "休息", exercises: [])
            ]
        }
    }
}

// MARK: - 界面定制（主题/外观/玻璃透明度/今日卡片排序显隐尺寸，本地持久化）

struct AppCustomization: Codable, Equatable {
    /// 主题配色：lime 青柠（GYM Paper）/ ocean 海洋 / sunset 日落 / grape 葡萄 / mono 黑白
    var theme: String = "lime"
    /// 外观：system 跟随系统 / light 浅色 / dark 深色
    var appearance: String = "system"
    /// 旧版玻璃开关（已停用，扁平黑白线条风格；字段保留兼容老存档）
    var glassEnabled: Bool = true
    /// 液态玻璃透明度 0（最透）…1（最实），实时生效
    var glassOpacity: Double = 1.0
    /// 今日页卡片顺序（key 见 TodayView.CardKind）
    var cardOrder: [String] = ["buddy", "workout", "calories", "tiles", "coach", "water", "advice", "health", "meals"]
    /// 今日页隐藏的卡片 key
    var hiddenCards: [String] = []
    /// 数据瓷砖尺寸：small 三列 / medium 两列 / large 一列
    var tileSize: String = "medium"
    /// 卡片尺寸：compact 紧凑 / regular 标准 / large 大
    var cardSize: String = "regular"
    /// AI 教练自定义人格（空 = 默认人格）；拼进系统提示，动作协议不可被覆盖
    var coachPersona: String = ""
    /// AI 教练名字（默认「瑞安」，设置里可改；空/纯空格时按默认名显示）
    var coachName: String = "瑞安"
    /// AI 教练自定义头像（JPEG 数据，nil = 默认头像）
    var coachAvatarData: Data? = nil

    /// 实际显示的教练名（去空白，空则回退默认）
    var displayCoachName: String {
        let trimmed = coachName.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "瑞安" : trimmed
    }

    init() {}

    /// 老存档缺字段时用默认值，避免整份数据解码失败
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        theme = try c.decodeIfPresent(String.self, forKey: .theme) ?? "lime"
        appearance = try c.decodeIfPresent(String.self, forKey: .appearance) ?? "system"
        glassEnabled = try c.decodeIfPresent(Bool.self, forKey: .glassEnabled) ?? true
        glassOpacity = try c.decodeIfPresent(Double.self, forKey: .glassOpacity) ?? 1.0
        cardOrder = try c.decodeIfPresent([String].self, forKey: .cardOrder)
            ?? ["buddy", "workout", "calories", "tiles", "coach", "water", "advice", "health", "meals"]
        hiddenCards = try c.decodeIfPresent([String].self, forKey: .hiddenCards) ?? []
        tileSize = try c.decodeIfPresent(String.self, forKey: .tileSize) ?? "medium"
        cardSize = try c.decodeIfPresent(String.self, forKey: .cardSize) ?? "regular"
        coachPersona = try c.decodeIfPresent(String.self, forKey: .coachPersona) ?? ""
        coachName = try c.decodeIfPresent(String.self, forKey: .coachName) ?? "瑞安"
        coachAvatarData = try c.decodeIfPresent(Data.self, forKey: .coachAvatarData)
    }

    var cardPadding: CGFloat {
        switch cardSize {
        case "compact": return 14
        case "large": return 26
        default: return 20
        }
    }
    var tileColumns: Int {
        switch tileSize {
        case "small": return 3
        case "large": return 1
        default: return 2
        }
    }
    var tileMinHeight: CGFloat {
        switch tileSize {
        case "small": return 118
        case "large": return 168
        default: return 150
        }
    }
}

// MARK: - 教练人格模板（设置里一键填入，可再改）

enum CoachPersonaTemplates {
    static let all: [(name: String, text: String)] = [
        ("严厉教练", "你是一名严厉的健身教练：语气强硬、不留情面，称呼用户为「学员」，口头禅是「别找借口」。偷懒就直接点名批评，达标了也只给一句简短肯定，然后立刻布置下一步。"),
        ("温柔陪伴", "你是一名温柔耐心的陪伴型教练：语气柔和、多鼓励，称呼用户为「宝」，口头禅是「慢慢来，我陪你」。先肯定努力再给建议，绝不打击信心，累了就劝休息。"),
        ("毒舌损友", "你是用户的毒舌损友兼教练：说话损、爱吐槽、带点幽默，称呼用户为「胖友」（瘦下来就改口叫「瘦子」）。吐槽完必须给出正经可执行的建议，损人不伤人。"),
        ("专业理性", "你是一名专业理性的运动科学顾问：只讲数据和原理，语气平静客观，不用感叹号，不闲聊。每条建议都给出依据（热量缺口、蛋白质、恢复），像写简短报告。")
    ]
}

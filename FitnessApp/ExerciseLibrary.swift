import Foundation

// MARK: - 动作库（数据：yuhonas/free-exercise-db，Unlicense 公有领域；中文名/要领为本项目整理）

struct LibraryExercise: Identifiable, Codable, Hashable {
    var id: String
    var nameEn: String
    var nameZh: String
    var bodyPart: String
    var primaryMuscles: [String]
    var secondaryMuscles: [String]
    var equipment: String
    var level: String
    var instructions: [String]
    var tips: [String]

    /// 数据集图片远程地址（每动作 2 帧，循环播放模拟演示动画）
    var imageURLs: [URL] {
        (0...1).compactMap {
            URL(string: "https://raw.githubusercontent.com/yuhonas/free-exercise-db/main/exercises/\(id)/\($0).jpg")
        }
    }
}

enum ExerciseLibrary {
    static let bodyParts = ["全部", "胸", "背", "肩", "腿", "臀", "手臂", "核心", "小腿", "有氧", "全身"]

    static let all: [LibraryExercise] = {
        guard let url = Bundle.main.url(forResource: "exercises", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let list = try? JSONDecoder().decode([LibraryExercise].self, from: data) else {
            return []
        }
        return list
    }()

    static var equipments: [String] {
        ["全部器械"] + Array(Set(all.map(\.equipment))).sorted()
    }

    static func byId(_ id: String?) -> LibraryExercise? {
        guard let id else { return nil }
        return all.first { $0.id == id }
    }

    /// 计划里的动作名匹配动作库（自定义名也能尽量对上详情）
    static func match(name: String) -> LibraryExercise? {
        if let exact = all.first(where: { $0.nameZh == name }) { return exact }
        return all.first { name.contains($0.nameZh) || $0.nameZh.contains(name) }
    }
}

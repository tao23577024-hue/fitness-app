import SwiftUI

/// Apple Watch 端入口（单 target watchOS App，watchOS 10+）。
/// 与手机端共用同一套 GYM Paper 青柠色（#B8F533），黑底适配手表 OLED。
@main
struct FitnessWatchApp: App {
    @StateObject private var store = WatchStore()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(store)
                .tint(WatchPalette.lime)
        }
    }
}

/// GYM Paper 青柠纸面风在手表上的取值（与手机 DS.Palette 默认主题一致）
enum WatchPalette {
    static let lime = Color(red: 0.72, green: 0.96, blue: 0.20)      // #B8F533
    static let limeDeep = Color(red: 0.35, green: 0.55, blue: 0.05)
    static let card = Color.white.opacity(0.10)
    static let cardStroke = Color.white.opacity(0.14)
}

import SwiftUI
import UIKit

/// AI 教练头像：app 图标黑悟空形象（192px JPEG 内嵌，避免二进制资源推送问题）
enum CoachAvatar {
    private static let base64Parts: [String] = [
        "/9j/4AAQSkZJRgABAQAAAQABAAD/2wBDAAYEBAUEBAYFBQUGBgYHCQ4JCQgICRINDQoOFRIWFhUSFBQXGiEcFxgfGRQUHScdHyIj",
        "JSUlFhwpLCgkKyEkJST/2wBDAQYGBgkICREJCREkGBQYJCQkJCQkJCQkJCQkJCQkJCQkJCQkJCQkJCQkJCQkJCQkJCQkJCQkJCQk",
        "JCQkJCQkJCT/wAARCADAAMADASIAAhEBAxEB/8QAHwAAAQUBAQEBAQEAAAAAAAAAAAECAwQFBgcICQoL/8QAtRAAAgEDAwIEAwUF",
        "BAQAAAF9AQIDAAQRBRIhMUEGE1FhByJxFDKBkaEII0KxwRVS0fAkM2JyggkKFhcYGRolJicoKSo0NTY3ODk6Q0RFRkdISUpTVFVW",
        "V1hZWmNkZWZnaGlqc3R1dnd4eXqDhIWGh4iJipKTlJWWl5iZmqKjpKWmp6ipqrKztLW2t7i5usLDxMXGx8jJytLT1NXW19jZ2uHi",
        "4+Tl5ufo6erx8vP09fb3+Pn6/8QAHwEAAwEBAQEBAQEBAQAAAAAAAAECAwQFBgcICQoL/8QAtREAAgECBAQDBAcFBAQAAQJ3AAEC",
        "AxEEBSExBhJBUQdhcRMiMoEIFEKRobHBCSMzUvAVYnLRChYkNOEl8RcYGRomJygpKjU2Nzg5OkNERUZHSElKU1RVVldYWVpjZGVm",
        "Z2hpanN0dXZ3eHl6goOEhYaHiImKkpOUlZaXmJmaoqOkpaanqKmqsrO0tba3uLm6wsPExcbHyMnK0tPU1dbX2Nna4uPk5ebn6Onq",
        "8vP09fb3+Pn6/9oADAMBAAIRAxEAPwD5UooooAKKKKACiiigApcGkqxZ3kllOsseMjsfT0oQEBGKSuph0/TdZti8K+VITlypyQfo",
        "T0NV7rwqygG2l34BLb+D+GBTA56ipZ7aW2fZLGyNjOGGDioqQCkEUla+jWttqMc1s6kT43rJ2AGOKoXtnLYztDKuCO/qPUUwK9FF",
        "FIAooooAKKKKACiiigAooooAKKKKACiirEEkCD95B5hzxh9uKdgGRW00wJiid8ddqk4q/H4fu3jSVhGitz87bSPzq1H4mFvkR6fF",
        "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",
        "KKKACiiigAooooAKKKKAP//Z"
    ]
    static let image: UIImage? = {
        guard let data = Data(base64Encoded: base64Parts.joined()) else { return nil }
        return UIImage(data: data)
    }()
}

struct CoachAvatarView: View {
    @EnvironmentObject var store: AppStore
    var size: CGFloat = 44

    /// 自定义头像优先，否则默认头像
    private var displayImage: UIImage? {
        if let data = store.customization.coachAvatarData,
           let custom = UIImage(data: data) {
            return custom
        }
        return CoachAvatar.image
    }

    var body: some View {
        Group {
            if let img = displayImage {
                Image(uiImage: img).resizable().scaledToFill()
            } else {
                Image(systemName: "figure.strengthtraining.traditional")
                    .resizable().scaledToFit().padding(size * 0.22)
                    .background(Color.black)
                    .foregroundStyle(.white)
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .overlay(Circle().strokeBorder(.white.opacity(0.35), lineWidth: 1))
        .shadow(color: .black.opacity(0.18), radius: 8, y: 3)
    }
}

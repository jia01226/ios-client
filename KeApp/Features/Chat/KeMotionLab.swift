#if DEBUG
import Foundation

/// 独立模拟器的离线样例。正式 bundle、真机或 Release 都不能进入。
enum KeMotionLab {
    #if targetEnvironment(simulator)
    static let isolated = Bundle.main.bundleIdentifier == "love.jiagude.ke.motionlab"
    #else
    static let isolated = false
    #endif
    static let enabled = isolated && !ProcessInfo.processInfo.arguments.contains { $0.hasPrefix("-ui-test-") }
    static let reel = enabled && ProcessInfo.processInfo.arguments.contains("-motion-reel")
    static let moon = ChatAttachment(url: "/uploads/motion-moon.png", name: "水里的白山茶", kind: "image")
    static var stars: ChatAttachment {
        ChatAttachment(url: "/uploads/motion-stars-\(UUID().uuidString).jpg", name: "昴星团", kind: "image")
    }

    static var messages: [Message] {
        let t = Date()
        return [
            Message(id: "lab-1", serverID: 1, sender: .me, text: "今晚的月亮好漂亮。", time: t.addingTimeInterval(-230)),
            Message(id: "lab-2", serverID: 2, sender: .ke, text: "你在看天上那一轮，还是水里那一轮？", time: t.addingTimeInterval(-220)),
            Message(id: "lab-3", serverID: 3, sender: .me, text: "水里的。想在旁边放一朵白山茶。", time: t.addingTimeInterval(-112)),
            Message(id: "lab-4", serverID: 4, sender: .ke, text: "给你。花放在月亮左边了。", time: t.addingTimeInterval(-70),
                    thoughtNote: "她说月亮落到水里了。我想偷偷放朵花在边上，明早她再看，还能认出今晚。",
                    attachments: [moon], how: TurnHow(localSeconds: 4, toolRuns: []))
        ]
    }
    static func photo(_ path: String) -> (Data, String)? {
        let moonlight = path == moon.url
        guard moonlight || path.hasPrefix("/uploads/motion-stars-"),
              let u = Bundle.main.url(forResource: moonlight ? "LunarCamellia" : "nebula-pleiades",
                                      withExtension: moonlight ? "png" : "jpg"),
              let bytes = try? Data(contentsOf: u) else { return nil }
        return (bytes, moonlight ? "image/png" : "image/jpeg")
    }
}
#endif

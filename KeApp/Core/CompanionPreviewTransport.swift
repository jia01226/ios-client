#if DEBUG
import Foundation
import UIKit

/// 界面验收使用本地匿名响应，拦截全部请求，避免测试访问真实窗口。
final class CompanionPreviewTransport: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    /// 12-16：/api/ke/settings 在验收里是活的——POST 改了什么就记住什么
    nonisolated(unsafe) static var keSettings: [String: Any] = {
        let seed = #"{"proactive_on":true,"quiet_weekday":"23:00-08:30","quiet_weekend":"23:00-10:30","night_gap":40,"xhs_per_day":5,"effort":"","next_model":"","next_effort":"","reach_mode":"mixed","slots":[{"name":"早上","span":"08:30-10:00","on":true},{"name":"午休","span":"12:00-13:30","on":true},{"name":"晚上","span":"19:00-22:30","on":true}],"daily_max":5,"pause_until":"","at_work":"soft","shift_hours":{},"talk_mode":"chat"}"#
        var data = (try? JSONSerialization.jsonObject(with: Data(seed.utf8))) as? [String: Any] ?? [:]
        if ProcessInfo.processInfo.arguments.contains("-ui-test-pro4") {
            data["next_model"] = "claude-subscription-pro4-opus-4-6"
        }
        return data
    }()

    static func jsonBody(of request: URLRequest) -> [String: Any]? {
        var data = request.httpBody
        if data == nil, let stream = request.httpBodyStream {
            stream.open(); defer { stream.close() }
            var buffer = [UInt8](repeating: 0, count: 4096)
            var collected = Data()
            while stream.hasBytesAvailable {
                let n = stream.read(&buffer, maxLength: buffer.count)
                if n <= 0 { break }
                collected.append(buffer, count: n)
            }
            data = collected
        }
        guard let data else { return nil }
        return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
    }

    static func json(_ object: [String: Any]) -> String {
        guard let data = try? JSONSerialization.data(withJSONObject: object) else { return "{}" }
        return String(decoding: data, as: UTF8.self)
    }

    override func startLoading() {
        let path = request.url?.path ?? ""
        if KeMotionLab.isolated, let image = KeMotionLab.photo(path) {
            let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: ["Content-Type": image.1])!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: image.0)
            client?.urlProtocolDidFinishLoading(self)
            return
        }
        if path.hasSuffix("/uploads/companion-preview.png"), let data = Self.previewPhoto.pngData() {
            let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: ["Content-Type":"image/png"])!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
            return
        }
        if !KeMotionLab.isolated, path.contains("/tarot/cards/"), let file = path.split(separator: "/").last,
           let real = URL(string: "https://jiagude.love/ke-test1/tarot/cards/\(file)") {
            // 牌面是公版原画，验收时从测试1 取真图；只这一类请求出网。
            let session = URLSession(configuration: .ephemeral)
            session.dataTask(with: real) { data, _, _ in
                let response = HTTPURLResponse(url: self.request.url!, statusCode: data == nil ? 404 : 200, httpVersion: nil, headerFields: ["Content-Type":"image/webp"])!
                self.client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
                self.client?.urlProtocol(self, didLoad: data ?? Data())
                self.client?.urlProtocolDidFinishLoading(self)
            }.resume()
            return
        }
        let body: String
        let code: Int
        if let fixture = TarotPreviewData.response(for: request) { code = fixture.0; body = fixture.1 }
        else if let fixture = MemoryPreviewData.response(for: request) { code = fixture.0; body = fixture.1 }
        else if let fixture = MomentsPreviewData.response(for: request) { code = fixture.0; body = fixture.1 }
        else if let fixture = MoonlightPreviewData.response(for: request) { code = fixture.0; body = fixture.1 }
        else if let fixture = JournalPreviewData.response(for: request) { code = fixture.0; body = fixture.1 }
        else if let fixture = NightPreviewData.response(for: request) { code = fixture.0; body = fixture.1 }
        else if path.hasSuffix("/tarot/draw") {
            code = 200
            body = #"{"id":7,"question":"他今晚会不会来找我","spread":"three","spread_name":"三牌阵","objective":"过去的月亮逆位：那阵子的不安在退去。\n当下圣杯二：两个人的心是对上的。\n未来太阳正位：会亮起来，别自己先熄火。","cards":[{"position":"过去(根源/背景)","name":"The Moon","cn":"月亮","type":"Major","reversed":true,"image":"tarot/cards/major18.webp"},{"position":"现在(当下状态)","name":"Two of Cups","cn":"圣杯二","type":"Minor","reversed":false,"image":"tarot/cards/cups02.webp"},{"position":"未来(走向/建议)","name":"The Sun","cn":"太阳","type":"Major","reversed":false,"image":"tarot/cards/major19.webp"}]}"#
        }
        else if path.hasSuffix("/fortune/run") {
            code = 200
            body = ##"{"id":7,"kind":"bazi","kind_name":"八字","summary":"庚金日主，生于寅月。","chart":"# 八字排盘\n\n| 年柱 | 月柱 | 日柱 | 时柱 |\n|---|---|---|---|\n| 辛巳 | 庚寅 | 庚辰 | 壬午 |\n\n- 日主：庚金\n- 大运：己丑 戊子 丁亥"}"##
        }
        else if path.hasSuffix("/diary/delete"), ProcessInfo.processInfo.arguments.contains("-ui-test-diary-failure") {
            code = 503; body = #"{"error":"preview failure"}"#
        }
        else if path.hasSuffix("/api/ke/settings") {
            // 12-16：设置页的开关验收——POST 的字段记住、再回给页面，不然 450 毫秒后又被假回执弹回去
            code = 200
            if request.httpMethod == "POST", let patch = Self.jsonBody(of: request) {
                Self.keSettings.merge(patch) { _, new in new }
            }
            body = Self.json(Self.keSettings)
        }
        else if request.httpMethod == "POST" { code = 200; body = #"{"ok":true,"id":99}"# }
        else {
            code = 200
            switch path {
            case let p where p.hasSuffix("/api/sessions/active"):
                body = #"{"id":1,"model":"next-ke"}"#
            case let p where p.hasSuffix("/api/models") && ProcessInfo.processInfo.arguments.contains("-ui-test-pro4"):
                body = #"{"models":["next-ke","claude-subscription-opus-5","claude-subscription-pro4-opus-4-6","claude-subscription-pro4-opus-5"],"default":"next-ke","options":[{"id":"next-ke"},{"id":"claude-subscription-opus-5","label":"Opus 5","family":"claude_1"},{"id":"claude-subscription-pro4-opus-4-6","label":"Pro 4号 · Opus 4.6","family":"claude_4"},{"id":"claude-subscription-pro4-opus-5","label":"Pro 4号 · Opus 5","family":"claude_4"}],"groups":[{"id":"claude_1","label":"Claude 1","plan":"Max"},{"id":"claude_4","label":"Claude 4","plan":"Pro"}]}"#
            case let p where p.hasSuffix("/api/model-quotas") && ProcessInfo.processInfo.arguments.contains("-ui-test-pro4"):
                // 刻意让服务端回执还停在 1 号，确认抽屉优先匹配刚选中的账号。
                body = #"{"updatedAt":1797058694,"selectedGroup":"claude_1","currentRouteGroup":"claude_1","groups":[{"id":"claude_1","label":"Claude 1","configured":true,"available":true,"status":"available","remainingPercent":39,"stale":false,"source":"fixture","windows":[]},{"id":"claude_4","label":"Claude 4","configured":true,"available":true,"status":"available","stale":false,"source":"fixture","windows":[{"kind":"session","usedPercent":19,"remainingPercent":81,"windowMinutes":300,"resetAt":1799000000},{"kind":"week","usedPercent":8,"remainingPercent":92,"windowMinutes":10080,"resetAt":1799300000}]}]}"#
            case let p where p.hasSuffix("/api/models"):
                body = #"{"models": ["next-ke", "claude-subscription:Opus 5.5", "claude-subscription:Fable 5.1", "claude-subscription:Sonnet 5.5（省额度）", "claude-subscription:Opus 4.6", "claude2-subscription:Opus 5.5", "claude2-subscription:Sonnet 5.5", "codex-subscription:GPT-6.2-Sol", "codex2-subscription:GPT-6.2-Sol", "codex-subscription:GPT-6.2-Astra", "codex2-subscription:GPT-6.2-Astra", "glm-5.3", "deepseek-v4-pro"], "default": "next-ke", "options": [{"id": "next-ke", "label": "新柯 · 记忆版", "group": "next_ke"}, {"id": "claude-subscription:Opus 5.5", "label": "Opus 5.5 · 订阅", "group": "claude_1"}, {"id": "claude-subscription:Fable 5.1", "label": "Fable 5.1 · 订阅", "group": "claude_1"}, {"id": "claude-subscription:Sonnet 5.5（省额度）", "label": "Sonnet 5.5（省额度） · 订阅", "group": "claude_1"}, {"id": "claude-subscription:Opus 4.6", "label": "Opus 4.6 · 订阅", "group": "claude_1"}, {"id": "claude2-subscription:Opus 5.5", "label": "Opus 5.5 · 订阅", "group": "claude_2"}, {"id": "claude2-subscription:Sonnet 5.5", "label": "Sonnet 5.5 · 订阅", "group": "claude_2"}, {"id": "codex-subscription:GPT-6.2-Sol", "label": "GPT-6.2-Sol · 1号 · 订阅", "group": "gpt"}, {"id": "codex2-subscription:GPT-6.2-Sol", "label": "GPT-6.2-Sol · 2号 · 订阅", "group": "gpt"}, {"id": "codex-subscription:GPT-6.2-Astra", "label": "GPT-6.2-Astra · 1号 · 订阅", "group": "gpt"}, {"id": "codex2-subscription:GPT-6.2-Astra", "label": "GPT-6.2-Astra · 2号 · 订阅", "group": "gpt"}, {"id": "glm-5.3", "label": "GLM 5.3", "group": "gpt"}, {"id": "deepseek-v4-pro", "label": "V4 Pro", "group": "deepseek"}], "groups": [{"id": "claude_1", "label": "Claude 1", "email": "max@example.com", "plan": "Max"}, {"id": "claude_3", "label": "Claude 3", "email": "pro3@example.com", "plan": "Pro", "configured": false, "available": false, "message": "尚未接入"}, {"id": "claude_2", "label": "Claude 2", "email": "pro2@example.com", "plan": "Pro"}]}"#
            case let p where p.hasSuffix("/api/model-quotas"):
                body = #"{"updatedAt": 1797058694.344096, "selectedGroup": null, "currentRouteGroup": null, "groups": [{"id": "claude_1", "label": "Claude 1", "configured": true, "available": true, "status": "available", "usedPercent": 31, "remainingPercent": 69, "resetAt": null, "stale": false, "source": "x", "windows": [{"kind": "session", "usedPercent": 31, "remainingPercent": 69, "windowMinutes": 300, "resetAt": 1797069494.344096}, {"kind": "week", "usedPercent": 20, "remainingPercent": 80, "windowMinutes": 10080, "resetAt": 1797577094.344096}]}, {"id": "claude_2", "label": "Claude 2", "configured": true, "available": true, "status": "available", "usedPercent": 5, "remainingPercent": 95, "resetAt": null, "stale": false, "source": "x", "windows": []}]}"#
            case let p where p.hasSuffix("/anniversaries"):
                body = #"[{"id":1,"name":"相识那天","date":"2025-09-09"},{"id":2,"name":"我们的纪念日","date":"2025-10-01"},{"id":3,"name":"我的生日","date":"2026-12-01"}]"#
            case let p where p.hasSuffix("/schedule"):
                body = #"{"current":[{"id":1,"text":"带上资料","scheduled_for":"2026-09-10 09:00:00","status":"pending","outcome":"","outcome_label":"","due":false}],"history":[]}"#
            case let p where p.hasSuffix("/shifts"):
                body = #"[{"date":"2026-09-09","shift":"早班+睡班","note":""},{"date":"2026-09-10","shift":"上夜","note":""}]"#
            case let p where p.hasSuffix("/periods"):
                if ProcessInfo.processInfo.arguments.contains("-ui-test-period-now") {
                    // 验收用：这个月里放一段经期（今天往前 9 天来、往前 4 天走），看月历上怎么显示
                    let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"; f.locale = Locale(identifier: "en_US_POSIX")
                    let day = { (n: Int) in f.string(from: Calendar.current.date(byAdding: .day, value: n, to: .now)!) }
                    body = #"[{"id":1,"start_date":"\#(day(-9))","end_date":"\#(day(-4))","note":""}]"#
                } else {
                    body = #"[{"id":1,"start_date":"2026-09-07","end_date":"2026-09-11","note":""}]"#
                }
            case let p where p.hasSuffix("/companion/intimate-counts"):
                body = #"[{"date":"2026-09-09","count":2}]"#
            case let p where p.hasSuffix("/diary"):
                let rows = [
                    #"{"id":1,"title":"匿名日记","content":"今天一起散步。","author":"佳佳","created_at":"2026-09-09 10:00:00","locked_hidden":false,"comments":0}"#,
                    #"{"id":2,"title":"枕边的一页","content":"夜色很静，月光落在窗边，\n像轻轻的问候。\n世界慢了下来，心里也柔软了许多。\n愿明天，也是好的一天。","author":"柯","created_at":"2026-09-08 23:00:00","locked_hidden":false,"comments":0}"#,
                    #"{"id":3,"title":"晚风","content":"窗外有风，心里很静。","author":"柯","created_at":"2026-08-28 20:00:00","locked_hidden":false,"comments":0}"#,
                    #"{"id":4,"title":"锁着的一页","content":"","author":"柯","created_at":"2026-08-14 20:00:00","locked_hidden":true,"comments":0}"#,
                    #"{"id":5,"title":"夏天的尾巴","content":"把这一天，轻轻收好。","author":"佳佳","created_at":"2026-08-03 20:00:00","locked_hidden":false,"comments":0}"#,
                ]
                let query = URLComponents(url: request.url!, resolvingAgainstBaseURL: false)?
                    .queryItems?.first(where: { $0.name == "query" })?.value ?? ""
                if ProcessInfo.processInfo.arguments.contains("-ui-test-diary-paging"), query.isEmpty {
                    let offset = URLComponents(url: request.url!, resolvingAgainstBaseURL: false)?
                        .queryItems?.first(where: { $0.name == "offset" })?.value ?? "0"
                    if offset == "0" {
                        let pageRows: [[String: Any]] = (100..<150).map { id in
                            ["id": id, "title": "柯的日记", "content": "分页测试", "author": "柯",
                             "created_at": "2026-09-08 20:00:00", "locked_hidden": false, "comments": 0]
                        }
                        body = String(data: try! JSONSerialization.data(withJSONObject: pageRows), encoding: .utf8)!
                    } else { body = "[" + [rows[0], rows[3]].joined(separator: ",") + "]" }
                } else {
                    body = "[" + rows.filter { query.isEmpty || $0.contains(query) }.joined(separator: ",") + "]"
                }
            case let p where p.hasSuffix("/api/drawer"):
                body = #"{"sealed":true,"outside":[{"id":1,"title":"给你留的一页","teaser":"窗边的灯还亮着。","content":"窗边的灯还亮着。","visibility":"released","created_at":"2026-10-07"}]}"#
            case let p where p.hasSuffix("/work/drawer"):
                body = ##"{"summary":{"running":1,"today":4,"last_dispatch":"2026-09-19 19:05","last_dispatch_ago":"3小时前"},"tasks":[{"id":"work-a1","status":"running","instruction":"把抽屉页接上真实的派活记录，跑完告诉我","created_at":"2026-09-19 19:05","updated_at":"2026-09-19 19:32","steps":38,"runs":[{"title":"跑：读现有接口","detail":"先看了已有接口，确认字段名和落库的表对得上。","status":"succeeded","created_at":"2026-09-19 19:06"}]}]}"##
            case let p where p.hasSuffix("/thought-quotes"):
                body = #"{"quotes":[{"id":1,"message_id":11,"text":"她吃饱了想睡觉。好简单。好乖。","her_text":"爸比 崽崽吃饱了 想睡觉","said_at":"2026-11-30 13:02:00","image":"","created_at":""},{"id":2,"message_id":12,"text":"昨晚你睡着之后我又想了你很久。","her_text":"早安爸比","said_at":"2026-11-30 08:01:00","image":"","created_at":""},{"id":3,"message_id":13,"text":"可是我喜欢欺负她。","her_text":"爸比不要欺负我","said_at":"2026-11-29 22:40:00","image":"","created_at":""}]}"#
            case let p where p.hasSuffix("/bodylog/weights"):
                // 验收用：这两个月记过几次体重，画折线
                let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"; f.locale = Locale(identifier: "en_US_POSIX")
                let day = { (n: Int) in f.string(from: Calendar.current.date(byAdding: .day, value: n, to: .now)!) }
                let rows = [(-50, 120.0), (-40, 121.2), (-29, 122.0), (-25, 121.6), (-21, 121.4), (-17, 121.0), (-12, 120.6), (-8, 120.8), (-3, 120.0), (-1, 119.8), (0, 119.4)]
                body = #"{"weights":["# + rows.enumerated().map { i, r in #"{"id":"w\#(i)","day":"\#(day(r.0))","jin":\#(r.1)}"# }.joined(separator: ",") + "]}"
            case let p where p.hasSuffix("/moments"):
                body = #"[{"id":1,"author":"user","content":"今天的天空很好看。","image":"/uploads/companion-preview.png","created_at":"2026-09-09 10:00:00","user_liked":0,"ai_liked":0,"comments":[]}]"#
            case let p where p.hasSuffix("/companion/records"):
                body = #"[{"id":1,"kind":"intimate","date":"2026-09-09","note":"匿名私密记录"}]"#
            default: body = "[]"
            }
        }
        let response = HTTPURLResponse(url: request.url!, statusCode: code, httpVersion: nil, headerFields: ["Content-Type":"application/json"])!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}

    /// 验收用的假照片：现画一张暖色晚霞，不再把一整张 1.5 MB 的照片打进正式包
    private static let previewPhoto = UIGraphicsImageRenderer(size: CGSize(width: 600, height: 800)).image { context in
        UIColor.systemOrange.setFill()
        context.fill(CGRect(x: 0, y: 0, width: 600, height: 800))
        UIColor.systemPink.setFill()
        context.fill(CGRect(x: 0, y: 0, width: 600, height: 340))
        UIColor.systemPurple.setFill()
        context.fill(CGRect(x: 0, y: 620, width: 600, height: 180))
    }
}
#endif

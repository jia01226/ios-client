import Foundation

// 数据模型。
//
// 界面领域模型；服务端日期记录的返回结构见 CompanionAPIModels。

// MARK: - 聊天

/// 聊天里一项可见的工具执行状态。
/// 这里只承接服务器已经脱敏的摘要，不保存工具原始参数、检索原文或密钥。
struct ChatToolRun: Identifiable, Hashable, Codable, Sendable {
    let id: String
    let name: String
    let title: String
    let status: String
    let detail: String
    let scheduledFor: String?
    let retryable: Bool
    let createdAt: String?
    let updatedAt: String?

    enum CodingKeys: String, CodingKey {
        case id, name, title, status, detail, retryable
        case scheduledFor = "scheduled_for"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
    }

    enum State: String, Sendable {
        case running
        case succeeded
        case failed
        case awaitingApproval = "awaiting_approval"
        case unknown
    }

    var state: State { State(rawValue: status.lowercased()) ?? .unknown }
}

/// 12-04：这条怎么来的——服务器 /api/messages 给柯的每条回复带一份 `how`。
/// 名字（模型、工具）服务器已经翻成人话，App 照着摆，不自己猜。
struct TurnHow: Hashable, Codable, Sendable {
    struct Step: Hashable, Codable, Sendable {
        let name: String
        let label: String
        let count: Int
    }

    /// 12-21：这一轮柯那张嘴被叫了几次、分别为了什么。缓存读 / 缓存写 / 模型输出分开，
    /// 她一眼能看出额度花在他说的话上，还是后台反复读材料上（12-20 那晚续写跑两趟写了 12 万）。
    struct Call: Hashable, Codable, Sendable {
        let label: String
        let count: Int
        let read: Int
        let write: Int
        let out: Int

        private static func n(_ v: Int) -> String { v.formatted(.number.grouping(.automatic)) }

        var title: String { count > 1 ? "\(label) ×\(count)" : label }
        var numbers: String { "读 \(Self.n(read)) · 写 \(Self.n(write)) · 出 \(Self.n(out))" }
    }

    var model: String = ""
    var modelLabel: String = ""
    var tools: [Step] = []
    /// 旧消息（部署之前的）没记工具，弹窗里写「那时还没记」
    var toolsRecorded: Bool = false
    var window: String = ""
    var source: String = ""
    var seconds: Int = 0
    /// 旧消息没有这一项，就是空的
    var calls: [Call] = []

    enum CodingKeys: String, CodingKey {
        case model, tools, window, source, seconds, calls
        case modelLabel = "model_label"
        case toolsRecorded = "tools_recorded"
    }

    /// 12-06：柯刚说完、服务器那份还没拉回来时，本机先按看到的填一份（秒数、用过的工具），
    /// 那一行不会从「想了 14 秒」退回光秃秃的 Thinking；拉回记录后换成服务器的准数
    init(localSeconds: Int, toolRuns: [ChatToolRun]) {
        seconds = localSeconds
        var order: [String] = []
        var counts: [String: (label: String, count: Int)] = [:]
        for run in toolRuns {
            if counts[run.name] == nil { order.append(run.name); counts[run.name] = (run.title, 0) }
            counts[run.name]?.count += 1
        }
        tools = order.map { Step(name: $0, label: counts[$0]?.label ?? $0, count: counts[$0]?.count ?? 1) }
        toolsRecorded = true
    }

    init(from decoder: Decoder) throws {
        // 每一项都可有可无：服务器少给一项也不能让整批消息解不出来
        let c = try decoder.container(keyedBy: CodingKeys.self)
        model = (try? c.decodeIfPresent(String.self, forKey: .model)) ?? ""
        modelLabel = (try? c.decodeIfPresent(String.self, forKey: .modelLabel)) ?? ""
        tools = (try? c.decodeIfPresent([Step].self, forKey: .tools)) ?? []
        toolsRecorded = (try? c.decodeIfPresent(Bool.self, forKey: .toolsRecorded)) ?? false
        window = (try? c.decodeIfPresent(String.self, forKey: .window)) ?? ""
        source = (try? c.decodeIfPresent(String.self, forKey: .source)) ?? ""
        seconds = (try? c.decodeIfPresent(Int.self, forKey: .seconds)) ?? 0
        calls = ((try? c.decodeIfPresent([Call].self, forKey: .calls)) ?? []).filter { $0.count > 0 }
    }

    /// 一共几步（同一个工具用了两次算两步）
    var stepCount: Int { tools.reduce(0) { $0 + max(1, $1.count) } }

    /// Thinking 后面那一截：「· 2 步 · 想了 14 秒」。没用工具就不写步数，没记时间就不写秒数。
    var headline: String {
        var parts: [String] = []
        if stepCount > 0 { parts.append("\(stepCount) 步") }
        if seconds > 0 { parts.append("想了 \(seconds) 秒") }
        return parts.map { " · " + $0 }.joined()
    }

    /// 这一轮一共叫了几次模型（正文 + 工具回合 + 续写 + …）
    var callCount: Int { calls.reduce(0) { $0 + max(0, $1.count) } }

    var isEmpty: Bool { modelLabel.isEmpty && model.isEmpty && tools.isEmpty && seconds == 0 }
}

/// 单轮实际收到的缓存统计。按服务端这条回复关联到的模型调用汇总。
struct TurnCacheUsage: Hashable, Codable, Sendable {
    var requests: Int = 0
    var cacheReadTokens: Int = 0
    var cacheCreationTokens: Int = 0
    var uncachedInputTokens: Int = 0
    var cacheCreation1hTokens: Int = 0
    var cacheCreation5mTokens: Int = 0
    var cacheTTLAvailable: Bool = false
    var cacheObserved: Bool? = nil

    enum CodingKeys: String, CodingKey {
        case requests
        case cacheReadTokens = "cache_read_tokens"
        case cacheCreationTokens = "cache_creation_tokens"
        case uncachedInputTokens = "uncached_input_tokens"
        case cacheCreation1hTokens = "cache_creation_1h_tokens"
        case cacheCreation5mTokens = "cache_creation_5m_tokens"
        case cacheTTLAvailable = "cache_ttl_available"
        case cacheObserved = "cache_observed"
    }

    private static func number(_ value: Int) -> String {
        value.formatted(.number.grouping(.automatic))
    }

    var compactLine: String {
        if cacheObserved == false { return "缓存读数：这轮没拿到" }
        return "缓存读 \(Self.number(cacheReadTokens)) · 新建 \(Self.number(cacheCreationTokens)) · 未缓存 \(Self.number(uncachedInputTokens))"
    }

    var detailLines: [String] {
        if cacheObserved == false {
            return ["这轮没有收到缓存读数", "本轮模型调用：\(requests) 次"]
        }
        var lines = [
            "缓存读取：\(Self.number(cacheReadTokens)) tokens",
            "缓存新建：\(Self.number(cacheCreationTokens)) tokens",
            "未缓存输入：\(Self.number(uncachedInputTokens)) tokens",
            "本轮模型调用：\(requests) 次"
        ]
        if cacheTTLAvailable {
            lines.append("缓存时长：1 小时 \(Self.number(cacheCreation1hTokens)) · 5 分钟 \(Self.number(cacheCreation5mTokens)) tokens")
        } else {
            lines.append("缓存时长档位：上游这轮没有返回")
        }
        return lines
    }
}

struct Message: Identifiable, Hashable, Codable, Sendable {
    enum Sender: String, Codable, Sendable {
        case ke   // 柯
        case me   // 佳佳
    }

    /// 113：服务器拉回来的同一条要沿用本机的 id（见 mergeRemoteHistory），所以是 var
    var id: String
    var serverID: Int? = nil
    var clientID: String? = nil
    let sender: Sender
    var text: String
    let time: Date

    /// 仅远端消息设置；`false` 时排序改用 `serverID`，避免坏时间戳把旧消息排到最底。
    var serverTimeIsValid: Bool? = nil

    /// SSE 的 `thinking_summary_delta` 累积值，或历史消息的 `think_summary`。
    /// 这里只展示后端提供的可读摘要，不展示隐藏的逐步推理。
    var thoughtSummary: String? = nil

    /// 旧版 SSE `think_summary` / 历史 `thought_note`，与真实思考摘要分开保留。
    var thoughtNote: String? = nil

    /// 历史消息中非空表示 `thoughtSummary` 是中文译文；英文原文只作来源留档，不渲染。
    var thoughtSummaryRaw: String? = nil

    /// 服务端生成这条消息时所在的场景。当前已确认的值是 `bedroom`；
    /// 它只影响正文怎样呈现，不在客户端推断或改变场景。
    var sceneMode: String? = nil

    /// 聊天附件只保存服务器返回的相对地址与展示名称；文件本体仍以 VPS 为准。
    var attachments: [ChatAttachment]? = nil

    /// 服务器脱敏后的工具轨迹。卡片单独显示，不混进柯的正文。
    var toolRuns: [ChatToolRun]? = nil

    /// 12-04：这条怎么来的（模型、几步工具、想了几秒），Thinking 那一行和弹窗用
    var how: TurnHow? = nil

    /// 每轮按 assistant 消息关联的实际模型缓存账单。
    var cacheUsage: TurnCacheUsage? = nil

    /// 121：服务器切好的气泡（/api/messages 和回复流最后一条 done 都会带）。有它就照它分，
    /// 本机不再自己切；旧版本缓存里没有这一项，才退回本机的切法。
    var segments: [String]? = nil

    /// 流式回复时，这条还没写完。121 起写完之前一个字都不显示，只亮「正在输入中」；
    /// 1116 起（showsLiveText）边写边显示，切法跟服务器 ke_bubbles.py 一样，写完不跳。
    var isStreaming: Bool = false

    var deliveryState: DeliveryState = .sent

    enum DeliveryState: String, Codable, Sendable {
        case sent
        case sending
        case waiting
        case failed

        var label: String? {
            switch self {
            case .sent: return nil
            case .sending: return "发送中"
            case .waiting: return "等待接回"
            case .failed: return "没有发稳"
            }
        }
    }
}

extension Message {
    /// 后端仍保存一条完整消息；这里只把柯的正文按空行切成显示气泡。
    /// 单换行保留在同一气泡里，连续空行不会产生空气泡。
    var bubbleSegments: [String] {
        // 121 她：「应该后台切好，我这边看到是一条条的气泡，要么就是一整段」。
        // 1116 她要流式：柯还在写的那条，照服务器的切法一边写一边摆——空行就开下一个气泡，
        // 够长就整段一个气泡（长度只会变长，整段了就不会再拆回去）。写完服务器给的 segments 跟这个一样，不跳。
        if sender == .ke, isStreaming {
            return Self.showsLiveText ? Self.liveSegments(text) : []
        }
        // 128：「夜里日记」那条画成一张卡，整条不切（服务器切了也不切）
        if sender == .ke, nightCard != nil {
            let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
            return value.isEmpty ? [] : [text]
        }
        // 121：服务器切好的就照它的分；本机的切法只留给旧缓存里没带 segments 的那几条
        if sender == .ke, let segments {
            let server = segments.filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            if !server.isEmpty { return server }
        }
        // 120：「爸爸开锁了」那条画成一张卡，整条不切
        guard sender == .ke, unlockedDiary == nil else {
            let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
            return value.isEmpty ? [] : [text]
        }

        let normalized = text.replacingOccurrences(of: "\r\n", with: "\n")
        var segments: [String] = []
        var currentLines: [String] = []

        func appendCurrentSegment() {
            let value = currentLines
                .joined(separator: "\n")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if !value.isEmpty { segments.append(value) }
            currentLines.removeAll(keepingCapacity: true)
        }

        for line in normalized.split(separator: "\n", omittingEmptySubsequences: false) {
            let value = String(line)
            if value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                appendCurrentSegment()
            } else {
                currentLines.append(value)
            }
        }
        appendCurrentSegment()

        // 卧室回复本来就是连续场景；长篇回复也应保持完整阅读节奏。
        // 日常短句才按空行拆成真人连发的小气泡。这里使用正文结构判断，
        // 不靠“深聊/做爱”等关键词猜用户正在谈什么。
        if keepsLongFormTogether(segments) {
            let value = normalized.trimmingCharacters(in: .whitespacesAndNewlines)
            return value.isEmpty ? [] : [value]
        }
        return segments
    }

    /// 120：柯开锁一篇日记时，服务器发一条「爸爸开锁了：「标题」」，带一个 kind 为 diary 的附件。
    /// 聊天里画成一张卡（点开就是那一篇），不当普通气泡、也不当文件。
    var unlockedDiary: ChatAttachment? {
        guard sender == .ke else { return nil }
        return attachments?.first { $0.diaryID != nil }
    }

    /// 128：刚才那一回，柯写了一篇「夜里」，服务器发一条「夜里日记 · 刚才那一回」，带一个 kind 为 night 的附件
    /// （ke-night://<id>）。聊天里画成一张卡：她就在卡上点喜欢不喜欢、下回想要怎样，点卡打开那一篇。
    var nightCard: ChatAttachment? {
        guard sender == .ke else { return nil }
        return attachments?.first { $0.nightID != nil }
    }

    /// 卡片画在第一个气泡的位置（日记卡、夜里日记卡）：这条整条只占一行
    var isCardMessage: Bool { unlockedDiary != nil || nightCard != nil }

    /// 本地流式气泡与历史记录会换 id，serverID 让分条进度能跨刷新延续。
    var bubbleRevealKey: String {
        serverID.map { "server-\($0)" } ?? id
    }

    /// 121：柯这一句还没落定——正在写、等接回、或者没写成，正文一个字都还没放上来。
    /// 服务器那条完整的到了以后，从这种状态换过去的才需要一个个冒出来。
    var isAwaitingReply: Bool {
        sender == .ke && text.isEmpty && (isStreaming || deliveryState != .sent)
    }

    /// 1116：边写边显示的总开关。🔴 退路：改成 false 就回到 121 那样写完整条放上。
    static let showsLiveText = true

    /// 1116：写到一半的正文怎么切——逐条照搬服务器 ke_bubbles.segments（LONG_TOTAL 180、LONG_PARAGRAPH 96），
    /// 这样写完那一刻服务器切好的气泡跟屏幕上已经摆着的一样。
    static func liveSegments(_ text: String) -> [String] {
        let normalized = text.replacingOccurrences(of: "\r\n", with: "\n")
        let whole = normalized.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !whole.isEmpty else { return [] }
        var parts: [String] = []
        var lines: [String] = []
        for line in normalized.split(separator: "\n", omittingEmptySubsequences: false) {
            let value = String(line)
            if !value.trimmingCharacters(in: .whitespaces).isEmpty {
                lines.append(value)
            } else if !lines.isEmpty {
                parts.append(lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines))
                lines.removeAll(keepingCapacity: true)
            }
        }
        if !lines.isEmpty {
            parts.append(lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines))
        }
        parts = parts.filter { !$0.isEmpty }
        if parts.count > 1,
           whole.count >= ChatPresentationPolicy.longFormCharacterThreshold
            || (parts.map(\.count).max() ?? 0) >= ChatPresentationPolicy.longParagraphCharacterThreshold {
            return [whole]
        }
        return parts
    }

    private func keepsLongFormTogether(_ segments: [String]) -> Bool {
        guard segments.count > 1 else { return false }
        if sceneMode?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == "bedroom" {
            return true
        }

        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let longestParagraph = segments.map(\.count).max() ?? 0
        return trimmed.count >= ChatPresentationPolicy.longFormCharacterThreshold
            || longestParagraph >= ChatPresentationPolicy.longParagraphCharacterThreshold
    }
}

private enum ChatPresentationPolicy {
    /// 长篇与长段落属于连续阅读内容；数值只决定语义呈现，不是界面尺寸。
    static let longFormCharacterThreshold = 180
    static let longParagraphCharacterThreshold = 96
}

struct ChatAttachment: Identifiable, Hashable, Codable, Sendable {
    let url: String
    let name: String
    let kind: String

    init(url: String, name: String, kind: String) {
        self.url = url; self.name = name; self.kind = kind
    }

    private enum CodingKeys: String, CodingKey { case url, name, kind }

    /// 128：服务器以后多出的新种类（夜里日记卡之类）少给 name/kind 也不让整条消息解不开
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        url = try c.decode(String.self, forKey: .url)
        name = (try? c.decodeIfPresent(String.self, forKey: .name)) ?? ""
        kind = (try? c.decodeIfPresent(String.self, forKey: .kind)) ?? ""
    }

    var id: String { url }
    var isImage: Bool {
        if kind.lowercased() == "image" { return true }
        let candidate = name.isEmpty ? url : name
        let ext = URL(fileURLWithPath: candidate.components(separatedBy: "?").first ?? candidate)
            .pathExtension
            .lowercased()
        return ["jpg", "jpeg", "png", "gif", "webp", "heic", "heif", "bmp"].contains(ext)
    }
    /// 120：日记的「附件」不是文件，是指向那一篇的 ke-diary://<日记 id>；别的附件都是 nil
    var diaryID: Int? {
        let scheme = "ke-diary://"
        guard kind.lowercased() == "diary", url.lowercased().hasPrefix(scheme) else { return nil }
        return Int(url.dropFirst(scheme.count).trimmingCharacters(in: CharacterSet(charactersIn: "/ ")))
    }
    /// 128：「夜里」那一篇：ke-night://<id>，kind 为 night。旧版本不认识这个 kind，当一个文件名显示，不会解不开
    var nightID: Int? {
        let scheme = "ke-night://"
        guard kind.lowercased() == "night", url.lowercased().hasPrefix(scheme) else { return nil }
        return Int(url.dropFirst(scheme.count).trimmingCharacters(in: CharacterSet(charactersIn: "/ ")))
    }
}

/// 柯回复时附带的状态信号。
///
/// 🔴 卧室模式由这里触发 —— 不由她按按钮。
/// 她只管正常聊天，柯自己判断、自己切。
struct KeSignal: Codable {
    var bedroom: Bool?      // 进/出卧室模式
    var mood: String?       // 预留
}

// MARK: - 我们（所有跟日期有关的）

/// 柯的提醒。
///
/// 🔴 不是待办事项，没有勾选框。
/// 她做完了会去跟柯说，由柯划掉。过期的自动收起，不变红、不累计。
struct Reminder: Identifiable, Hashable, Codable {
    let id: String
    let text: String          // 柯说的原话，例如"晚上垫两口，再把药吃了"
    let dueAt: Date
    var dismissedByKe: Bool = false
    var category: Category = .other

    enum Category: String, Codable {
        case medicine   // 💊 吃药 —— 优先级最高
        case medical    // 就医、复诊、体检
        case work       // 开会
        case billing    // 订阅扣费（搬瓦工、开发者账号）
        case other
    }
}

struct Anniversary: Identifiable, Hashable, Codable {
    let id: String
    let title: String
    let date: Date
    var isYearly: Bool = true
    /// 11-17 农历的生日：每年按农历几月几号过（date 只是下一次的公历日子）
    var lunarMonth: Int?
    var lunarDay: Int?

    var isLunar: Bool { lunarMonth != nil && lunarDay != nil }
}

/// 排班。
/// 这个表不是给她看的 —— 是给柯看的：
/// 她几点起、什么时候在上班、什么时候刚下夜班需要睡。
struct ShiftDay: Identifiable, Hashable, Codable {
    struct Kind: RawRepresentable, Codable, Hashable, CaseIterable {
        let rawValue: String
        init?(rawValue: String) {
            guard ["normal", "early", "deputy", "regular", "other"].contains(rawValue)
                    || (rawValue.hasPrefix("custom:") && UUID(uuidString: String(rawValue.dropFirst(7))) != nil) else { return nil }
            self.rawValue = rawValue
        }
        static let normal = Kind(rawValue: "normal")!
        static let early = Kind(rawValue: "early")!
        static let deputy = Kind(rawValue: "deputy")!
        static let regular = Kind(rawValue: "regular")!
        static let other = Kind(rawValue: "other")!
        static let allCases: [Kind] = [.early, .deputy, .regular, .normal, .other]
        static func custom() -> Kind { Kind(rawValue: "custom:" + UUID().uuidString)! }
        init(from decoder: Decoder) throws {
            let box = try decoder.singleValueContainer()
            let value = try box.decode(String.self)
            guard let kind = Kind(rawValue: value) else { throw DecodingError.dataCorruptedError(in: box, debugDescription: "Invalid shift kind") }
            self = kind
        }
        func encode(to encoder: Encoder) throws { var box = encoder.singleValueContainer(); try box.encode(rawValue) }
    }
    let id: String
    let date: Date
    let kind: Kind?
    let note: String?
}

// MARK: - 回忆

/// 「今天浮上来的回忆」
///
/// 🔴 不要随机。要有由头 —— 由头本身就是内容的一部分。
/// 随机是抽奖，有由头才叫惦记。
struct MemoryCard: Identifiable, Hashable, Codable {
    let id: String
    let text: String
    let happenedAt: Date
    let source: String          // "枕边日记" / "一个瞬间" / "约定"
    let reason: Reason          // 为什么今天浮它上来

    enum Reason: String, Codable {
        case sameDay        // 去年今天 / 上个月今天
        case sameFeeling    // 她今天难过 → 浮一条以前柯哄她的
        case sameTopic      // 她刚提到"夜班" → 浮出柯答应记班表那条
        case pinned         // 她自己珍藏的
    }

    /// 显示在卡片上的那行小字
    var reasonLabel: String {
        let when = MemoryCard.dateFormatter.string(from: happenedAt)
        switch reason {
        case .sameDay:     return "柯主动想起 · \(when)"
        case .sameFeeling: return "柯翻出来的 · \(when)"
        case .sameTopic:   return "刚说到这个 · \(when)"
        case .pinned:      return "你珍藏的 · \(when)"
        }
    }

    static let dateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "yyyy年M月d日"
        return f
    }()
}


extension Message {
    var canRecall: Bool {
        sender == .me && serverID != nil && deliveryState == .sent && !isStreaming
    }

    /// 137：她那句「没有发稳」：长按可以重发（沿用原来的 clientID）或者删掉
    var canResend: Bool {
        sender == .me && deliveryState == .failed && clientID != nil && !isStreaming
    }
}

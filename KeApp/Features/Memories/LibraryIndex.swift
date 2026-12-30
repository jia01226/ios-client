import Foundation

/// A transient index over the caller's visible flowers. Keep the source and its
/// identity intact, including uncertain entries. The view owns visibility and order.
enum LibraryIndex {
    static func build(_ flowers: [MemoryFlower]) -> [LibraryCard] {
        flowers.map { flower in
            let pieces = split(flower.body, written: day(flower.written_at))
            let event = day(flower.occurred_at)
            let entry = classify(flower, pieces: pieces)
            return LibraryCard(
                flower: flower, layer: entry.layer, subject: entry.subject,
                pieces: pieces, latest: pieces.last?.day ?? "", eventDay: event,
                files: entry.files, preference: entry.preference
            )
        }
    }

    // These are civil dates already in the source's calendar, not instants in
    // the device's time zone. An absent writing date never borrows an event year.
    private static func valid(year: Int?, month: Int, day: Int) -> Bool {
        guard (1...12).contains(month), day > 0 else { return false }
        if let y = year, !(1...9999).contains(y) { return false }
        let leap = year.map { $0 % 4 == 0 && ($0 % 100 != 0 || $0 % 400 == 0) } ?? true
        let length = [31, leap ? 29 : 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]
        return day <= length[month - 1]
    }

    private static func day(_ stamp: String?) -> String {
        guard let stamp else { return "" }
        let s = stamp.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let match = stampPattern.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)),
              let range = Range(match.range, in: s) else { return "" }
        let value = String(s[range])
        let fields = value.split(separator: "-").compactMap { Int($0) }
        guard fields.count == 3, valid(year: fields[0], month: fields[1], day: fields[2]) else { return "" }
        return value
    }

    private static let stampPattern = try! NSRegularExpression(pattern: #"^[0-9]{4}-[0-9]{2}-[0-9]{2}(?=$|T|\s)"#)
    private static let marker = try! NSRegularExpression(pattern: #"(?m)^[ \t　]*([0-9]{2})-([0-9]{2})[ \t　]+后来[：:][ \t　]*"#)

    private static func split(_ text: String, written: String) -> [LibraryPiece] {
        let matches = marker.matches(in: text, range: NSRange(text.startIndex..., in: text))
        var pieces: [LibraryPiece] = []
        var start = text.startIndex
        var current = written
        for (index, match) in matches.enumerated() {
            guard let mark = Range(match.range, in: text),
                  let m = Range(match.range(at: 1), in: text), let month = Int(text[m]),
                  let d = Range(match.range(at: 2), in: text), let date = Int(text[d]) else { continue }
            // Invalid dates and empty markers stay in the original text. An empty
            // marker must not advance "last updated" or consume the next entry.
            let end = index + 1 < matches.count
                ? Range(matches[index + 1].range, in: text)?.lowerBound ?? text.endIndex
                : text.endIndex
            guard text[mark.upperBound..<end].contains(where: { !$0.isWhitespace }) else { continue }
            let monthDay = String(text[m.lowerBound..<d.upperBound])
            let year = Int(current.prefix(4)).map { $0 + (monthDay < current.suffix(5) ? 1 : 0) }
            guard valid(year: year, month: month, day: date) else { continue }
            pieces.append(LibraryPiece(id: pieces.count, day: current,
                                       text: text[start..<mark.lowerBound].trimmingCharacters(in: .whitespacesAndNewlines)))
            current = year.map { String(format: "%04d-", $0) + monthDay } ?? ""
            start = mark.upperBound
        }
        pieces.append(LibraryPiece(id: pieces.count, day: current,
                                   text: text[start...].trimmingCharacters(in: .whitespacesAndNewlines)))
        return pieces
    }

    private struct Entry {
        let layer: LibraryLayer
        let subject: LibrarySubject
        let files: [LibraryFile]
        let preference: String?

        static let unfiled = Entry(layer: .hold, subject: .unfiled, files: [], preference: nil)
    }

    private static func classify(_ flower: MemoryFlower, pieces: [LibraryPiece]) -> Entry {
        let group = flower.group ?? ""
        let category = flower.category
        guard !flower.draft, !guess.matches(flower.certainty) else { return .unfiled }
        let head = flower.title + "\n" + category
        let change = flower.changed ?? ""
        let text = [head, flower.body, change].joined(separator: "\n")
        let medicine = medication.matches(text)
        let shifts = shift.matches(text)
        let important = occasion.matches(head) || namedDate.matches(flower.body)
        let agreement = !unconfirmed.matches(text) &&
            (category == "约定" || group == "说好的" || promise.matches(text))
        let preference = taste.matches(text)
        let subject = topic(flower.title) ?? topic(category) ?? topic(group) ?? topic(flower.body)
        guard let subject else { return .unfiled }

        let layer: LibraryLayer
        if foundation.matches(head) ||
            ((occasion.matches(head) || boundary.matches(flower.title) || biography.matches(flower.title))
                && !episode.matches(flower.title)) {
            layer = .fixed
        } else if episode.matches(flower.title) || flower.state == "fallen" {
            layer = .event
        } else if boundary.matches(flower.body), !episode.matches(flower.body), !ongoing.matches(flower.title) {
            layer = .fixed
        } else if pieces.count > 1 || !change.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    || ongoing.matches(head) || (shifts && !episode.matches(flower.body))
                    || subject == .taste || agreement {
            layer = .state
        } else if foundation.matches(flower.body) && !episode.matches(flower.body) {
            layer = .fixed
        } else {
            layer = .event
        }

        // Shortcuts can overlap. A medication match is a source to review,
        // including past and stopped use, never evidence of current treatment.
        var files: [LibraryFile] = []
        if medicine { files.append(.medicine) }
        if subject == .health || medicine || health.matches(head) { files.append(.health) }
        if agreement { files.append(.promises) }
        if preference { files.append(.likes) }
        if shifts { files.append(.shifts) }
        if important { files.append(.dates) }
        let span = preference ? duration(flower, pieces: pieces) : nil
        return Entry(layer: layer, subject: subject, files: files, preference: span)
    }

    private static func topic(_ s: String) -> LibrarySubject? {
        if medication.matches(s) || health.matches(s) { return .health }
        // A family relationship is biographical even though it contains “关系”.
        if biography.matches(s) || s.contains("家庭关系") || s.contains("亲属关系") { return .story }
        if promise.matches(s) || together.matches(s) || boundary.matches(s) { return .together }
        if taste.matches(s) { return .taste }
        if shift.matches(s) || daily.matches(s) { return .daily }
        if story.matches(s) || occasion.matches(s) { return .story }
        return nil
    }

    private static func duration(_ flower: MemoryFlower, pieces: [LibraryPiece]) -> String {
        if uncertain.matches(flower.certainty) { return "待确认" }
        let change = flower.changed ?? ""
        let evidence = pieces.reversed().first { taste.matches($0.text) || recent.matches($0.text) }
        let clue = change.isEmpty ? (evidence?.text ?? flower.title) : change
        if uncertain.matches(clue) { return "待确认" }
        if recent.matches(clue) || recent.matches(flower.title) { return "最近" }
        if enduring.matches(clue) || enduring.matches(flower.title) { return "长期" }
        if episode.matches(clue) || flower.state == "fallen" { return "待确认" }
        return taste.matches(flower.title) || flower.category == "喜好" ? "长期" : "待确认"
    }

    // Generic language cues only. Never match identifiers, quotes, individual
    // names or a particular catalogue snapshot. Compile once per process.
    private struct Cue {
        private let regex: NSRegularExpression
        init(_ pattern: String) { regex = try! NSRegularExpression(pattern: pattern) }
        func matches(_ s: String) -> Bool {
            regex.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)) != nil
        }
    }

    private static let medication = Cue("药单|用药|服药|吃药|药物|处方|开药|停药|换药|调药|配药|取药|加药|减药|药量|剂量|药盒|药品|药袋|药名|药片|药效|漏服|停服|药方|睡前药|饭后药|副作用|药已停|药已经停|药停了")
    private static let health = Cue("身体|健康|医疗|身高|病史|病历|就诊|看病|住院|出院|就医|复诊|体检|症状|不舒服|头疼|头痛|发烧|睡眠|失眠|过敏|体重|心率|经期|生理期|心理|情绪|运动|健身|锻炼|跑步|就诊记录|进食|催吐")
    private static let promise = Cue("约定|说好的|说好了|答应|拉钩|承诺|约好")
    private static let unconfirmed = Cue("没.{0,3}答应|未.{0,3}答应|没.{0,3}约好|不算约定|还没说好|只是建议")
    private static let together = Cue("关系|恋爱|我们之间|相处|彼此|陪伴|亲密时刻|难过的夜里|他学会的|说话方式|称呼|沟通|边界|底线|原则|默契")
    private static let taste = Cue("喜好|偏好|爱好|口味|习惯|偏爱|喜欢|讨厌|爱吃|爱喝|忌口|想试试|想尝试")
    private static let shift = Cue("班表|排班|早班|晚班|中班|夜班|白班|倒班|轮班|副班|值班|调班|换班|休班|调休|作息|上班时间|下班时间|上下班")
    private static let daily = Cue("生活|日常|工作|通勤|职业|居家|家居|以后的家|买房|看房|装修|出行|旅行|购物|财务|开销|饮食|吃饭|早餐|午餐|晚餐")
    private static let story = Cue("关于她|关于我|我的故事|人生|身份|个人资料|家人|家庭|亲属|父母|亲人|朋友|成长|童年|小时候|故乡|家乡|故里|求学|毕业|往事|回忆")
    private static let occasion = Cue("生日|纪念日|周年|重要日子|相识日|结婚日|节日")
    private static let namedDate = Cue("生日|纪念日|周年|相识日")
    private static let biography = Cue("亲属|家庭成员|家庭背景|家人|父亲|母亲|爸妈|父母|独生|兄弟姐妹|籍贯|老家|家乡|成长环境|毕业院校|出生地|人生经历")
    private static let boundary = Cue("边界|红线|禁忌|雷区|绝对不|永远不|任何时候都不|不允许|不能接受|明确禁止|严禁|无论如何都|最不能|不可触碰|长期约定|相处原则|相处规则")
    private static let foundation = Cue("身高|身份|出生|家庭关系|亲属关系|成长经历|童年|家乡|故乡|既往|病史|过敏史|长期边界|底线|原则|永久|固定习惯|基本资料")
    private static let ongoing = Cue("近况|最近|目前|当前|现在|这阵子|正在|变化|进展|计划|安排|打算|药单|用药|药量|睡眠|作息|体重|班表|习惯|爱好|喜好|口味|看房|装修|健身计划")
    private static let episode = Cue("那天|那晚|当天|昨天|昨晚|今天|今晚|这天|这次|那次|一次|当晚|当时|回顾|经历|经过|复诊|就诊|出院|住院|[0-9]{1,2}月[0-9]{1,2}[日号]")
    private static let guess = Cue("猜|待核实|未核实|不确定|待确认")
    private static let uncertain = Cue("猜|看出来|推测|可能|好像|未确认|不确定|说不准|不清楚|也许|很久没")
    private static let recent = Cue("最近|这阵子|暂时|这段时间|现在改|改成|转而|开始喜欢|不再喜欢|以前.{0,18}现在|想试|想尝试|打算试|准备试")
    private static let enduring = Cue("一直|从小|长期|一贯|向来|平时|总是|每次|多年|习惯|始终")
}

import Foundation

/// 只做来源索引。不写回花园，不缓存个人内容，点开仍以原卡和原补记为准。
enum LibraryTraces {
    private struct Rule {
        let regex: NSRegularExpression
        init(_ pattern: String) {
            // 所有表达式都是编译时常量，绝不将卡片文字插入正则。
            regex = try! NSRegularExpression(pattern: pattern)
        }
        func matches(_ text: String) -> Bool {
            regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) != nil
        }
    }

    private struct Topic {
        let id: String
        let title: String
        let subject: LibrarySubject
        let icon: String
        let cue: Rule
        let done: Rule
        let facets: [Rule]

        init(_ id: String, _ title: String, _ subject: LibrarySubject, _ icon: String,
             _ cue: String, _ done: String, _ facets: [String] = []) {
            self.id = id
            self.title = title
            self.subject = subject
            self.icon = icon
            self.cue = Rule(cue)
            self.done = Rule(done)
            self.facets = facets.map(Rule.init)
        }
    }

    private static let topics: [Topic] = [
        Topic("eating", "催吐与冲动", .health, "heart.text.square",
              "催吐|抠吐|诱导呕吐|故意让自己吐|进食冲动",
              "催吐了|抠吐了|有(?:过)?(?:催吐|抠吐)行为|催了吐|抠了吐|诱导了呕吐|故意让自己吐了|(?:还是|确实|又去|已经|再次|主动去|没忍住去|进行了|发生了)(?:催吐|抠吐)"),
        Topic("visits", "复诊与调药", .health, "cross.case",
              "复诊|复查|门诊|调药|换药|处方|药单|药方|加药|减药|停药|用药调整|调整用药",
              "复诊(?:了|回来|结束|完|后)|复查(?:了|完|后)|看完医生|开了新方|(?:调|换|停|减|加)了药|(?:换药|停药|调药|减药|加药)了|医生.{0,8}(?:加了|开了|调整了|停了)",
              ["复诊|复查|门诊", "停药|停用", "用药|药单|处方"]),
        Topic("fitness", "运动与健身", .health, "figure.run",
              "运动|健身|锻炼|私教|有氧|跑步|慢跑|跳绳|游泳|瑜伽|普拉提|骑行|爬山|力量训练|健走|快走|散步|跳操|慢走|爬楼训练",
              "(?:运动|健身|跑步|骑行|锻炼|游泳|上课)(?:了|完|后|回来)|练完|跑完|刚跑|打完球|上完课|散步(?:回来|了|完)|去散了步|上了.{0,5}私教课|去了.{0,4}健身|刚从.{0,5}健身房回来",
              ["私教|课时", "跑步|慢跑", "骑行", "游泳", "瑜伽|普拉提"]),
        Topic("shifts", "班表与作息", .daily, "clock",
              "班表|排班|早班|白班|中班|晚班|夜班|副班|倒班|换班|轮班|调班|调休|休班|值班|作息|上下班|上班时间|早睡早起|上班|下班|加班|调岗|休假|通宵班",
              "到岗了|下了班|上完班|刚下班|刚上班|上了.{0,3}班|发了班表|排好了班|班表出来了|值班表发了|(?:今天|当天)(?:是|上|排了)?(?:早班|晚班|副班|夜班)|值了.{0,2}班|(?:早班|晚班|夜班|白班)结束|换完班|换了班|下班了|值完班",
              ["早班", "晚班|夜班", "调休|休班", "倒班|调班|换班"]),
        Topic("home", "看房与新家", .daily, "house",
              "看房|选房|看了房|看了.{0,4}(?:房|楼盘)|新家|新房|买房|购房|房贷|房子|楼盘|售楼|户型|交房|收房|验房|装修|搬家|租房|样板间|样板房|首付",
              "看房(?:了|回来|后)|去看了.{0,6}(?:房|楼盘)|看了.{0,4}(?:房|楼盘)|买了.{0,4}房|签了.{0,5}合同|已经签约|交了首付|搬进了|搬了家|验完房|收房了",
              ["户型|看房|楼盘|看了房", "签约|首付|房贷", "装修|搬家|入住"]),
        Topic("dates", "我们的纪念日", .together, "calendar",
              "纪念日|周年|生日|定情|结婚|订婚|求婚|交往日|在一起的第|相恋|初见|初遇|初识|第一次见面|相识|相遇|认识的日子|在一起的日子|在一起.{0,6}(?:天|年|个月)|领证日",
              "(?:是|过|庆祝).{0,8}(?:生日|纪念日|周年)|生日是|相识了|认识了彼此|第一次见到了|过了.{0,6}(?:生日|纪念日)|一起庆祝了|收到.{0,4}生日礼物|正式在一起了|领证了",
              ["生日", "纪念日|周年", "相识|相遇|初见|初识"])
    ]

    private enum Kind: String {
        case happened = "发生", progress = "进展", feeling = "感受"
        case review = "回顾", plan = "计划", mention = "提及"
    }

    private struct Passage {
        let day: String
        let text: String
        let recordOnly: Bool
    }

    // 只给句中确切日期定年。补记本身的写入日不是它所讲的那一天。
    private static let datePattern = Rule(#"(?<![0-9./-])(?:(?:([0-9]{4})[年./-])?([0-9]{1,2})[月./-]([0-9]{1,2})(?:日|号)?(?![0-9])|([0-9]{1,2})[日号](?![楼线车]))"#)
    private static let sentenceEnd = CharacterSet(charactersIn: "。！？!?；;\n")
    private static let joint = Rule("都(?:有|曾|又|去|分别|自己|主动)?|两次|两天|各自|分别|各一次|先后")
    private static let verbBeforeNextDay = Rule("了|没有|没去|忍住|没忍住|想吐|催吐|抠吐|打算|计划|担心|不敢|冲动|准备|不想|之后|后来")
    private static let timeRange = Rule("^(?:到|至|—|～|~|-)$")

    private static func validDay(_ year: Int, _ month: Int, _ day: Int) -> String? {
        guard year > 0, year <= 9999, (1...12).contains(month), day > 0 else { return nil }
        let leap = year.isMultiple(of: 4) && (!year.isMultiple(of: 100) || year.isMultiple(of: 400))
        let maxDay = [31, leap ? 29 : 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31][month - 1]
        guard day <= maxDay else { return nil }
        return String(format: "%04d-%02d-%02d", year, month, day)
    }

    private static func normalized(_ day: String) -> String? {
        let parts = day.prefix(10).split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        return validDay(parts[0], parts[1], parts[2])
    }

    private static func passages(_ piece: LibraryPiece, event: String?) -> [Passage] {
        let text = piece.text.trimmingCharacters(in: .whitespacesAndNewlines)
        let recordDay = normalized(piece.day)
        let eventDay = piece.id == 0 ? event : nil
        let fallback = eventDay ?? recordDay ?? ""
        let refYear = Int(fallback.prefix(4))
        let refMonth = Int(fallback.dropFirst(5).prefix(2))
        let source = text as NSString
        var marks: [(range: NSRange, day: String, year: Int, month: Int)] = []
        for m in datePattern.regex.matches(in: text, range: NSRange(location: 0, length: source.length)) {
            func number(_ i: Int) -> Int? {
                let range = m.range(at: i)
                return range.location == NSNotFound ? nil : Int(source.substring(with: range))
            }
            var month = number(2)
            var year = number(1) ?? refYear
            if month == nil {
                guard let last = marks.last else { continue }
                let gap = NSRange(location: NSMaxRange(last.range), length: m.range.location - NSMaxRange(last.range))
                guard gap.length < 40, source.substring(with: gap).rangeOfCharacter(from: sentenceEnd) == nil else { continue }
                month = last.month
                year = last.year
            } else if number(1) == nil, let refMonth, let refYear, let month, month - refMonth > 6 {
                year = refYear - 1
            }
            guard let year, let month, let d = number(3) ?? number(4),
                  let day = validDay(year, month, d) else { continue }
            marks.append((m.range, day, year, month))
        }
        var result: [Passage] = []
        func add(_ s: String, explicit: String? = nil) {
            let clean = s.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !clean.isEmpty else { return }
            result.append(Passage(day: explicit ?? fallback, text: clean,
                                  recordOnly: explicit == nil && eventDay == nil))
        }
        guard let first = marks.first else {
            add(text)
            return result
        }
        let prefix = source.substring(to: first.range.location)
        let sharedPrefix = prefix.count <= 24 && prefix.rangeOfCharacter(from: sentenceEnd) == nil
        if !sharedPrefix { add(prefix) }
        var index = 0
        while index < marks.count {
            let start = index == 0 && sharedPrefix ? 0 : marks[index].range.location
            var last = index
            // 相邻日期共用一个谓语时，保留同一句作为证据；一段时间范围不能算两次。
            while last + 1 < marks.count && last - index < 12 {
                let after = NSMaxRange(marks[last].range)
                let next = marks[last + 1].range.location
                guard next - after < 32 else { break }
                let gap = source.substring(with: NSRange(location: after, length: next - after))
                guard gap.rangeOfCharacter(from: sentenceEnd) == nil, !verbBeforeNextDay.matches(gap),
                      !timeRange.matches(gap.trimmingCharacters(in: .whitespaces)) else { break }
                last += 1
            }
            func end(_ i: Int) -> Int { i + 1 < marks.count ? marks[i + 1].range.location : source.length }
            if last != index {
                let tail = NSMaxRange(marks[last].range)
                let n = min(55, end(last) - tail)
                let predicate = source.substring(with: NSRange(location: tail, length: n)).components(separatedBy: sentenceEnd).first ?? ""
                if !joint.matches(predicate) { last = index }
            }
            let passage = source.substring(with: NSRange(location: start, length: end(last) - start))
            for mark in marks[index...last] { add(passage, explicit: mark.day) }
            index = last + 1
        }
        return result
    }

    private static let review = Rule("回顾|回忆|复盘|想起|记得|说起当时|提起(?:以前|上次|当初)|提到过|以前|从前|往事|曾经|早年|那时候|那次|之前的事|去年|旧事")
    private static let intent = Rule("打算|计划|想去|准备|下次|约好|约定|答应|考虑|等到|如果|要是|希望|还想|建议|明天|后天|改天|以后|下周|将要|还没决定|预约了")
    private static let feeling = Rule("担心|难受|焦虑|觉得|心里|纠结|怕|犹豫|紧张|反胃|恶心|失眠|困扰|高兴|开心|想念|期待|好累|不舒服|头晕|睡不着")
    private static let progress = Rule("已确认|已经改|换成|改成|改为|停用|取消了|办好了|办完了|确定了|选定了|完成了|终于|恢复了|坚持了|有进展")
    private static let uncertain = Rule("可能|不确定|是不是|记不清|有没有|是否|如果|要是|还没|没说|没去|没有|不是|没确认|差点|并未|假如|假设|万一|不代表|不等于|不能当|猜测|了吗|了没|了么|还想|大概|听说|？|\\?")
    private static let eatingUnclear = Rule("不是.{0,5}(?:抠吐|催吐)|并非.{0,4}(?:抠吐|催吐)|生理性(?:呕)?吐|没(?:有)?说.{0,6}(?:抠吐|催吐)|没提.{0,4}(?:抠吐|催吐)|未证实|(?:没说|没提|不代表|不等于).{0,16}没(?:有)?(?:抠|催|吐)")
    private static let eatingUrge = Rule("想吐|想.{0,4}(?:催吐|抠吐)|冲动|念头|怕胖|怕长胖|担心发胖|不敢吃|差点|险些")
    private static let eatingPlan = Rule("下次|约定|约好|答应|以后|先告诉|先说出来|准备|打算|计划|如果|要是")
    private static let eatingResisted = Rule("(?<!没)(?<!没有)(?<!不)(?<!没能)(?<!未)(?:忍住了|克制住了|抵住了)|没(?:有)?(?:再|去)?(?:抠吐|催吐|故意吐)|这次没吐")
    private static let eatingReport = Rule("承认.{0,12}(?:催吐|抠吐)|(?:催吐|抠吐).{0,8}习惯|习惯.{0,5}(?:催吐|抠吐)")
    private static let explicitVomit = Rule("(?:还是|确实|后来|没忍住|最后|主动)(?:去|又去|自己)?吐了")
    private static let notFact = Rule("(?:想|怕|担心|差点|几乎|不|没|别|不要|制止|不能|避免|停止|没有|忍住|假如|假设|打算|准备|建议|冲动|念头|万一|要是|如果|可能|是否|不再|再也不).{0,10}(?:催吐|抠吐|诱导呕吐|吐了)|(?:催吐|抠吐)(?:了)?(?:吗|么|没|过|的念头|的冲动)")
    private static let hypothetical = Rule("如果|要是|万一|假设|担心.{0,6}会|会不会|差一点|差点|害怕.{0,5}(?:会|又|发生)|别再|不要再|不确定|不知道|可能|没确认|未确认")
    private static let eatingDenial = Rule("没(?:有)?(?:再|去)?(?:抠吐|催吐)|没有吐|没吐|并非|不是(?:她|故意|主动)?(?:催吐|抠吐)")
    private static let commitment = Rule("答应|约好|约定|下次|先告诉|我会陪")
    private static let historical = Rule("当初|以前|旧事|回顾|曾经|过往|之前|说过|提过|记得")
    private static let continuation = Rule("又有.{0,3}(?:冲动|念头)|忍住了|又想吐|没再吐")
    private static let negatedAction = Rule("还没|没(?:有)?去|没有|不想|并未|取消|暂时不|没说|没确认|是否|不是|不能|还要|打算|计划|准备|如果|下次|想去|别再|等到")

    private static func eating(_ source: String, topic: Topic, titleOnly: Bool) -> Kind? {
        guard !eatingUnclear.matches(source) else { return nil }
        let recalled = review.matches(source)
        let planned = eatingPlan.matches(source)
        let urge = eatingUrge.matches(source)
        let resisted = eatingResisted.matches(source) && !hypothetical.matches(source)
        if recalled && !resisted { return .review }
        if !titleOnly {
            for sentence in source.components(separatedBy: sentenceEnd) {
                guard !hypothetical.matches(sentence), !review.matches(sentence),
                      !eatingDenial.matches(sentence), !eatingPlan.matches(sentence) else { continue }
                // 不能因上一小句说「想」而否定下一小句的明确结果，反之亦然。
                let clauses = sentence.components(separatedBy: CharacterSet(charactersIn: "，,：:"))
                if clauses.contains(where: { clause in
                    let check = clause.replacingOccurrences(of: "没忍住", with: "")
                    return topic.done.matches(clause) && !notFact.matches(check) && !uncertain.matches(check)
                }) { return .happened }
            }
            // 单纯呕吐或身体不适不是催吐。只有明确的行为说明才可把两句连起来。
            if let result = explicitVomit.regex.firstMatch(in: source, range: NSRange(source.startIndex..., in: source)),
               let range = Range(result.range, in: source), eatingReport.matches(source),
               !eatingDenial.matches(source), !resisted, !planned {
                let lead = String(source[..<range.upperBound])
                if !hypothetical.matches(lead), !uncertain.matches(lead) { return .happened }
            }
        }
        if resisted && !hypothetical.matches(source) { return .progress }
        if planned && (commitment.matches(source) || !urge) { return .plan }
        if urge || feeling.matches(source) { return .feeling }
        return titleOnly ? nil : .mention
    }

    private static func classify(_ source: String, for topic: Topic, titleOnly: Bool) -> Kind? {
        if topic.id == "eating" { return eating(source, topic: topic, titleOnly: titleOnly) }
        if review.matches(source) { return .review }
        if !titleOnly && !negatedAction.matches(source) && !uncertain.matches(source) {
            if topic.done.matches(source) && !intent.matches(source) { return .happened }
            if progress.matches(source) { return .progress }
        }
        if intent.matches(source) { return .plan }
        if feeling.matches(source) { return .feeling }
        return .mention
    }

    private struct Finding {
        let kind: Kind
        let text: String
    }

    private static let sentence = Rule(#"[^。！？!?；;\n]+[。！？!?；;\n]*"#)
    private static let shiftContext = Rule("班表|排班|早班|白班|中班|晚班|副班|夜班|换班|倒班|轮班|调班|调休|休班|值班|作息|请假|放假|休假|加班|早睡|早起|迟到|早退|到岗|打卡|准时|几点|点钟|[0-9一二两三四五六七八九十]点|[0-9]:[0-9]|上下班|[上下]班时间")
    private static let quotedQuestion = Rule("问.{0,12}(?:催吐|抠吐)|(?:催吐|抠吐)了?[？?]")

    private static func finding(in passage: Passage, for topic: Topic, titleOnly: Bool) -> Finding? {
        let text = passage.text
        let ranges = sentence.regex.matches(in: text, range: NSRange(text.startIndex..., in: text))
            .compactMap { Range($0.range, in: text) }
        let sentences = ranges.map { String(text[$0]) }
        guard var start = sentences.firstIndex(where: topic.cue.matches) ?? (titleOnly ? sentences.indices.first : nil) else {
            return nil
        }
        if topic.id == "eating", start > 0, eatingUrge.matches(sentences[start - 1]),
           !topic.done.matches(sentences[start]) { start -= 1 }
        let end = min(sentences.count, start + 2)
        // 原样保留连续片段，尤其不要把疑问句删去问号变成事实。
        let excerpt = String(text[ranges[start].lowerBound..<ranges[end - 1].upperBound])
        let window = topic.id == "eating" ? excerpt : sentences[start]
        guard var kind = classify(window, for: topic, titleOnly: titleOnly) else { return nil }
        if topic.id == "eating", kind == .happened, quotedQuestion.matches(sentences[start]) { kind = .mention }
        if topic.id == "shifts", !titleOnly, !shiftContext.matches(excerpt), kind != .happened { return nil }
        return Finding(kind: kind, text: excerpt.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    private struct Entry {
        let passage: Passage
        let finding: Finding
        let title: String
        var refs: [LibraryReference]
    }

    private static let morning = Rule("早上|早餐|早饭|上午")
    private static let midday = Rule("午餐|午饭|中午")
    private static let evening = Rule("晚餐|晚饭|夜里|晚上")
    private static let afternoon = Rule("下午")
    private static let clock = [morning, midday, afternoon, evening]

    private static func signature(_ topic: Topic, _ passage: Passage, _ found: Finding) -> String {
        let facet = topic.facets.firstIndex(where: { $0.matches(found.text) }) ?? -1
        let slot = clock.firstIndex(where: { $0.matches(found.text) }) ?? -1
        return "\(topic.id):\(passage.day):\(found.kind.rawValue):\(facet):\(slot)"
    }

    static func build(_ cards: [LibraryCard]) -> [LibraryTrace] {
        var entries: [String: [String: Entry]] = [:]
        for card in cards where card.layer != .hold && card.flower.isDrawable &&
            !card.flower.isFromMenu && !card.flower.draft {
            let title = card.flower.title.trimmingCharacters(in: .whitespacesAndNewlines)
            for piece in card.pieces where !piece.text.isEmpty {
                let subjects = topics.filter { $0.cue.matches(piece.text) || (piece.id == 0 && $0.cue.matches(title)) }
                guard !subjects.isEmpty else { continue }
                let spans = passages(piece, event: normalized(card.eventDay))
                let ref = LibraryReference(cardID: card.id, part: piece.id)
                for topic in subjects {
                    let titleOnly = !topic.cue.matches(piece.text) && spans.count == 1
                    for (index, span) in spans.enumerated() where !span.day.isEmpty {
                        let followUp = topic.id == "eating" && index > 0 && continuation.matches(span.text)
                            && topic.cue.matches(spans[index - 1].text)
                        guard var found = finding(in: span, for: topic, titleOnly: titleOnly || followUp) else { continue }
                        var anchor = span
                        // 回顾中列出的旧日期是证据的一部分，并非多次新发生。
                        if index > 0 && topic.id == "eating" && found.kind == .mention && historical.matches(piece.text) {
                            found = Finding(kind: .review, text: found.text)
                            anchor = Passage(day: spans[0].day, text: span.text, recordOnly: spans[0].recordOnly)
                        }
                        if card.flower.certainty.contains("猜") && found.kind == .happened {
                            found = Finding(kind: .mention, text: found.text)
                        }
                        let id = signature(topic, anchor, found)
                        var entry = Entry(passage: anchor, finding: found, title: title.isEmpty ? topic.title : title, refs: [ref])
                        if var old = entries[topic.id]?[id] {
                            if !old.refs.contains(ref) { old.refs.append(ref) }
                            if old.passage.recordOnly && !anchor.recordOnly {
                                entry.refs = old.refs
                            } else {
                                entry = old
                            }
                        }
                        entries[topic.id, default: [:]][id] = entry
                    }
                }
            }
        }
        return topics.map { topic in
            var points: [LibraryPoint] = []
            let rows = entries[topic.id] ?? [:]
            for (id, item) in rows {
                let point = LibraryPoint(id: id, day: item.passage.day, isRecordDate: item.passage.recordOnly,
                                         kind: item.finding.kind.rawValue, title: item.title, text: item.finding.text,
                                         refs: item.refs)
                points.append(point)
            }
            points.sort { a, b in a.day == b.day ? a.id < b.id : a.day > b.day }
            return LibraryTrace(id: topic.id, title: topic.title, subject: topic.subject, icon: topic.icon, points: points)
        }
    }
}

import SwiftUI

// 日历日按来源中的年月日展示，不经过时区换算。未知日期不放进已知月份。
private enum TraceDate {
    static func month(_ day: String) -> String {
        guard day.count == 10, day.prefix(4).allSatisfy(\.isNumber),
              let m = Int(day.dropFirst(5).prefix(2)), (1...12).contains(m),
              let d = Int(day.suffix(2)), (1...31).contains(d) else { return "" }
        return String(day.prefix(7))
    }

    static func heading(_ key: String) -> String {
        guard let m = Int(key.suffix(2)) else { return "日期未明" }
        return "\(key.prefix(4)) 年 \(m) 月"
    }

    static func label(_ day: String, year: Bool = false) -> String {
        let key = month(day)
        guard !key.isEmpty, let m = Int(key.suffix(2)), let d = Int(day.suffix(2)) else {
            return "日期未明"
        }
        return (year ? "\(key.prefix(4))年" : "") + "\(m)月\(d)日"
    }

    static func span(_ points: [LibraryPoint]) -> String {
        let days = points.map(\.day).filter { !month($0).isEmpty }
        guard let first = days.min(), let last = days.max() else { return "日期未明" }
        if first == last { return label(first, year: true) }
        let crossYear = first.prefix(4) != last.prefix(4)
        return label(first, year: crossYear) + " — " + label(last, year: crossYear)
    }
}

private extension Theme {
    var traceInk: Color { skin == .night ? pageAccent : KeColor.accentText }
    var traceMuted: Color { skin == .night ? pageColor.textSecondary : KeColor.inkSoft }
    var traceBorder: Color { skin == .night ? pageColor.textSecondary.opacity(0.5) : pageColor.separator }
}

struct LibraryTraceList: View {
    let traces: [LibraryTrace]
    let open: (String) -> Void

    @EnvironmentObject private var theme: Theme
    @State private var query = ""
    @FocusState private var searching: Bool

    private func matches(_ trace: LibraryTrace) -> Bool {
        guard !trace.points.isEmpty else { return false }
        let words = query.split(whereSeparator: \.isWhitespace)
        guard !words.isEmpty else { return true }
        let fields = [trace.title, trace.subject.rawValue] + trace.points.flatMap {
            [$0.title, $0.text, $0.kind, $0.day, TraceDate.label($0.day, year: true)]
        }
        let corpus = fields.joined(separator: "\n")
        return words.allSatisfy { corpus.localizedStandardContains(String($0)) }
    }

    var body: some View {
        let results = traces.filter(matches)
        ScrollView {
            LazyVStack(alignment: .leading, spacing: ImpressionStyle.margin) {
                searchField
                if results.isEmpty {
                    Text(query.isEmpty ? "还没有可查看的线索" : "没有匹配的线索")
                        .foregroundStyle(theme.traceMuted)
                        .frame(maxWidth: .infinity)
                        .padding(.top, ImpressionStyle.margin)
                }
                ForEach(LibrarySubject.allCases, id: \.self) { subject in
                    let group = results.filter { $0.subject == subject }
                    if !group.isEmpty {
                        VStack(alignment: .leading, spacing: theme.metric.gapXS) {
                            Text(subject.rawValue)
                                .font(ImpressionStyle.heading)
                                .accessibilityAddTraits(.isHeader)
                            ForEach(group) { trace in
                                row(trace)
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, theme.metric.gapL)
            .padding(.top, ImpressionStyle.gap)
            .padding(.bottom, ImpressionStyle.margin)
        }
        .scrollDismissesKeyboard(.interactively)
        .foregroundStyle(theme.pageColor.textPrimary)
    }

    private var searchField: some View {
        HStack(spacing: theme.metric.gapS) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(theme.traceMuted)
                .accessibilityHidden(true)
            TextField("搜索线索、关键词或日期", text: $query)
                .font(theme.font.body)
                .focused($searching)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.search)
                .onSubmit { searching = false }
                .accessibilityLabel("搜索线索、关键词或日期")
            if !query.isEmpty {
                Button {
                    query = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(theme.traceMuted)
                        .frame(width: theme.metric.touchTarget, height: theme.metric.touchTarget)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("清空搜索")
            }
        }
        .padding(.leading, ImpressionStyle.gap)
        .padding(.trailing, query.isEmpty ? ImpressionStyle.gap : 0)
        .frame(minHeight: theme.metric.touchTarget)
        .overlay {
            RoundedRectangle(cornerRadius: theme.metric.radiusChip, style: .continuous)
                .strokeBorder(theme.traceBorder, lineWidth: theme.metric.thinkingLineWidth)
        }
    }

    private func row(_ trace: LibraryTrace) -> some View {
        Button {
            searching = false
            open(trace.id)
        } label: {
            HStack(spacing: ImpressionStyle.gap) {
                Image(systemName: trace.icon)
                    .font(theme.font.attachmentIcon)
                    .foregroundStyle(theme.traceInk)
                    .frame(width: theme.metric.navArtworkSize, height: theme.metric.navArtworkSize)
                    .background(theme.pageAccent.opacity(0.14), in: Circle())
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: theme.metric.gapXS) {
                    Text(trace.title).font(theme.font.body.weight(.semibold))
                    Text(TraceDate.span(trace.points))
                        .font(theme.font.caption)
                        .foregroundStyle(theme.traceMuted)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                Text("\(trace.points.count) 节点")
                    .font(theme.font.caption)
                    .foregroundStyle(theme.traceMuted)
                    .fixedSize()
                Image(systemName: "chevron.right")
                    .font(theme.font.disclosureIcon)
                    .foregroundStyle(theme.traceMuted)
                    .accessibilityHidden(true)
            }
            .padding(.vertical, ImpressionStyle.gap)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("library-trace-" + trace.id)
    }
}

// 每次都从可见来源重算。任一段被回收时，不能通过另一张来源卡继续显示合并摘要。
private struct TraceRows {
    let points: [LibraryPoint]
    let months: [String]
    let kinds: [String]

    init(trace: LibraryTrace, cards: [String: LibraryCard], latestFirst: Bool) {
        let live = trace.points.filter { point in
            !point.refs.isEmpty && point.refs.allSatisfy { ref in
                guard let card = cards[ref.cardID], card.layer != .hold else { return false }
                return card.pieces.contains { $0.id == ref.part }
            }
        }
        points = live.sorted { lhs, rhs in
            let a = TraceDate.month(lhs.day)
            let b = TraceDate.month(rhs.day)
            if a.isEmpty || b.isEmpty { return !a.isEmpty }
            return latestFirst ? lhs.day > rhs.day : lhs.day < rhs.day
        }
        var monthsSeen = Set<String>()
        months = points.map { TraceDate.month($0.day) }.filter { monthsSeen.insert($0).inserted }
        var kindsSeen = Set<String>()
        kinds = live.map(\.kind).filter { !$0.isEmpty && kindsSeen.insert($0).inserted }
    }
}

struct LibraryTimeline: View {
    let trace: LibraryTrace
    let cards: [String: LibraryCard]
    let open: (LibraryReference) -> Void

    @EnvironmentObject private var theme: Theme
    @State private var latestFirst = true
    @State private var month: String?
    @State private var kind: String?

    private var filtered: Bool { month != nil || kind != nil }

    var body: some View {
        let rows = TraceRows(trace: trace, cards: cards, latestFirst: latestFirst)
        let visible = rows.points.filter { point in
            (month == nil || TraceDate.month(point.day) == month) && (kind == nil || point.kind == kind)
        }
        let byMonth = Dictionary(grouping: visible) { TraceDate.month($0.day) }
        ScrollView {
            LazyVStack(alignment: .leading, spacing: ImpressionStyle.margin) {
                controls(rows, shown: visible.count)
                if visible.isEmpty {
                    Text(rows.points.isEmpty ? "这条线索暂时没有可查看的记录" : "没有符合筛选的记录")
                        .foregroundStyle(theme.traceMuted)
                        .frame(maxWidth: .infinity)
                }
                ForEach(rows.months, id: \.self) { key in
                    if let entries = byMonth[key] {
                        VStack(alignment: .leading, spacing: 0) {
                            Text(TraceDate.heading(key))
                                .font(ImpressionStyle.heading)
                                .padding(.bottom, theme.metric.bubbleHorizontalPadding)
                                .accessibilityAddTraits(.isHeader)
                            ForEach(entries) { point in
                                event(point, last: point.id == entries.last?.id)
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, theme.metric.gapL)
            .padding(.bottom, ImpressionStyle.margin)
        }
        .foregroundStyle(theme.pageColor.textPrimary)
        .onChange(of: rows.months) { _, values in
            if let month, !values.contains(month) { self.month = nil }
        }
        .onChange(of: rows.kinds) { _, values in
            if let kind, !values.contains(kind) { self.kind = nil }
        }
    }

    private func controls(_ rows: TraceRows, shown: Int) -> some View {
        let count = Set(rows.points.flatMap(\.refs).map(\.cardID)).count
        let incidents = rows.points.filter { $0.kind == "发生" }.count
        return VStack(alignment: .leading, spacing: theme.metric.gapXS) {
            HStack(spacing: theme.metric.gapS) {
                Text("\(rows.points.count) 个节点 · \(count) 张来源卡")
                    .foregroundStyle(theme.traceMuted)
                Spacer(minLength: 0)
                Button {
                    latestFirst.toggle()
                } label: {
                    HStack(spacing: theme.metric.gapXS) {
                        Text(latestFirst ? "最近在前" : "从早到晚")
                        Image(systemName: "arrow.up.arrow.down")
                    }
                    .frame(minHeight: theme.metric.touchTarget)
                    .contentShape(Rectangle())
                }
                .accessibilityHint("切换时间顺序")
            }
            if trace.id == "eating", incidents > 0, month != nil || kind != "发生" {
                Button {
                    month = nil
                    kind = "发生"
                } label: {
                    Label("只看实际发生的 \(incidents) 次", systemImage: "line.3.horizontal.decrease.circle")
                        .frame(minHeight: theme.metric.touchTarget)
                        .contentShape(Rectangle())
                }
            }
            HStack(spacing: ImpressionStyle.gap) {
                filterMenu("全部月份", options: rows.months, selection: $month, label: TraceDate.heading)
                filterMenu("全部类型", options: rows.kinds, selection: $kind, label: { $0 })
            }
            if filtered {
                HStack {
                    Text("筛到 \(shown) 个节点").foregroundStyle(theme.traceMuted)
                    Spacer()
                    Button("清空筛选") { month = nil; kind = nil }
                        .frame(minHeight: theme.metric.touchTarget)
                }
            }
        }
        .buttonStyle(.plain)
        .font(ImpressionStyle.link)
        .foregroundStyle(theme.traceInk)
        .tint(theme.traceInk)
    }

    private func filterMenu(_ all: String, options: [String], selection: Binding<String?>,
                            label: @escaping (String) -> String) -> some View {
        Menu {
            Picker(all, selection: selection) {
                Text(all).tag(String?.none)
                ForEach(options, id: \.self) { value in
                    Text(label(value)).tag(Optional(value))
                }
            }
        } label: {
            HStack(spacing: theme.metric.gapXS) {
                Text(selection.wrappedValue.map(label) ?? all)
                Spacer(minLength: 0)
                Image(systemName: "chevron.down").font(theme.font.disclosureIcon)
            }
            .padding(.horizontal, ImpressionStyle.gap)
            .frame(maxWidth: .infinity, minHeight: theme.metric.touchTarget)
            .foregroundStyle(selection.wrappedValue == nil ? theme.pageColor.textPrimary : theme.traceInk)
            .overlay {
                RoundedRectangle(cornerRadius: theme.metric.radiusChip, style: .continuous)
                    .strokeBorder(theme.traceBorder, lineWidth: theme.metric.thinkingLineWidth)
            }
            .contentShape(Rectangle())
        }
        .accessibilityLabel(all == "全部月份" ? "按月份筛选" : "按类型筛选")
        .accessibilityValue(selection.wrappedValue.map(label) ?? all)
    }

    private func event(_ point: LibraryPoint, last: Bool) -> some View {
        let written = point.refs.map { ref in
            cards[ref.cardID]?.pieces.first { $0.id == ref.part }?.day ?? ""
        }
        let later = written.filter { $0 > point.day && !TraceDate.month($0).isEmpty }.min()
        return VStack(alignment: .leading, spacing: theme.metric.gapS) {
            HStack(spacing: theme.metric.gapS) {
                Text(TraceDate.label(point.day)).font(ImpressionStyle.link.weight(.semibold))
                if !point.kind.isEmpty {
                    Text(point.kind)
                        .font(theme.font.caption.weight(.medium))
                        .foregroundStyle(theme.traceInk)
                }
                if point.isRecordDate {
                    Text("只知记录日").font(theme.font.caption).foregroundStyle(theme.traceMuted)
                } else if let later, !point.day.isEmpty {
                    Text(TraceDate.label(later, year: later.prefix(4) != point.day.prefix(4)) + " 记入")
                        .font(theme.font.caption).foregroundStyle(theme.traceMuted)
                }
            }
            Text(point.title)
                .font(theme.font.body.weight(.semibold))
                .fixedSize(horizontal: false, vertical: true)
            Text(point.text)
                .font(ImpressionStyle.link)
                .lineSpacing(theme.metric.gapXS)
                .fixedSize(horizontal: false, vertical: true)
            sourceLinks(point, written: written)
        }
        .padding(.leading, ImpressionStyle.margin)
        .padding(.bottom, last ? 0 : theme.metric.gapL)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .topLeading) {
            VStack(spacing: 0) {
                Circle()
                    .strokeBorder(theme.traceInk, lineWidth: theme.metric.thinkingHorizontalPadding)
                    .frame(width: ImpressionStyle.gap, height: ImpressionStyle.gap)
                if !last {
                    Rectangle()
                        .fill(theme.pageAccent.opacity(0.48))
                        .frame(width: theme.metric.thinkingLineWidth)
                }
            }
            .padding(.top, theme.metric.gapXS)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }

    private func sourceLinks(_ point: LibraryPoint, written: [String]) -> some View {
        let needsYear = written.contains { !$0.isEmpty && $0.prefix(4) != point.day.prefix(4) }
        let width = theme.metric.touchTarget * 3 + theme.metric.gapL
        let size: GridItem.Size = point.refs.count == 1 || needsYear ? .flexible() : .adaptive(minimum: width)
        let columns = [GridItem(size, spacing: theme.metric.gapXS, alignment: .leading)]
        return LazyVGrid(columns: columns, alignment: .leading, spacing: 0) {
            ForEach(Array(point.refs.enumerated()), id: \.element) { index, ref in
                let day = written[index]
                let name = point.refs.count == 1 ? "查看原文" : "原文 \(index + 1)"
                let stamp = TraceDate.label(day, year: day.prefix(4) != point.day.prefix(4))
                Button {
                    open(ref)
                } label: {
                    HStack(spacing: theme.metric.gapXS) {
                        Image(systemName: "book")
                        Text(name)
                        if !day.isEmpty {
                            Text(stamp + (ref.part == 0 ? " 写入" : " 补记"))
                                .foregroundStyle(theme.traceMuted)
                        }
                        Image(systemName: "chevron.right").font(theme.font.thinkingChevron)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(minHeight: theme.metric.touchTarget)
                    .contentShape(Rectangle())
                }
                .font(theme.font.caption)
                .foregroundStyle(theme.traceInk)
                .buttonStyle(.plain)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("library-source")
            }
        }
    }
}

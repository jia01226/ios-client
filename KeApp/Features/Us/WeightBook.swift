import Charts
import SwiftUI

// 11-30 她：「我的聊天记录查找，我体重找不到」「奶茶那个功能不要了，那个 tab 做体重，然后折线」。
// 同天她发来样子：「上面还是日历你这样的，下面就是我发给你的图」「日历还是保留多少斤，我的体重是公斤，你自动帮我换算成斤」。
// 所以：她输公斤，存成斤（柯那边一直按斤记）；日历和大数字写斤，公斤在旁边小字。下面一张卡：这个月的折线、最低最高记了几天，
// 再一个记体重的大按钮、最近几笔。柯也看得到、也能替她记。

extension WeightEntry {
    var kg: Double { jin / 2 }
    var kgText: String { kg.formatted(.number.precision(.fractionLength(0...1))) }
}

/// 体重那面的一格：数字，记过的那天垫藕粉浅底，底下写斤数
struct WeightDayCell: View {
    let date: Date
    let entry: WeightEntry?
    let selected: Bool
    let onTap: () -> Void

    var body: some View {
        let isToday = Calendar.current.isDateInToday(date)
        let isPast = !isToday && date < Calendar.current.startOfDay(for: .now)
        let day = Calendar.current.component(.day, from: date)
        Button(action: onTap) {
            // 12-01 跟排班那面同一个格子：38 的圆、衬线数字，今天藕粉实心 + 深藕字，过去的日子淡墨
            VStack(spacing: 4) {
                Text("\(day)")
                    .font(KeFont.number(18, .body)).fontWeight(isToday ? .semibold : .regular).monospacedDigit()
                    .foregroundStyle(isToday ? KeColor.buttonText : (isPast ? KeColor.inkSoft : KeColor.ink))
                    .frame(width: 38, height: 38)
                    .background(Circle().fill(isToday ? KeColor.accent : .clear))
                    .overlay(Circle().stroke(selected && !isToday ? KeColor.accent : .clear, lineWidth: 1))
                Text(entry.map { $0.jinText + "斤" } ?? " ")
                    .font(KeFont.body(12, .medium)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
                    .foregroundStyle(KeColor.accentText)
                    .frame(height: 22)
            }
            .frame(maxWidth: .infinity, minHeight: 68, alignment: .top)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(Calendar.current.component(.month, from: date)) 月 \(day) 日，"
                            + (entry.map { "体重 \($0.jinText) 斤" } ?? "没有记体重"))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// 日历下面：这个月的体重卡、记一笔的按钮、最近几笔
struct WeightPanel: View {
    @ObservedObject var store: BodyLogStore
    /// 日历翻到的那个月
    let month: Date
    /// 日历上点中的那天；点曲线上的点也换到那天
    @Binding var day: Date
    let onEdit: (WeightEntry) -> Void
    @State private var picked: Date?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// 12-03 她点头：折线自己画出来——0 到 1，从左往右露出来
    @State private var drawn: CGFloat = 0

    private struct Point: Identifiable { let entry: WeightEntry; let date: Date; var id: String { entry.day } }

    private var monthPoints: [Point] {
        let key = String(HomeReminderCoordinator.dayKey(month).prefix(7))
        return store.weights.filter { $0.day.hasPrefix(key) }
            .compactMap { w in Self.date(w.day).map { Point(entry: w, date: $0) } }
    }

    var body: some View {
        // 12-01 跟排班那面统一：不套白卡，数字、折线、三栏数字直接铺在底色上，区块之间留白分开
        VStack(alignment: .leading, spacing: 32) {
            card
            recordButton
            if !store.weights.isEmpty { recent }
            if let error = store.weightError {
                Text(error).font(KeFont.body(12)).foregroundStyle(KeColor.inkSoft)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .task { await store.loadWeights() }
    }

    // MARK: 卡片

    private var card: some View {
        let pts = monthPoints
        let shown = pts.last(where: { Calendar.current.isDate($0.date, inSameDayAs: day) })?.entry
            ?? pts.last?.entry ?? store.weights.last
        return VStack(alignment: .leading, spacing: 24) {
            if let shown {
                headline(shown, points: pts)
            } else {
                Text("还没记过体重").font(KeFont.title(18)).foregroundStyle(KeColor.ink)
            }
            if !pts.isEmpty {
                chart(pts)
                stats(pts)
            }
        }
    }

    private func headline(_ entry: WeightEntry, points: [Point]) -> some View {
        let isToday = entry.day == HomeReminderCoordinator.dayKey(.now)
        return HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 4) {
                Text((isToday ? "今天 · " : "") + Self.dayText(entry.day))
                    .font(KeFont.body(14)).foregroundStyle(KeColor.inkSoft)
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(entry.jinText).font(KeFont.number(56)).monospacedDigit().foregroundStyle(KeColor.ink)
                    Text("斤").font(KeFont.body(16)).foregroundStyle(KeColor.inkSoft)
                    Text("\(entry.kgText) kg").font(KeFont.body(14)).monospacedDigit().foregroundStyle(KeColor.inkSoft)
                        .padding(.leading, 4)
                }
            }
            Spacer(minLength: 8)
            // 跟这个月第一笔比（只报数，不评好坏）
            if let first = points.first?.entry, first.day != entry.day, entry.day.hasPrefix(String(first.day.prefix(7))) {
                VStack(alignment: .trailing, spacing: 4) {
                    Text("比月初").font(KeFont.body(14)).foregroundStyle(KeColor.inkSoft)
                    Text(Self.diffText(entry.jin - first.jin) + " 斤")
                        .font(KeFont.body(18, .semibold)).monospacedDigit().foregroundStyle(KeColor.ink)
                }
                .padding(.top, 4)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func chart(_ pts: [Point]) -> some View {
        let values = pts.map(\.entry.jin)
        let low = ((values.min() ?? 100) - 1).rounded(.down)
        let high = ((values.max() ?? 120) + 1).rounded(.up)
        let cal = Calendar.current
        let start = cal.dateInterval(of: .month, for: month)?.start ?? month
        let end = cal.date(byAdding: .day, value: (cal.range(of: .day, in: .month, for: month)?.count ?? 30) - 1, to: start) ?? start
        let selected = pts.first { cal.isDate($0.date, inSameDayAs: day) }
        return Chart {
            ForEach(pts) { p in
                AreaMark(x: .value("日子", p.date, unit: .day), yStart: .value("底", low), yEnd: .value("斤", p.entry.jin))
                    .interpolationMethod(.monotone)
                    .foregroundStyle(KeColor.accentSoft)
                LineMark(x: .value("日子", p.date, unit: .day), y: .value("斤", p.entry.jin))
                    .interpolationMethod(.monotone)
                    .foregroundStyle(KeColor.accent)
                    .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                PointMark(x: .value("日子", p.date, unit: .day), y: .value("斤", p.entry.jin))
                    .foregroundStyle(KeColor.accent)
                    .symbolSize(24)
            }
            // 12-03：手指按着拖的时候，竖线跟着手指走；松手才落回最近那天
            if let picked {
                RuleMark(x: .value("日子", picked))
                    .foregroundStyle(KeColor.line)
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
            }
            if let selected {
                if picked == nil {
                    RuleMark(x: .value("日子", selected.date, unit: .day))
                        .foregroundStyle(KeColor.line)
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
                }
                PointMark(x: .value("日子", selected.date, unit: .day), y: .value("斤", selected.entry.jin))
                    .foregroundStyle(KeColor.accentText)
                    .symbolSize(90)
                    .annotation(position: .top, spacing: 8, overflowResolution: .init(x: .fit(to: .chart), y: .disabled)) {
                        Text("\(Self.shortDay(selected.entry.day)) · \(selected.entry.jinText) 斤")
                            .font(KeFont.body(12, .semibold)).monospacedDigit()
                            .foregroundStyle(.white)
                            .padding(.horizontal, 12).padding(.vertical, 6)
                            .background(Capsule().fill(KeColor.ink))
                    }
            }
        }
        .chartXScale(domain: start...end, range: .plotDimension(startPadding: 8, endPadding: 20))
        .chartYScale(domain: low...high)
        .chartXSelection(value: $picked)
        .onChange(of: picked) { _, date in
            // 手指落在哪儿，就挑离它最近的那一笔，日历也跟着换到那天
            guard let date, let near = pts.min(by: { abs($0.date.timeIntervalSince(date)) < abs($1.date.timeIntervalSince(date)) })
            else { return }
            if !cal.isDate(near.date, inSameDayAs: day) {
                withAnimation(reduceMotion ? nil : .snappy(duration: 0.2)) { day = near.date }
            }
        }
        // 12-03：打开、翻月的时候，折线和底下的浅粉从左往右一笔画出来
        .chartPlotStyle { plot in
            plot.mask(alignment: .leading) {
                GeometryReader { g in Rectangle().frame(width: g.size.width * drawn) }
            }
        }
        .onAppear { drawIn() }
        .onChange(of: month) { _, _ in drawIn() }
        .chartXAxis {
            AxisMarks(values: [1, 8, 15, 22, 29].compactMap { cal.date(byAdding: .day, value: $0 - 1, to: start) }.filter { $0 <= end }) { value in
                // 最右边的「29」别被挤成「…」：标签居中在那天上，不让它躲
                AxisValueLabel(anchor: .top, collisionResolution: .disabled) {
                    if let d = value.as(Date.self) { Text("\(cal.component(.day, from: d))").fixedSize() }
                }
                .font(KeFont.body(12)).foregroundStyle(KeColor.inkSoft)
            }
        }
        .chartYAxis {
            AxisMarks(position: .leading, values: .automatic(desiredCount: 3)) { _ in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 1)).foregroundStyle(KeColor.line)
                AxisValueLabel().font(KeFont.body(12)).foregroundStyle(KeColor.inkSoft)
            }
        }
        .frame(height: 200)
        .sensoryFeedback(.selection, trigger: day)
        .accessibilityLabel("这个月的体重折线，记了 \(pts.count) 次")
    }

    private func drawIn() {
        guard !reduceMotion else { drawn = 1; return }
        drawn = 0
        // 先落到 0，下一拍再动，不然两次赋值并成一次，看不到画的过程
        DispatchQueue.main.async { withAnimation(.easeInOut(duration: 1.1)) { drawn = 1 } }
    }

    private func stats(_ pts: [Point]) -> some View {
        let values = pts.map(\.entry.jin)
        // 12-01 跟排班的「11 月概览」一样：没有底色格子，三栏之间两条细竖线，竖线只跟字一样高
        return HStack(spacing: 0) {
            statTile("本月最低", values.min().map { Self.jin($0) } ?? "—")
            Rectangle().fill(KeColor.line).frame(width: 1).padding(.vertical, 4)
            statTile("本月最高", values.max().map { Self.jin($0) } ?? "—")
            Rectangle().fill(KeColor.line).frame(width: 1).padding(.vertical, 4)
            statTile("记了", "\(pts.count) 天")
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func statTile(_ title: String, _ value: String) -> some View {
        VStack(spacing: 6) {
            Text(title).font(KeFont.body(13)).foregroundStyle(KeColor.inkSoft)
            Text(value).font(KeFont.number(22, .title3)).monospacedDigit().foregroundStyle(KeColor.ink)
                .lineLimit(1).minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    // MARK: 按钮、最近几笔

    private var recordButton: some View {
        let key = HomeReminderCoordinator.dayKey(day)
        let existing = store.weight(on: day)
        let when = Calendar.current.isDateInToday(day) ? "今天" : Self.dayText(key)
        let title = existing == nil ? "记\(when)的体重" : "改\(when)的体重"
        return Button {
            onEdit(existing ?? WeightEntry(day: key, jin: store.weights.last?.jin ?? 0))
        } label: {
            // 12-01：套统一的主按钮（藕粉底、深藕宋体字）
            Label(title, systemImage: existing == nil ? "plus" : "pencil")
        }
        .buttonStyle(KePrimaryButtonStyle(fullWidth: true))
        .accessibilityIdentifier("weight-record")
    }

    private var recent: some View {
        let list = store.weights
        let rows = Array(list.enumerated().reversed().prefix(5))
        // 12-01：不套白卡、不画分隔线，一行一笔靠行高分开
        return VStack(alignment: .leading, spacing: 12) {
            Text("最近几笔").font(KeFont.title(18)).fontWeight(.semibold).foregroundStyle(KeColor.ink)
            VStack(spacing: 0) {
                ForEach(Array(rows.enumerated()), id: \.element.element.id) { n, row in
                    let (i, w) = row
                    Button { onEdit(w) } label: {
                        HStack {
                            Text(Self.shortDay(w.day)).font(KeFont.number(15, .body)).monospacedDigit().foregroundStyle(KeColor.inkSoft)
                            Spacer()
                            if i > 0 {
                                Text(Self.diffText(w.jin - list[i - 1].jin))
                                    .font(KeFont.body(12)).monospacedDigit().foregroundStyle(KeColor.inkSoft)
                                    .padding(.trailing, 20)
                            }
                            Text(w.jinText + " 斤").font(KeFont.number(18, .body)).monospacedDigit().foregroundStyle(KeColor.ink)
                                .frame(minWidth: 72, alignment: .trailing)
                        }
                        .frame(minHeight: 52)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    // MARK: 小工具

    static func jin(_ v: Double) -> String { v.formatted(.number.precision(.fractionLength(0...1))) + " 斤" }

    static func diffText(_ diff: Double) -> String {
        let d = (diff * 10).rounded() / 10
        if d == 0 { return "±0" }
        return (d > 0 ? "+" : "−") + abs(d).formatted(.number.precision(.fractionLength(0...1)))
    }

    static func date(_ day: String) -> Date? {
        let p = day.prefix(10).split(separator: "-").compactMap { Int($0) }
        guard p.count == 3 else { return nil }
        return Calendar.current.date(from: DateComponents(year: p[0], month: p[1], day: p[2]))
    }

    static func dayText(_ day: String) -> String {
        let p = day.prefix(10).split(separator: "-").compactMap { Int($0) }
        return p.count == 3 ? "\(p[1]) 月 \(p[2]) 日" : day
    }

    static func shortDay(_ day: String) -> String {
        let p = day.prefix(10).split(separator: "-").compactMap { Int($0) }
        return p.count == 3 ? "\(p[1])/\(p[2])" : day
    }
}

/// 记一笔 / 改一笔：她输公斤（秤上就是公斤），下面自动换成斤，存的是斤
struct WeightEditor: View {
    let entry: WeightEntry
    let onSave: (WeightEntry) -> Void
    let onDelete: (WeightEntry) -> Void
    @State private var text: String
    @FocusState private var focused: Bool
    @Environment(\.dismiss) private var dismiss

    init(entry: WeightEntry, onSave: @escaping (WeightEntry) -> Void, onDelete: @escaping (WeightEntry) -> Void) {
        self.entry = entry; self.onSave = onSave; self.onDelete = onDelete
        _text = State(initialValue: entry.jin > 0 ? entry.kgText : "")
    }

    /// 输的公斤数（20–200 才算）
    private var kg: Double? {
        Double(text.replacingOccurrences(of: ",", with: ".")).flatMap { (20...200).contains($0) ? $0 : nil }
    }

    var body: some View {
        VStack(spacing: 20) {
            HStack {
                Text(WeightPanel.dayText(entry.day)).font(KeFont.title(18)).foregroundStyle(KeColor.ink)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                Button("好了") {
                    if let kg {
                        onSave(WeightEntry(id: entry.id, day: entry.day, jin: (kg * 2 * 10).rounded() / 10, note: entry.note))
                    }
                    dismiss()
                }
                .font(KeFont.body(16, .semibold)).foregroundStyle(kg == nil ? KeColor.inkSoft : KeColor.accentText)
                .disabled(kg == nil)
                .frame(minWidth: 44, minHeight: 44)
            }
            VStack(spacing: 8) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    TextField("0", text: $text)
                        .font(KeFont.number(56)).monospacedDigit().foregroundStyle(KeColor.ink)
                        .multilineTextAlignment(.center)
                        .keyboardType(.decimalPad)
                        .focused($focused)
                        .fixedSize()
                        .accessibilityIdentifier("weight-input")
                    Text("kg").font(KeFont.body(16)).foregroundStyle(KeColor.inkSoft)
                }
                Text(kg.map { "= " + WeightPanel.jin($0 * 2) } ?? " ")
                    .font(KeFont.body(16, .medium)).monospacedDigit().foregroundStyle(KeColor.accentText)
                    .contentTransition(.numericText())
                    .animation(.easeOut(duration: 0.15), value: kg)
            }
            .frame(maxWidth: .infinity)
            if !entry.id.isEmpty {
                Button("删掉这一条") { onDelete(entry); dismiss() }
                    .font(KeFont.body(14)).foregroundStyle(KeColor.inkSoft)
                    .frame(minHeight: 44)
            }
        }
        .padding(.horizontal, 24).padding(.top, 20).padding(.bottom, 12)
        .presentationDetents([.height(entry.id.isEmpty ? 250 : 300)])
        .presentationBackground(KeColor.paper)
        .onAppear { focused = true }
    }
}

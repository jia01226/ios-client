import Charts
import SwiftUI

// 11-30 她：「我的聊天记录查找，我体重找不到」「奶茶那个功能不要了，那个 tab 做体重，然后折线」。
// 日历那面每天写当天的斤数；下面一个大数字、一条折线、一个记一笔的按钮。柯也看得到、也能替她记。

/// 体重那面的一格：数字，记过的那天垫藕粉浅底，底下写斤数
struct WeightDayCell: View {
    let date: Date
    let entry: WeightEntry?
    let selected: Bool
    let onTap: () -> Void

    var body: some View {
        let isToday = Calendar.current.isDateInToday(date)
        let day = Calendar.current.component(.day, from: date)
        Button(action: onTap) {
            VStack(spacing: 0) {
                Text("\(day)")
                    .font(KeFont.number(17, .body)).monospacedDigit()
                    .foregroundStyle(isToday ? .white : KeColor.ink)
                    .frame(width: 32, height: 32)
                    .background(Circle().fill(isToday ? KeColor.accent : entry != nil ? KeColor.accentSoft : .clear))
                    .overlay(Circle().stroke(selected && !isToday ? KeColor.accent : .clear, lineWidth: 1))
                Text(entry?.jinText ?? " ")
                    .font(KeFont.body(12, .medium)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
                    .foregroundStyle(KeColor.accentText)
                    .padding(.top, 4)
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

/// 日历下面：最近一次多少斤、折线、记一笔
struct WeightPanel: View {
    @ObservedObject var store: BodyLogStore
    let day: Date
    let onEdit: (WeightEntry) -> Void
    @State private var range: WeightRange = .month

    enum WeightRange: String, CaseIterable, Identifiable {
        case month = "一个月", quarter = "三个月", all = "全部"
        var id: String { rawValue }
        var days: Int? { self == .month ? 31 : self == .quarter ? 92 : nil }
    }

    private struct Point: Identifiable { let id: String; let date: Date; let jin: Double }

    private var points: [Point] {
        let all = store.weights.compactMap { w in Self.date(w.day).map { Point(id: w.id, date: $0, jin: w.jin) } }
        guard let days = range.days,
              let edge = Calendar.current.date(byAdding: .day, value: -days, to: Calendar.current.startOfDay(for: .now))
        else { return all }
        return all.filter { $0.date >= edge }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            if let last = store.weights.last {
                headline(last)
                rangePicker
                chart
            }
            recordButton
            if let error = store.weightError {
                Text(error).font(KeFont.body(12)).foregroundStyle(KeColor.inkSoft)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .task { await store.loadWeights() }
    }

    private func headline(_ last: WeightEntry) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(last.jinText).font(KeFont.number(56)).monospacedDigit().foregroundStyle(KeColor.ink)
            Text("斤").font(KeFont.body(16)).foregroundStyle(KeColor.inkSoft)
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 4) {
                if let change = change(from: last) {
                    Text(change).font(KeFont.body(14, .medium)).foregroundStyle(KeColor.accentText)
                }
                Text(Self.dayText(last.day)).font(KeFont.body(12)).foregroundStyle(KeColor.inkSoft)
            }
        }
        .accessibilityElement(children: .combine)
    }

    /// 跟一周前（没有就跟上一次）比：只报数，不评好坏
    private func change(from last: WeightEntry) -> String? {
        let list = store.weights
        guard list.count > 1, let lastDate = Self.date(last.day) else { return nil }
        let weekAgo = Calendar.current.date(byAdding: .day, value: -7, to: lastDate) ?? lastDate
        let earlier = list.dropLast()
        let (base, tag): (WeightEntry?, String) = {
            if let w = earlier.last(where: { (Self.date($0.day) ?? .distantFuture) <= weekAgo }) { return (w, "比一周前") }
            return (earlier.last, "比上一次")
        }()
        guard let base else { return nil }
        let diff = ((last.jin - base.jin) * 10).rounded() / 10
        if diff == 0 { return tag + "一样" }
        return tag + (diff > 0 ? " +" : " −") + abs(diff).formatted(.number.precision(.fractionLength(0...1)))
    }

    private var rangePicker: some View {
        HStack(spacing: 8) {
            ForEach(WeightRange.allCases) { r in
                let on = r == range
                Button { withAnimation(.easeInOut(duration: 0.25)) { range = r } } label: {
                    Text(r.rawValue)
                        .font(KeFont.body(14, on ? .semibold : .regular))
                        .foregroundStyle(on ? KeColor.accentText : KeColor.inkSoft)
                        .padding(.horizontal, 16).frame(minHeight: 36)
                        .background(Capsule().fill(on ? KeColor.accentSoft : .clear))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .sensoryFeedback(.selection, trigger: range)
    }

    private var chart: some View {
        let pts = points
        let values = pts.map(\.jin)
        let low = ((values.min() ?? 100) - 2).rounded(.down)
        let high = ((values.max() ?? 120) + 2).rounded(.up)
        return Chart(pts) { p in
            LineMark(x: .value("日子", p.date, unit: .day), y: .value("斤", p.jin))
                .interpolationMethod(.monotone)
                .foregroundStyle(KeColor.accent)
                .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
            PointMark(x: .value("日子", p.date, unit: .day), y: .value("斤", p.jin))
                .foregroundStyle(Calendar.current.isDate(p.date, inSameDayAs: day) ? KeColor.accentText : KeColor.accent)
                .symbolSize(Calendar.current.isDate(p.date, inSameDayAs: day) ? 80 : 36)
        }
        .chartYScale(domain: low...high)
        // 最右边那天的日期别被截成「1…」
        .chartXScale(range: .plotDimension(startPadding: 8, endPadding: 24))
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 4)) { _ in
                AxisValueLabel(format: .dateTime.month(.defaultDigits).day(), centered: false)
                    .font(KeFont.body(12)).foregroundStyle(KeColor.inkSoft)
            }
        }
        .chartYAxis {
            AxisMarks(position: .leading, values: .automatic(desiredCount: 4)) { _ in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 1)).foregroundStyle(KeColor.line)
                AxisValueLabel().font(KeFont.body(12)).foregroundStyle(KeColor.inkSoft)
            }
        }
        .frame(height: 200)
        .overlay {
            if pts.isEmpty {
                Text("这段时间没有记").font(KeFont.body(14)).foregroundStyle(KeColor.inkSoft)
            }
        }
        .accessibilityLabel("体重折线，\(pts.count) 次记录")
    }

    private var recordButton: some View {
        let key = HomeReminderCoordinator.dayKey(day)
        let existing = store.weight(on: day)
        let when = Calendar.current.isDateInToday(day) ? "今天" : Self.dayText(key)
        let title = existing.map { "改\(when) · \($0.jinText) 斤" } ?? "记一下\(when)的体重"
        return Button {
            onEdit(existing ?? WeightEntry(day: key, jin: store.weights.last?.jin ?? 0))
        } label: {
            Text(title)
                .font(KeFont.body(16, .medium))
                .foregroundStyle(existing == nil ? .white : KeColor.accentText)
                .frame(maxWidth: .infinity, minHeight: 48)
                .background(Capsule().fill(existing == nil ? KeColor.accent : .clear))
                .overlay(Capsule().stroke(existing == nil ? .clear : KeColor.accent, lineWidth: 1))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("weight-record")
    }

    static func date(_ day: String) -> Date? {
        let p = day.prefix(10).split(separator: "-").compactMap { Int($0) }
        guard p.count == 3 else { return nil }
        return Calendar.current.date(from: DateComponents(year: p[0], month: p[1], day: p[2]))
    }

    static func dayText(_ day: String) -> String {
        let p = day.prefix(10).split(separator: "-").compactMap { Int($0) }
        return p.count == 3 ? "\(p[1])月\(p[2])日" : day
    }
}

/// 记一笔 / 改一笔：一个大数字输入框，斤
struct WeightEditor: View {
    let entry: WeightEntry
    let onSave: (WeightEntry) -> Void
    let onDelete: (WeightEntry) -> Void
    @State private var text: String
    @FocusState private var focused: Bool
    @Environment(\.dismiss) private var dismiss

    init(entry: WeightEntry, onSave: @escaping (WeightEntry) -> Void, onDelete: @escaping (WeightEntry) -> Void) {
        self.entry = entry; self.onSave = onSave; self.onDelete = onDelete
        _text = State(initialValue: entry.jin > 0 ? entry.jinText : "")
    }

    private var value: Double? {
        Double(text.replacingOccurrences(of: ",", with: ".")).flatMap { (40...400).contains($0) ? $0 : nil }
    }

    var body: some View {
        VStack(spacing: 24) {
            HStack {
                Text(WeightPanel.dayText(entry.day)).font(KeFont.title(18)).foregroundStyle(KeColor.ink)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                Button("好了") {
                    if let value { onSave(WeightEntry(id: entry.id, day: entry.day, jin: value, note: entry.note)) }
                    dismiss()
                }
                .font(KeFont.body(16, .semibold)).foregroundStyle(value == nil ? KeColor.inkSoft : KeColor.accentText)
                .disabled(value == nil)
                .frame(minWidth: 44, minHeight: 44)
            }
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                TextField("0", text: $text)
                    .font(KeFont.number(56)).monospacedDigit().foregroundStyle(KeColor.ink)
                    .multilineTextAlignment(.center)
                    .keyboardType(.decimalPad)
                    .focused($focused)
                    .fixedSize()
                    .accessibilityIdentifier("weight-input")
                Text("斤").font(KeFont.body(16)).foregroundStyle(KeColor.inkSoft)
            }
            .frame(maxWidth: .infinity)
            if !entry.id.isEmpty {
                Button("删掉这一条") { onDelete(entry); dismiss() }
                    .font(KeFont.body(14)).foregroundStyle(KeColor.inkSoft)
                    .frame(minHeight: 44)
            }
        }
        .padding(.horizontal, 24).padding(.top, 20).padding(.bottom, 12)
        .presentationDetents([.height(entry.id.isEmpty ? 220 : 270)])
        .presentationBackground(KeColor.paper)
        .onAppear { focused = true }
    }
}

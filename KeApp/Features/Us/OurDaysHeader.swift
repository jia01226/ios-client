import SwiftUI

struct OurDay: Identifiable, Equatable {
    let id: String
    let title: String
    let date: Date
    let days: Int
    let countdown: Bool

    var prefix: String {
        if days == 0 { return "今天是" + title }
        if countdown { return "离" + title + "还有" }
        return id == "together" ? "我们在一起已经" : title + "至今"
    }
    var spoken: String { days == 0 ? prefix : "\(prefix) \(days) 天" }
}

// 只有花允许延伸到状态栏，日期和月历仍在安全区顶边裁切。
struct DayBloomAnchor: PreferenceKey {
    struct Placement {
        let bounds: Anchor<CGRect>
        let phase: Double
    }
    static let defaultValue: Placement? = nil
    static func reduce(value: inout Placement?, nextValue: () -> Placement?) {
        value = nextValue() ?? value
    }
}

struct OurDaysHeader: View {
    let month: Date
    let name: String
    let days: [OurDay]
    @Binding var selection: String
    let choose: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var previous = 0
    @State private var displayed: OurDay?
    @State private var cycle = 1.0
    @AppStorage("us.hero.rolledDay") private var lastRoll = ""
    @State private var direction = 1
    private var current: OurDay? { days.first { $0.id == selection } ?? days.first }

    private func move(_ step: Int) {
        guard days.count > 1 else { return }
        direction = step
        let i = days.firstIndex { $0.id == selection } ?? 0
        selection = days[(i + step + days.count) % days.count].id
    }

    var body: some View {
        // 目标和相位同一拍切换，不能先画出最终数字、下一帧又退回起点。
        let visible = displayed ?? current
        VStack(alignment: .leading, spacing: 4) {
            Text(String(Calendar.current.component(.year, from: month)))
                .font(KeFont.number(17, .body)).tracking(4).foregroundStyle(KeColor.inkSoft)
            Text(name).font(KeFont.title(52, .largeTitle)).tracking(3).foregroundStyle(KeColor.ink)
                .lineLimit(1).minimumScaleFactor(0.75)
            HStack(spacing: 4) {
                Text(visible?.prefix ?? "选择纪念日").font(KeFont.title(15, .body))
                    .lineLimit(1).minimumScaleFactor(0.8).truncationMode(.middle)
                    .contentTransition(.opacity).animation(reduced ? nil : .easeInOut(duration: 0.28), value: visible?.id)
                if let day = visible, day.days > 0 {
                    DayReel(start: previous, end: day.days, direction: direction, landing: cycle, phase: cycle)
                        .fixedSize().foregroundStyle(KeColor.buttonText)
                    Text("天").font(KeFont.title(15, .body)).fixedSize()
                }
                Image(systemName: "chevron.down").font(KeFont.body(10, .medium))
                    .foregroundStyle(KeTag.champagne).padding(.leading, 4)
            }
            .foregroundStyle(KeColor.accentText).frame(minHeight: 44)
        }
        .padding(.top, 16).padding(.bottom, 12).padding(.leading, 28).padding(.trailing, 76)
        .frame(maxWidth: .infinity, alignment: .leading)
        .anchorPreference(key: DayBloomAnchor.self, value: .bounds) {
            DayBloomAnchor.Placement(bounds: $0, phase: cycle)
        }
        .contentShape(Rectangle())
        .onTapGesture(perform: choose)
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { choose() }
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .accessibilityIdentifier("us-anniversary-pick")
        .accessibilityLabel(name + "，" + (current?.spoken ?? "选择纪念日"))
        .accessibilityHint("轻点选择日期，滑动切换")
        .accessibilityAdjustableAction { move($0 == .increment ? 1 : -1) }
        .simultaneousGesture(DragGesture(minimumDistance: 14).onEnded { value in
            let t = value.translation
            let d = abs(t.width) > abs(t.height) ? t.width : t.height
            if abs(d) >= 26 { move(d < 0 ? 1 : -1) }
        })
        .onChange(of: current) { old, new in
            guard let old, let new, !reduced else { displayed = new; return }
            roll(from: old.days, to: new)
        }
        .onAppear {
            displayed = current
            let today = HomeReminderCoordinator.dayKey(.now)
            guard today != lastRoll, let current else { return }
            lastRoll = today
            if !reduced { roll(from: max(0, current.days + (current.countdown ? 1 : -1)), to: current) }
        }
        .sensoryFeedback(.selection, trigger: selection)
    }

    private func roll(from origin: Int, to target: OurDay) {
        previous = origin
        withAnimation(.timingCurve(0.34, 0.04, 0.36, 1, duration: 1.74)) {
            displayed = target
            cycle += 1
        }
    }
}

/// 每一列从上个日期同一数位起滚，不创建与天数成比例的长列表。
private struct DayReel: View, Animatable {
    let start: Int
    let end: Int
    let direction: Int
    let landing: Double
    var phase: Double
    private var progress: Double { max(0, 1 + phase - landing) }
    var animatableData: Double {
        get { phase }
        set { phase = newValue }
    }

    var body: some View {
        let digits = String(end).compactMap(\.wholeNumberValue)
        let origin = Array(String(start).compactMap(\.wholeNumberValue).reversed())
        HStack(spacing: 0) {
            ForEach(digits.indices, id: \.self) { i in
                let place = digits.count - i - 1
                let a = place < origin.count ? origin[place] : 0
                let distance = ((digits[i] - a) * direction + 10) % 10
                let steps = distance + (distance < 4 ? 10 : 0)
                let position = Double(steps) * min(1, progress * (1 + 0.028 * Double(place)))
                Text("0").hidden().overlay {
                    GeometryReader { geo in
                        ForEach(0..<2, id: \.self) { j in
                            let n = Int(position) + j
                            Text(String(((a + n * direction) % 10 + 10) % 10))
                                .frame(width: geo.size.width, height: geo.size.height)
                                .offset(y: (Double(n) - position) * geo.size.height * Double(direction))
                        }
                    }
                }.clipped()
            }
        }
        .font(KeFont.number(23, .title2)).monospacedDigit()
    }
}

struct OurDaysPicker: View {
    let days: [OurDay]
    let selected: String?
    let line: ChatLine
    let pick: (String) -> Void
    let reload: () -> Void
    @State private var countdown = false
    @State private var search = ""
    @State private var searching = false
    @FocusState private var focused: Bool
    @State private var managing = false
    @State private var initialDate: Date?

    private var groups: [(month: Date, rows: [OurDay])] {
        let calendar = Calendar.current
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
        let filtered = days.filter { day in
            guard day.countdown == countdown else { return false }
            if query.isEmpty { return true }
            let month = calendar.component(.month, from: day.date)
            let date = calendar.component(.day, from: day.date)
            let year = calendar.component(.year, from: day.date)
            if query.last == "月", let m = Int(query.dropLast()) { return m == month }
            let key = "\(day.title) \(year)-\(String(format: "%02d-%02d", month, date)) \(month)月\(date)日 \(UsPondView.monthNames[month - 1])"
            return key.localizedCaseInsensitiveContains(query)
        }.sorted { $0.date < $1.date }
        let list = Dictionary(grouping: filtered) { calendar.dateInterval(of: .month, for: $0.date)?.start ?? $0.date }
        return list.keys.sorted().map { ($0, list[$0] ?? []) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                tab(false, "纪念日")
                tab(true, "倒数日")
                Spacer(minLength: 0)
                Button {
                    searching.toggle()
                    if !searching { search = "" }
                } label: {
                    Image(systemName: searching ? "xmark" : "magnifyingglass").frame(width: 36, height: 44)
                }.accessibilityLabel(searching ? "收起搜索" : "搜索")
                Button {
                    initialDate = Calendar.current.date(byAdding: .day, value: countdown ? 1 : 0, to: .now)
                    managing = true
                } label: {
                    Image(systemName: "plus").frame(width: 36, height: 44)
                }.foregroundStyle(KeTag.champagne).accessibilityLabel(countdown ? "添加倒数日" : "添加纪念日")
            }
            .padding(.leading, 28).padding(.trailing, 16)
            .overlay(alignment: .bottomLeading) {
                Text(countdown ? "Counting down" : "Days together")
                    .font(KeFont.script(20)).foregroundStyle(KeTag.champagne)
                    .padding(.leading, 28).offset(y: 20)
            }
            .padding(.bottom, 20)
            if searching {
                TextField("搜索名称或月份", text: $search).focused($focused)
                    .padding(12).background(KeColor.accentSoft, in: Capsule())
                    .padding(.horizontal, 24).onAppear { focused = true }
            }
            let sections = groups
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 4, pinnedViews: [.sectionHeaders]) {
                    if sections.isEmpty {
                        Text(search.isEmpty ? "还没有这类日子" : "没有找到这个日子")
                            .font(KeFont.body(15)).foregroundStyle(KeColor.inkSoft).padding(28)
                    }
                    ForEach(sections, id: \.month) { group in
                        Section {
                            ForEach(group.rows) { day in row(day) }
                        } header: { header(group.month) }
                    }
                }
            }.scrollDismissesKeyboard(.interactively).id(countdown)
            HStack {
                Spacer()
                Button("管理") { initialDate = nil; managing = true }
                    .foregroundStyle(KeTag.champagne).font(KeFont.title(15, .body))
                    .frame(minWidth: 44, minHeight: 44)
            }.padding(.horizontal, 24)
        }
        .padding(.top, 32)
        .foregroundStyle(KeColor.ink)
        .background(CamelliaPalette.blush.paper)
        .onAppear { countdown = days.first { $0.id == selected }?.countdown ?? false }
        .sheet(isPresented: $managing, onDismiss: reload) {
            CompanionPages(page: .anniversaries, line: line, newAnniversaryDate: initialDate)
                .environmentObject(Theme.shared)
        }
        .presentationDragIndicator(.visible)
        .presentationDetents([.fraction(0.8), .large])
        .presentationBackground(CamelliaPalette.blush.paper)
        .tint(KeColor.accentText)
    }

    private func header(_ date: Date) -> some View {
        HStack(spacing: 8) {
            Text(UsPondView.monthNames[Calendar.current.component(.month, from: date) - 1]).font(KeFont.title(14, .body))
            Text(String(Calendar.current.component(.year, from: date))).font(KeFont.number(14, .body)).tracking(2)
            Rectangle().fill(KeColor.line).frame(height: 0.5)
        }
        .foregroundStyle(KeColor.accentText)
        .padding(.horizontal, 28).frame(height: 40).background(CamelliaPalette.blush.paper)
    }

    private func row(_ day: OurDay) -> some View {
        Button { pick(day.id) } label: {
            HStack(spacing: 12) {
                Circle().fill(day.id == selected ? KeTag.champagne : .clear).frame(width: 5, height: 5)
                Text(String(format: "%02d", Calendar.current.component(.day, from: day.date)))
                    .font(KeFont.number(24, .title2)).frame(width: 36, alignment: .leading)
                Text(day.title).font(KeFont.title(16, .body)).lineLimit(2)
                Spacer(minLength: 0)
                Text(day.days == 0 ? "今天" : (countdown ? "\(day.days) 天后" : "已 \(day.days) 天"))
                    .font(KeFont.number(16, .body)).fixedSize()
                    .foregroundStyle(day.id == selected ? KeTag.champagne : KeColor.accentText)
            }
            .padding(.leading, 12).padding(.trailing, 28).frame(minHeight: 52).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(day.id == selected ? .isSelected : [])
        .accessibilityIdentifier("our-day-" + day.id)
    }

    private func tab(_ kind: Bool, _ title: String) -> some View {
        Button { countdown = kind } label: {
            Text(title).font(KeFont.title(22)).foregroundStyle(countdown == kind ? KeColor.ink : KeColor.inkSoft)
                .overlay(alignment: .topTrailing) {
                    Circle().fill(KeTag.champagne).frame(width: 5, height: 5).offset(x: 7, y: 4).opacity(countdown == kind ? 1 : 0)
                }.frame(minHeight: 44)
        }.buttonStyle(.plain).accessibilityLabel(title).accessibilityAddTraits(countdown == kind ? .isSelected : [])
    }
}

import SwiftUI

struct LunarHeaderBounds: PreferenceKey {
    static let defaultValue: Anchor<CGRect>? = nil
    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) {
        value = nextValue() ?? value
    }
}

struct LunarJournal: View {
    let date: Date
    let events: [CalendarEvent]
    let shift: String?
    let plan: String?
    let edit: () -> Void
    let open: (CalendarEvent) -> Void
    @State private var filter = Filter.all
    @AppStorage("us.lunar.starred") private var saved = Data()
    private enum Filter: String, CaseIterable { case all = "全部", visit = "就医", starred = "已收藏" }
    private var stars: Set<String> { (try? JSONDecoder().decode(Set<String>.self, from: saved)) ?? [] }
    private var stamp: String {
        let c = Calendar.current
        let year = c.component(.year, from: date)
        let prefix = c.component(.year, from: .now) == year ? "" : "\(year) 年 "
        return "\(prefix)\(c.component(.month, from: date)) 月 \(c.component(.day, from: date)) 日"
    }

    private var weekdays: String {
        let i = Calendar.current.component(.weekday, from: date)
        return "星期" + ["日","一","二","三","四","五","六"][i - 1]
    }

    var body: some View {
        let marked = stars
        let visible = events.filter { filter == .all || (filter == .visit ? $0.isVisit : marked.contains($0.id)) }
        let hasShift = shift != nil && filter == .all
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 0) {
                Button(action: edit) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(stamp).font(KeFont.title(25, .title2)).tracking(1.2).foregroundStyle(BloomInk.title)
                            .lineLimit(1).minimumScaleFactor(0.65)
                        Text(weekdays + (filter == .all ? "" : " · " + filter.rawValue))
                            .font(KeFont.title(14, .body)).tracking(1.5).foregroundStyle(BloomInk.caption)
                    }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                }.accessibilityIdentifier("lunar-day-edit").accessibilityHint("打开当天的日程和排班")
                Button(action: edit) { Image(systemName: "plus").frame(width: 40, height: 44) }
                    .accessibilityLabel("添加或编辑当天记录")
                Menu {
                    Picker("筛选", selection: $filter) {
                        ForEach(Filter.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                } label: {
                    Image(systemName: filter == .all ? "line.3.horizontal.decrease" : "line.3.horizontal.decrease.circle.fill")
                        .frame(width: 38, height: 44)
                }.accessibilityLabel("筛选日程")
            }
            .buttonStyle(.plain).foregroundStyle(BloomInk.caption)
            .padding(.bottom, 19)
            if let shift, hasShift {
                Button(action: edit) {
                    row(meta: "排班", title: shift + (plan.map { "  ·  " + $0 } ?? ""))
                }.buttonStyle(.plain)
            }
            ForEach(visible) { event in
                HStack(alignment: .top, spacing: 4) {
                    Button { open(event) } label: {
                        let time = CalendarEventStore.timeFormatter.string(from: event.start)
                        let type = event.isVisit ? "就医" : "日程"
                        let alert = event.reminderMinutes.isEmpty ? "" : "  ·  " + DayEventsSection.alertLine(event)
                        row(meta: time + "   /   " + type + alert, title: UsPondView.upcomingLine(event))
                    }.buttonStyle(.plain)
                    Button {
                        var next = marked
                        if !next.insert(event.id).inserted { next.remove(event.id) }
                        if let data = try? JSONEncoder().encode(next) { saved = data }
                    } label: {
                        Image(systemName: marked.contains(event.id) ? "bookmark.fill" : "bookmark")
                            .foregroundStyle(marked.contains(event.id) ? BloomInk.active : BloomInk.caption)
                            .frame(width: 39, height: 44)
                    }.accessibilityLabel(marked.contains(event.id) ? "取消收藏" : "收藏")
                }
            }
            if !hasShift && visible.isEmpty {
                Button(action: edit) {
                    Text(filter == .all ? "这一天没有安排" : "没有符合筛选的日程")
                        .font(KeFont.title(15, .body)).foregroundStyle(BloomInk.inactive)
                        .frame(minHeight: 44)
                }.buttonStyle(.plain)
            }
        }
        .padding(.horizontal, -4)
        .frame(maxWidth: .infinity, minHeight: 220, alignment: .topLeading)
    }

    private func row(meta: String, title: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(meta).font(KeFont.title(13, .caption)).foregroundStyle(BloomInk.caption)
            Text(title).font(KeFont.title(17, .body)).foregroundStyle(BloomInk.title)
                .fixedSize(horizontal: false, vertical: true)
        }
        .multilineTextAlignment(.leading)
        .padding(.leading, 32).padding(.bottom, 16)
        .frame(maxWidth: .infinity, minHeight: 73, alignment: .topLeading)
        .background(alignment: .topLeading) {
            Rectangle().fill(BloomInk.timeline).frame(width: 0.6)
                .overlay(alignment: .top) {
                    Circle().fill(RadialGradient(colors: [.white, BloomInk.pin, KeTag.champagne],
                        center: .topLeading, startRadius: 0, endRadius: 9)).frame(width: 8, height: 8).offset(y: 6)
                }.padding(.leading, 8)
        }.contentShape(Rectangle())
    }
}

struct LunarSearch: View {
    let events: [CalendarEvent]
    let choose: (Date) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    private var results: [CalendarEvent] {
        events.filter { query.isEmpty || ($0.title + " " + $0.note + ($0.isVisit ? " 就医" : "")).localizedCaseInsensitiveContains(query) }
            .sorted { $0.start > $1.start }
    }
    var body: some View {
        NavigationStack {
            List(results) { event in
                Button { choose(event.start) } label: {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(event.start, format: .dateTime.year().month().day().hour().minute())
                            .font(KeFont.bloomDate(15)).foregroundStyle(BloomInk.caption)
                        Text(UsPondView.upcomingLine(event)).font(KeFont.title(17, .body)).foregroundStyle(BloomInk.title)
                    }
                }
            }
            .listStyle(.plain)
            .overlay { if results.isEmpty { ContentUnavailableView("没有找到日程", systemImage: "calendar") } }
            .navigationTitle("查找日程").navigationBarTitleDisplayMode(.inline)
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "日程、就医或备注")
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("关闭") { dismiss() } } }
        }.tint(BloomInk.caption)
    }
}

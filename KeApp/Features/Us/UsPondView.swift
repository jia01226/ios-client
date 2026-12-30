import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

// 「我们」：页首切换纪念日与倒数日，月历三面共用日期。
// 预约按分钟从近期列表收起，点日期仍可查看和编辑历史。

struct UsPondView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dynamicTypeSize) private var typeSize
    let line: ChatLine
    /// 137：几样数据按线路各留一份（UsPondStores），切到别的页再回来不重建，先画上次的
    private let stores: UsPondStores
    @ObservedObject private var vm: UsViewModel
    @ObservedObject private var periods: PeriodStore
    @ObservedObject private var notes: StickyNotesStore
    @ObservedObject private var book: NotebookStore
    /// 133：亲密记录（132 错加在旧的 UsView 上了，她这页看不到）
    @ObservedObject private var love: LoveLogStore
    /// 11-17 奶茶、粑粑：日历切到那两面时画
    @ObservedObject private var bodyLog: BodyLogStore
    /// 11-17 她：「正常就是排班日历，然后切换奶茶、粑粑、亲密」——每次进来都是排班那面
    @State private var face: CalendarFace = .shift
    @State private var faceDay: PondDay?
    /// 11-30 体重：点哪天，下面的按钮就记哪天
    @State private var weightDay = Date.now
    @State private var editingWeight: WeightEntry?
    /// 11-17 出恭本本：点哪天，日历下面列哪天的几次
    @State private var poopDay = Date.now
    @State private var editingPoop: PoopLog?
    @State private var month = Calendar.current.dateInterval(of: .month, for: .now)?.start ?? .now
    /// 11-25 她：「翻月有点卡，还容易误触到具体日子」——月历跟着手指走；在滑就不算点格子
    @State private var swipeX: CGFloat = 0
    @State private var swiping = false
    @State private var tapQuietUntil = Date.distantPast
    /// 1116：她自己记的日程（看医生的号），存在这台手机上
    @ObservedObject private var events = CalendarEventStore.shared
    @State private var editDay: PondDay?
    /// 11-28 删掉某一次经期前先问一声
    @State private var deletingPeriod: RemotePeriod?
    /// 11-17 她：「点进去就弹窗出来」——日历下面那行一点，直接弹出这个日程
    @State private var openEvent: CalendarEvent?
    @State private var open: PondEntry?
    @State private var choosingAnniversary = false
    @AppStorage("us.hero.anniversary") private var heroID = "together"
    /// 126：底栏浮在页面上，滚到最底时让出它那一截
    @Environment(\.floatingDockInset) private var dockInset
    /// 提醒多于四条时按需展开；不再为短内容撑出整屏空白。
    @State private var agendaExpanded = false

    private var paper: Color { Cool.paper }

    let back: () -> Void
    @State private var expanded = false
    @State private var selectedDate = Date.now
    @State private var searching = false
    @State private var nearTop = true
    @State private var foldCandidate: Bool?

    init(line: ChatLine, back: @escaping () -> Void) {
        self.back = back
        self.line = line
        let stores = UsPondStores.shared(line)
        self.stores = stores
        _vm = ObservedObject(wrappedValue: stores.vm)
        _periods = ObservedObject(wrappedValue: stores.periods)
        _notes = ObservedObject(wrappedValue: stores.notes)
        _book = ObservedObject(wrappedValue: stores.book)
        _love = ObservedObject(wrappedValue: stores.love)
        _bodyLog = ObservedObject(wrappedValue: stores.bodyLog)
    }

    var body: some View {
        Group {
            if face == .shift { shiftScroll } else { classicScroll }
        }
        // 往上滑时字不要钻到时间、电量那一条底下。
        // 11-30：原来是在顶上盖一条纸色，换成同一层底色后那一条量错了位置，把页首压住了一截。
        // 现在不盖东西了：只把滚动内容的「上边」剪在安全区顶（状态栏下沿），状态栏那一截露出的就是底下同一层底色；
        // 左右和下边不剪（翻月时月历会横着挪，底下要能滑到浮着的底栏后面）
        .clipShape(ClipTopEdgeOnly())
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .backgroundPreferenceValue(LunarHeaderBounds.self) { anchor in
            if let anchor {
                GeometryReader { geo in
                    let bounds = geo[anchor]
                    let s = bounds.width / 426
                    LunarArtwork(width: bounds.width, visible: bounds.maxY > 0 && !choosingAnniversary && !searching && editDay == nil && openEvent == nil)
                        .position(x: bounds.midX, y: bounds.maxY - 201*s)
                }
                .allowsHitTesting(false)
            }
        }
        .foregroundStyle(Cool.ink)
        // 137：切过来照样刷新；回前台 5 分钟内拉过就不再整页重拉（没告诉上柯的「走了」还是会再送）
        // 11-18 她：「底栏切换 tab，我们这里会有点卡」——每次切过来都整页重拉、拉回来又一样样重画。
        // 五分钟内拉过就只补没送上的（跟回前台一样）；日程照旧每次拉（很轻，柯刚记的号要马上出现）
        .task { await stores.refresh(month: month, onlyIfStale: true) }
        .onChange(of: scenePhase) { _, phase in if phase == .active { Task { await stores.refresh(month: month, onlyIfStale: true) } } }
        .onChange(of: month) { _, m in Task { await love.load(m); await bodyLog.load(m) } }
        .sheet(item: $faceDay) { day in faceSheet(day.date) }
        .sheet(item: $editingWeight) { entry in
            WeightEditor(entry: entry,
                         onSave: { saved in Task { await bodyLog.saveWeight(saved) } },
                         onDelete: { gone in Task { await bodyLog.deleteWeight(gone) } })
        }
        .sheet(item: $editingPoop) { log in
            PoopEditor(log: log, isNew: log.id.isEmpty,
                       onSave: { saved in Task { await bodyLog.savePoop(saved) } },
                       onDelete: { gone in Task { await bodyLog.deletePoop(gone) } })
        }
        .sheet(item: $editDay, onDismiss: { periods.clearStatus() }) { day in daySheet(day.date) }
        .sheet(item: $openEvent) { event in
            CalendarEventEditor(event: event, isNew: false) { saved in
                events.save(saved)
            } onDelete: { id in
                events.delete(id)
            }
            .presentationDetents([.medium, .large])
        }
        .sheet(isPresented: $searching) {
            LunarSearch(events: events.events) { date in
                face = .shift
                selectDate(date)
                searching = false
            }
        }
        .sheet(isPresented: $choosingAnniversary) { anniversarySheet }
        .fullScreenCover(item: $open) { entry in page(entry).swipeBackToClose { open = nil; Task { await book.load(); await notes.load() } } }
    }

    // MARK: 我们的日子

    private var ourDays: [OurDay] {
        vm.anniversaries.map { a in
            let n = numbers(a)
            let date = n.past ? a.date : Calendar.current.date(byAdding: .day, value: n.days, to: .now) ?? a.date
            return OurDay(id: a.id, title: Self.shortName(a), date: date,
                          days: n.days, countdown: !n.past)
        }
    }

    private func heroBlock(width: CGFloat, top: CGFloat) -> some View {
        let s = width / 426
        let height = max(180, 418*s - top)
        return ZStack(alignment: .topLeading) {
            HStack(spacing: 0) {
                Button(action: back) {
                    HStack(spacing: 12) {
                        Image(systemName: "chevron.left").font(.system(size: 19, weight: .light))
                        Text("我们").font(KeFont.title(19, .title3)).tracking(1)
                    }.frame(minHeight: 44).contentShape(Rectangle())
                }
                .accessibilityLabel("返回聊天")
                Spacer()
                Button { searching = true } label: {
                    Image(systemName: "magnifyingglass").frame(width: 44, height: 44)
                }.accessibilityLabel("查找日程").accessibilityIdentifier("lunar-search")
                Button {
                    if face != .shift { face = .shift; setExpanded(false) }
                    else { setExpanded(!expanded) }
                } label: {
                    Image(systemName: expanded && face == .shift ? "calendar.day.timeline.left" : "calendar")
                        .frame(width: 44, height: 44)
                }.accessibilityLabel(expanded ? "切换到周历" : "切换到月历")
                    .accessibilityIdentifier("lunar-calendar")
            }
            .font(.system(size: 21, weight: .light)).buttonStyle(.plain)
            .foregroundStyle(BloomInk.title).padding(.leading, 20).padding(.trailing, 14)
            TimelineView(.everyMinute) { _ in
                OurDaysHeader(name: Self.monthNames[Calendar.current.component(.month, from: month) - 1],
                              days: ourDays, selection: $heroID) { choosingAnniversary = true }
                    .frame(width: 198)
                    .scaleEffect(min(s, 1.10), anchor: .topLeading)
            }
            .padding(.leading, 24*s)
            .padding(.top, max(44, 113*s - top))
        }
        .frame(width: width, height: height, alignment: .topLeading)
        .anchorPreference(key: LunarHeaderBounds.self, value: .bounds) { $0 }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, -28)
    }

    private func setExpanded(_ value: Bool) {
        guard expanded != value else { return }
        if value { month = vm.startOfMonth(for: selectedDate) }
        else if !Calendar.current.isDate(selectedDate, equalTo: month, toGranularity: .month) {
            selectedDate = vm.isCurrentMonth(month) ? .now : month
        }
        withAnimation(reduceMotion ? nil : .timingCurve(0.17, 0.68, 0.16, 1, duration: value ? 0.51 : 0.405)) {
            expanded = value
        }
    }

    private func selectDate(_ date: Date) {
        selectedDate = date
        month = vm.startOfMonth(for: date)
        setExpanded(false)
    }

    private var weekOnly: Bool { face == .shift && !expanded }

    private func flip(_ step: Int) {
        if weekOnly {
            if let date = Calendar.current.date(byAdding: .day, value: 7 * step, to: selectedDate) {
                selectDate(date)
            }
        } else {
            month = vm.month(byAdding: step, to: month)
        }
    }

    /// 11-25 她：日历要能左右滑动翻月，不用去点那两个小箭头
    /// 11-30：月历上横着划才换月份——横向位移要大于竖向的 1.5 倍才接管；竖着划整个交给外面的翻页
    private static let monthSwipeRatio: CGFloat = 1.5

    private func monthSwipeChanged(dx: CGFloat, dy: CGFloat) {
        guard swiping || (abs(dx) > 12 && abs(dx) > abs(dy) * Self.monthSwipeRatio) else { return }
        swiping = true
        // 跟着手指走一点（带阻尼），让她觉得「抓住了」，不是松手后才动
        swipeX = reduceMotion ? 0 : dx * 0.45
    }

    private func monthSwipeEnded(dx: CGFloat, dy: CGFloat, predictedX: CGFloat) {
        let wasSwiping = swiping
        swiping = false
        if wasSwiping { tapQuietUntil = Date().addingTimeInterval(0.35) }
        let shouldFlip = wasSwiping && abs(dx) > abs(dy) * Self.monthSwipeRatio && (abs(dx) > 40 || abs(predictedX) > 90)
        guard shouldFlip else {
            withAnimation(.snappy(duration: 0.18)) { swipeX = 0 }
            return
        }
        let step = dx < 0 ? 1 : -1
        if reduceMotion {
            flip(step)
        } else {
            // 新的一月从手指来的那一侧滑进来
            var quiet = Transaction(); quiet.disablesAnimations = true
            withTransaction(quiet) {
                flip(step)
                swipeX = CGFloat(step) * 60
            }
            withAnimation(.snappy(duration: 0.2)) { swipeX = 0 }
        }
        UISelectionFeedbackGenerator().selectionChanged()
    }

    // MARK: 这一周 / 月历（原地展开）

    static let monthNames = ["一月", "二月", "三月", "四月", "五月", "六月", "七月", "八月", "九月", "十月", "十一月", "十二月"]
    private static let weekdayNames = ["一", "二", "三", "四", "五", "六", "日"]

    private var calendarHeader: some View {
        VStack(spacing: 0) {
            // 11-17：原来的「日历 · 亲密几次」换成「排班 · 奶茶 · 出恭」三面切换（亲密的小心照旧挂在排班那面的格子上）
            HStack(alignment: .center, spacing: 6) {
                CalendarFacePicker(face: $face).layoutPriority(1)
                Spacer(minLength: 4)
                // 137：点的范围放到 44×44，箭头本身不变
                Button { month = vm.month(byAdding: -1, to: month) } label: {
                    Image(systemName: "chevron.left").font(KeFont.body(12)).foregroundStyle(BloomInk.turn).frame(width: 36, height: 44).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("上个月")
                Button { if face == .shift { selectDate(.now) } else { month = vm.startOfMonth(for: .now) } } label: {
                    Text(Self.yearMonth(month)).font(KeFont.title(14, .body)).tracking(0.5)
                        .foregroundStyle(BloomInk.monthControl)
                        .lineLimit(1).fixedSize()
                        .frame(minWidth: 40, minHeight: 44).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                // 不用 .disabled：系统会把禁用的字自动调灰，年月就又退成背景了
                .accessibilityLabel(vm.monthTitle(for: month) + (vm.isCurrentMonth(month) ? "" : "，点一下回到本月"))
                Button { month = vm.month(byAdding: 1, to: month) } label: {
                    Image(systemName: "chevron.right").font(KeFont.body(12)).foregroundStyle(BloomInk.turn).frame(width: 36, height: 44).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("下个月")
            }
        }
        .foregroundStyle(Cool.secondary)
    }

    private var monthGrid: some View {
        let annDays = anniversaryKeys(month)
        // 11-29：只有六行，不用 LazyVGrid——懒加载会在滑的时候现搭格子，一卡一卡的
        let cells = vm.monthCells(for: month)
        let rows = stride(from: 0, to: cells.count, by: 7).map { Array(cells[$0..<min($0 + 7, cells.count)]) }
        return VStack(spacing: rows.count > 5 ? 0 : 4) {
            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                HStack(spacing: 0) {
                    ForEach(0..<7, id: \.self) { i in
                        if i < row.count, let date = row[i] { cell(date, anniversaries: annDays) }
                        else { Color.clear.frame(maxWidth: .infinity).frame(height: face == .shift ? 55 : 68) }
                    }
                }
            }
        }
    }

    /// 格子里那行字：取标题前 4 个字，去掉尾巴上的标点和空格（「复诊 · 抽血」不至于只剩「复诊 ·」）
    private static func cellLabel(_ event: CalendarEvent) -> String {
        let head = String(event.title.trimmingCharacters(in: .whitespaces).prefix(4))
        return head.trimmingCharacters(in: .whitespaces.union(.punctuationCharacters))
    }

    // MARK: 页首 + 月历

    // 周历和月历共用星期、排班标注和原来的当天编辑器。
    private var weekRow: some View {
        HStack(spacing: 0) {
            ForEach(LunarWeek.days(containing: selectedDate), id: \.self) { date in
                dayCell(date, anniversary: isAnniversary(date))
            }
        }
    }

    private var lunarGrid: some View {
        VStack(spacing: 0) {
            if !weekOnly { calendarHeader.transition(.opacity.combined(with: .move(edge: .top))) }
            HStack(spacing: 0) {
                ForEach(Self.weekdayNames, id: \.self) { name in
                    Text(name).font(KeFont.title(15, .body)).foregroundStyle(BloomInk.week)
                        .frame(maxWidth: .infinity).frame(height: 30).accessibilityHidden(true)
                }
            }.padding(.bottom, 5)
            Group {
                if weekOnly { weekRow }
                else { monthGrid }
            }
            .offset(x: swipeX)
            .id(face)
            .transition(.opacity)
        }
        .contentShape(Rectangle())
        .modifier(MonthSwipe(ratio: Self.monthSwipeRatio, onChanged: monthSwipeChanged, onEnded: monthSwipeEnded))
        .padding(.horizontal, -15)
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
    }

    @ViewBuilder private func heroAndCalendar(_ viewport: GeometryProxy) -> some View {
        heroBlock(width: min(515, viewport.size.width), top: max(viewport.safeAreaInsets.top, 44))
            .id("lunar-top")
        lunarGrid
        if face == .shift {
            Button { setExpanded(!expanded) } label: {
                Image(systemName: "chevron.down").font(.system(size: 15, weight: .regular))
                    .rotationEffect(.degrees(expanded ? 180 : 0))
                    .foregroundStyle(BloomInk.active)
                    .frame(maxWidth: .infinity, minHeight: 34).contentShape(Rectangle())
            }
            .buttonStyle(.plain).accessibilityIdentifier("lunar-expand")
            .accessibilityLabel(expanded ? "收回月历" : "展开月历")
            if !expanded {
                LunarJournal(date: selectedDate, events: events.events(on: selectedDate),
                             shift: vm.shift(on: selectedDate).map { vm.shiftDisplay($0, on: selectedDate) },
                             plan: vm.shiftPlan(on: selectedDate)?.timeSummary,
                             edit: { editDay = PondDay(date: selectedDate) }, open: { openEvent = $0 })
                    .id(Calendar.current.startOfDay(for: selectedDate))
                    .transition(.opacity)
            }
        }
    }

    /// 体重、出恭两面：页首 + 月历 + 下面的面板，整页一起滚（跟以前一样）
    private var classicScroll: some View {
        GeometryReader { viewport in
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                heroAndCalendar(viewport)
                Color.clear.frame(height: 28)
                if face == .weight {
                    WeightPanel(store: bodyLog, month: month, day: $weightDay) { editingWeight = $0 }
                        .padding(.top, 8).padding(.bottom, 20)
                } else {
                    PoopPanel(store: bodyLog, month: month, day: poopDay,
                              onAdd: { editingPoop = PoopLog(day: HomeReminderCoordinator.dayKey(poopDay)) },
                              onEdit: { editingPoop = $0 })
                        .padding(.top, 8).padding(.bottom, 18)
                }
            }
            .padding(.horizontal, 28)
            .padding(.bottom, 24 + dockInset)
        }
        .scrollIndicators(.hidden)
        }
    }

    // MARK: 月历、日程与概览共用一条滚动轴

    private var shiftScroll: some View {
        GeometryReader { viewport in
            ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    heroAndCalendar(viewport)

                    TimelineView(.everyMinute) { tick in
                        let upcoming = CalendarEvent.upcoming(events.events, now: tick.date)
                        VStack(alignment: .leading, spacing: 40) {
                            if !upcoming.isEmpty { upcomingSection(upcoming) }
                            monthOverview
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(.top, 16)
                    .padding(.bottom, 64 + dockInset)
                    .modifier(AgendaReveal(reduceMotion: reduceMotion))
                }
                .padding(.horizontal, 28)
                // 空日程、四行的短月也能上滑到概览，不用往月历下面塞一整屏空白。
                .frame(minHeight: viewport.size.height + 112, alignment: .top)
                .coordinateSpace(name: "us-calendar-content")
                .onGeometryChange(for: Bool.self) { geo in
                    geo.frame(in: .named("us-shift-viewport")).minY >= -46
                } action: { nearTop = $0 }
                .onGeometryChange(for: Bool.self) { geo in
                    geo.frame(in: .named("us-shift-viewport")).minY > 34
                } action: { pulled in
                    if pulled && !expanded { setExpanded(true) }
                }
            }
            .coordinateSpace(name: "us-shift-viewport")
            .scrollIndicators(.hidden)
            .simultaneousGesture(
                DragGesture(minimumDistance: 12, coordinateSpace: .named("us-shift-viewport"))
                    .onChanged { gesture in
                        if foldCandidate == nil {
                            let topOfGrid = min(viewport.size.width, 515) * 418 / 426 - max(viewport.safeAreaInsets.top, 44)
                            foldCandidate = expanded && nearTop && gesture.startLocation.y >= topOfGrid - 10
                                && gesture.startLocation.y < topOfGrid + 425
                        }
                    }
                    .onEnded { gesture in
                        defer { foldCandidate = nil }
                        let delta = gesture.translation
                        guard foldCandidate == true, expanded, delta.height < -66,
                              abs(delta.height) > abs(delta.width) * 1.5 else { return }
                        setExpanded(false)
                    }
            )
            .onChange(of: expanded) { _, isOpen in
                guard !isOpen else { return }
                // Wait for the scroll view to finish the finger-up transaction before re-anchoring.
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.06) {
                    guard !expanded else { return }
                    withAnimation(reduceMotion ? nil : .easeOut(duration: 0.31)) {
                        proxy.scrollTo("lunar-top", anchor: .top)
                    }
                }
            }
            .accessibilityIdentifier("us-shift-scroll")
            }
        }
    }

    private func upcomingSection(_ upcoming: [CalendarEvent]) -> some View {
        let shown = agendaExpanded ? upcoming[...] : upcoming.prefix(4)
        let hidden = upcoming.count - shown.count
        return VStack(spacing: 0) {
            ForEach(shown) { event in
                timelineRow(event, isLast: event.id == shown.last?.id)
            }
            if hidden > 0 {
                Button {
                    withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.32)) { agendaExpanded = true }
                } label: {
                    Text("还有 \(hidden) 件").font(KeFont.title(14, .body)).foregroundStyle(BloomInk.caption)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityHint("展开全部")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("接下来 \(upcoming.count) 件事")
        .accessibilityIdentifier("us-upcoming")
    }

    static func relativeDay(_ date: Date) -> String {
        let c = Calendar.current
        let days = c.dateComponents([.day], from: c.startOfDay(for: .now), to: c.startOfDay(for: date)).day ?? 0
        return days == 0 ? "今天" : days == 1 ? "明天" : days == 2 ? "后天" : "\(days) 天后"
    }

    private static func eventDetail(_ event: CalendarEvent) -> String {
        if event.title == "看医生", !event.note.isEmpty {
            let parts = event.note.components(separatedBy: "·").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
            return parts.dropFirst().joined(separator: " · ")
        }
        if !event.note.isEmpty { return event.note }
        return ""
    }
    private static func eventTitle(_ event: CalendarEvent) -> String {
        if event.title == "看医生", !event.note.isEmpty {
            return event.note.components(separatedBy: "·").first?.trimmingCharacters(in: .whitespaces) ?? event.title
        }
        return event.title
    }

    private static func reminderLabel(_ event: CalendarEvent) -> String {
        let minutes = event.reminderMinutes
        guard minutes.count == 1, let first = minutes.first else {
            return DayEventsSection.alertLine(event)
        }
        if first == 0 { return "准时提醒" }
        let label = CalendarAlertOption.label(minutes: first)
        return "提前 " + (label.hasSuffix("前") ? String(label.dropLast()) : label) + "提醒"
    }

    private func timelineRow(_ event: CalendarEvent, isLast: Bool) -> some View {
        let c = Calendar.current
        let weekday = Self.weekdayNames[(c.component(.weekday, from: event.start) + 5) % 7]
        let stamp = String(format: "%02d.%02d", c.component(.month, from: event.start), c.component(.day, from: event.start))
        let time = CalendarEventStore.timeFormatter.string(from: event.start)
        let relative = Self.relativeDay(event.start) + " · 周" + weekday
        let detail = Self.eventDetail(event)
        let title = Self.eventTitle(event)
        let reminder = Self.reminderLabel(event)
        let dateLabel = "\(c.component(.month, from: event.start)) 月 \(c.component(.day, from: event.start)) 日"
        let spoken = [dateLabel, relative, event.isVisit ? "就医" : "", title, time, detail, DayEventsSection.alertLine(event)]
            .filter { !$0.isEmpty }.joined(separator: "，")

        return Button { openEvent = event } label: {
            HStack(alignment: .top, spacing: 0) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(stamp).font(KeFont.bloomDate(24, .title2)).foregroundStyle(BloomInk.title)
                    Text(relative).font(KeFont.title(12, .caption)).foregroundStyle(BloomInk.monthControl)
                }
                .lineLimit(1).minimumScaleFactor(0.72)
                .frame(width: 80, alignment: .leading)
                .padding(.top, 18)

                // 线段高度由同一行的内容撑开，长诊室名换行也能与下一颗金点对齐。
                Color.clear.frame(width: 6)
                    .overlay(alignment: .top) {
                        Circle().fill(BloomInk.pin).frame(width: 6, height: 6).padding(.top, 28)
                    }
                    .background(alignment: .top) {
                        if !isLast {
                            Rectangle().fill(BloomInk.timeline).frame(width: 0.6)
                                .padding(.top, 38).padding(.bottom, -24)
                        }
                    }
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 5) {
                    Text(title).font(KeFont.title(17, .body).weight(.medium)).tracking(0.8)
                        .foregroundStyle(BloomInk.figure).lineLimit(2)
                    if !detail.isEmpty {
                        Text(detail).font(KeFont.body(13)).lineLimit(event.isVisit ? 3 : 2)
                    }
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Image(systemName: event.reminderMinutes.isEmpty ? "bell.slash" : "bell")
                            .font(KeFont.body(11)).foregroundStyle(BloomInk.time)
                        Text(reminder).font(KeFont.body(12))
                    }
                }
                .foregroundStyle(BloomInk.reminder)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.leading, 20).padding(.trailing, 6).padding(.vertical, 20)

                Text(time).font(KeFont.bloomDate(22, .title3)).monospacedDigit()
                    .foregroundStyle(BloomInk.time).fixedSize().padding(.top, 19)
            }
            .frame(minHeight: detail.isEmpty ? 94 : 110, alignment: .top)
            .fixedSize(horizontal: false, vertical: true)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .accessibilityLabel(spoken)
        .accessibilityIdentifier("us-timeline-" + event.id)
        .accessibilityHint("打开这个日程")
    }

    /// 按以前几次的间隔推下一次大概哪天来（至少有两次记录；推出来在今天以后 45 天内才写）
    private var nextPeriodGuess: Date? {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd"
        let starts = periods.records.compactMap { f.date(from: $0.start_date) }.sorted()
        guard starts.count >= 2, let last = starts.last else { return nil }
        let gaps = zip(starts, starts.dropFirst()).map { $1.timeIntervalSince($0) / 86_400 }.filter { $0 >= 18 && $0 <= 45 }
        guard !gaps.isEmpty else { return nil }
        let cycle = gaps.reduce(0, +) / Double(gaps.count)
        let next = last.addingTimeInterval(cycle.rounded() * 86_400)
        let days = next.timeIntervalSince(Calendar.current.startOfDay(for: .now)) / 86_400
        return days > 0 && days <= 45 ? next : nil
    }

    private var monthOverview: some View {
        let c = Calendar.current
        let number = c.component(.month, from: month)
        let days = (c.range(of: .day, in: .month, for: month) ?? 1..<31).compactMap { c.date(byAdding: .day, value: $0 - 1, to: month) }
        let periodDays = days.filter(isPeriod)
        let love = days.reduce(0) { $0 + self.love.count(on: $1) }
        let shifts = days.compactMap { d in vm.shift(on: d).map { vm.shiftDisplay($0, on: d) } }
        let early = shifts.filter { $0.contains("早") }.count, assist = shifts.filter { $0.contains("副") }.count
        let md: (Date) -> String = { "\(c.component(.month, from: $0)).\(c.component(.day, from: $0))" }
        return VStack(alignment: .leading, spacing: 24) {
            HStack(alignment: .firstTextBaseline) {
                Text(Self.monthNames[number - 1] + "概览").font(KeFont.title(19).weight(.medium))
                    .tracking(1).foregroundStyle(BloomInk.title)
                    .accessibilityLabel("\(number) 月概览")
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                Text("只有你们看得到").font(KeFont.body(12)).foregroundStyle(BloomInk.reminder)
            }
            HStack(spacing: 0) {
                overviewCell("生理期", periodDays.count, "天",
                             periodDays.isEmpty ? "这个月没有" : "\(md(periodDays.first!)) – \(md(periodDays.last!))")
                Rectangle().fill(BloomInk.separator).frame(width: 0.5).padding(.vertical, 8)
                overviewCell("亲密", love, "次", "本月")
                Rectangle().fill(BloomInk.separator).frame(width: 0.5).padding(.vertical, 8)
                overviewCell("上班", shifts.count, "天", "早 \(early) · 副 \(assist)")
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, -8)
        }
    }

    private func overviewCell(_ title: String, _ number: Int, _ unit: String, _ foot: String) -> some View {
        VStack(spacing: 6) {
            Text(title).font(KeFont.title(14, .body)).tracking(1)
            HStack(alignment: .lastTextBaseline, spacing: 4) {
                Text("\(number)").font(KeFont.bloomDate(32, .title)).foregroundStyle(BloomInk.title)
                    .contentTransition(.numericText(value: Double(number)))
                Text(unit).font(KeFont.title(13, .caption))
            }
            Text(foot).font(KeFont.bloomDate(13, .caption)).foregroundStyle(BloomInk.reminder)
                .lineLimit(1).minimumScaleFactor(0.8)
        }
        .foregroundStyle(BloomInk.caption)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    /// 图例（她给的第 1 张）
    private var calendarLegend: some View {
        let item: (AnyView, String) -> AnyView = { mark, text in
            AnyView(HStack(spacing: 5) { mark; Text(text).font(KeFont.body(12)).foregroundStyle(Cool.secondary) })
        }
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 14) {
                item(AnyView(Capsule().fill(Cool.period).frame(width: 22, height: 11)), "生理期")
                item(AnyView(Image(systemName: "heart.fill").font(.system(size: 10)).foregroundStyle(Cool.heart)), "亲密")
                item(AnyView(Image(systemName: "sparkle").font(.system(size: 11)).foregroundStyle(KeTag.star)), "纪念日 / 生日")
                item(AnyView(Circle().fill(Cool.mauve).frame(width: 5, height: 5)), "有安排")
            }
            HStack(spacing: 14) {
                item(AnyView(Capsule().fill(KeTag.morning.fill).overlay(Capsule().strokeBorder(KeTag.morning.edge, lineWidth: 1)).frame(width: 22, height: 11)), "早班")
                item(AnyView(Capsule().fill(KeTag.assist.fill).frame(width: 22, height: 11)), "副班")
                item(AnyView(Capsule().fill(KeTag.doctor.fill).frame(width: 22, height: 11)), "就医")
            }
        }
        .accessibilityHidden(true)
    }

    private func upcomingRow(_ event: CalendarEvent) -> some View {
        let c = Calendar.current
        let weekday = Self.weekdayNames[(c.component(.weekday, from: event.start) + 5) % 7]
        let time = event.start.formatted(.dateTime.hour().minute())
        // 11-28 她：「这个 tab 太大了，提醒多了装不下」——改成一行一条的小卡：左边小日期、中间标题、右边周几时间，
        // 一屏能看四五条，再多在下面那块里往上滑
        return HStack(spacing: 12) {
            VStack(spacing: -1) {
                Text("\(c.component(.month, from: event.start))月").font(.system(size: 11, weight: .medium))
                Text("\(c.component(.day, from: event.start))").font(.system(size: 15, weight: .semibold)).monospacedDigit()
            }
            .foregroundStyle(Cool.lilacText)
            .frame(width: 36, height: 36)
            .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color.white.opacity(0.8)))
            Text(Self.upcomingLine(event)).font(.system(size: 15, weight: .medium)).foregroundStyle(Cool.ink)
                .lineLimit(1)
            Spacer(minLength: 6)
            if let said = event.symptoms, !said.isEmpty {
                // 有记下要跟医生说的，挂一个小点提示点进去看
                Circle().fill(Cool.lilac).frame(width: 5, height: 5).accessibilityHidden(true)
            }
            Text("周\(weekday) \(time)").font(.system(size: 12)).foregroundStyle(Cool.lilacText.opacity(0.85))
                .lineLimit(1).fixedSize()
        }
        .padding(.vertical, 8).padding(.leading, 12).padding(.trailing, 16)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Cool.lilacSoft))
        .overlay(alignment: .leading) { Capsule().fill(Cool.lilac).frame(width: 3).padding(.vertical, 10) }
        .padding(.bottom, 8)
        .contentShape(Rectangle())
        .onTapGesture { openEvent = event }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityHint("打开这个日程")
    }

    /// 看病的写「广脑 李启荣 · 江村二楼诊室11 · 序号13」（备注里前两截 + 序号那截），别的事写标题
    static func upcomingLine(_ event: CalendarEvent) -> String {
        guard event.title == "看医生", !event.note.isEmpty else { return event.title }
        let parts = event.note.components(separatedBy: "·").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        var shown = Array(parts.prefix(2))
        if let number = parts.dropFirst(2).first(where: { $0.contains("序号") }) { shown.append(number) }
        return shown.joined(separator: " · ")
    }

    private static func yearMonth(_ date: Date) -> String {
        let c = Calendar.current
        let year = c.component(.year, from: date)
        return year == c.component(.year, from: .now)
            ? "\(c.component(.month, from: date)) 月"
            : "\(year) 年 \(c.component(.month, from: date)) 月"
    }

    @ViewBuilder private func cell(_ date: Date, anniversaries: Set<String>) -> some View {
        switch face {
        case .shift: dayCell(date, anniversary: anniversaries.contains(HomeReminderCoordinator.dayKey(date)))
        case .weight:
            WeightDayCell(date: date, entry: bodyLog.weight(on: date),
                          selected: Calendar.current.isDate(date, inSameDayAs: weightDay)) { weightDay = date }
        case .poop:
            PoopDayCell(date: date, logs: bodyLog.poopLogs(on: date),
                        selected: Calendar.current.isDate(date, inSameDayAs: poopDay)) { poopDay = date }
        }
    }

    /// 奶茶 / 粑粑 / 亲密那几面，月历下面写这个月一共多少
    private var faceSummary: some View {
        let line: String
        switch face {
        case .weight: line = ""
        case .poop:
            let gap = bodyLog.daysSinceLastPoop()
            line = "这个月出恭 \(bodyLog.poopMonth(month)) 次" + (gap.map { $0 == 0 ? " · 今天有过了" : " · 上一次是 \($0) 天前" } ?? "")
        case .shift: line = ""
        }
        return VStack(alignment: .leading, spacing: 6) {
            Text(line).font(Cool.song(13, .subheadline)).foregroundStyle(Cool.ink)
            Text("点哪一天就改哪一天，柯也看得到；跟柯说一声他也会帮你记。")
                .font(Cool.tiny()).foregroundStyle(Cool.secondary)
            if let error = bodyLog.error {
                Text(error).font(Cool.tiny()).foregroundStyle(Cool.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private func faceSheet(_ date: Date) -> some View {
        switch face {
        case .weight:
            EmptyView()   // 体重点一天是选中那天，记在下面的按钮里
        case .poop:
            EmptyView()   // 出恭点一天是在日历下面列出来（PoopPanel）
        case .shift:
            EmptyView()
        }
    }

    /// 一天：Didot 数字，下面就是班次；今天淡蓝圆底，月经淡粉圆底，纪念日 ☾、亲密小心挂在右上
    private func dayCell(_ date: Date, anniversary: Bool) -> some View {
        let selected = Calendar.current.isDate(date, inSameDayAs: selectedDate)
        let isToday = Calendar.current.isDateInToday(date)
        let period = isPeriod(date)
        let times = love.count(on: date)
        let dayEvents = events.events(on: date)
        let shiftName = vm.shift(on: date).map { vm.shiftDisplay($0, on: date) }
        let visit = dayEvents.contains(where: \.isVisit)
        let label = shiftName ?? dayEvents.first.map(Self.cellLabel)
        let shown = visit ? CalendarEvent.visitLabel(shift: shiftName)
            : label.map { typeSize >= .accessibility1 ? String($0.prefix(1)) : $0 }
        return Button {
            // 刚滑过月就不算点了这一天
            guard !swiping, Date() > tapQuietUntil else { return }
            if selected && weekOnly { editDay = PondDay(date: date) }
            else { selectDate(date) }
        } label: {
            VStack(spacing: 3) {
                Text("\(Calendar.current.component(.day, from: date))")
                    .font(KeFont.bloomDate(18)).fontWeight(selected ? .medium : .regular).monospacedDigit()
                    .foregroundStyle(selected ? BloomInk.selected : BloomInk.dateColor(date))
                    .lineLimit(1).minimumScaleFactor(0.7)
                    .frame(width: 30, height: 30)
                    .background(Circle().fill(selected ? BloomInk.today : .clear))
                    .overlay(Circle().strokeBorder(selected ? BloomInk.active : isToday ? KeColor.accent : .clear, lineWidth: 1))
                    .overlay(alignment: .topTrailing) {
                        if anniversary || (!dayEvents.isEmpty && shiftName != nil && !visit) || dayEvents.count > 1 {
                            Circle().fill(BloomInk.pin).frame(width: 4, height: 4).offset(x: 2, y: 1)
                        }
                    }
                    .overlay(alignment: .topLeading) {
                        if times > 0 {
                            Image(systemName: "heart.fill").font(KeFont.body(8)).foregroundStyle(BloomInk.entry)
                                .offset(x: -3)
                        }
                    }
                if let shown {
                    Text(shown)
                        .font(KeFont.title(12, .caption)).tracking(0.5)
                        .lineLimit(1).minimumScaleFactor(0.7)
                        .foregroundStyle(BloomInk.entry)
                        .frame(height: 20)
                } else {
                    Color.clear.frame(height: 20)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 55, maxHeight: 55, alignment: .top)
            .background(alignment: .top) { if period { periodBand(date) } }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(vm.calendarDayAccessibilityLabel(date) + (period ? "，月经" : "") + (anniversary ? "，纪念日" : "")
                            + (times > 0 ? "，亲密 \(times) 次" : "")
                            + (visit ? "，就医" : "")
                            + (dayEvents.isEmpty ? "" : "，\(dayEvents.count) 个日程"))
        .accessibilityHint(selected && weekOnly ? "编辑这一天的日程、排班、月经和亲密" : "查看这一天，再点一次编辑")
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier(vm.calendarDayIdentifier(date))
        .contextMenu {
            Button { editDay = PondDay(date: date) } label: { Label("编辑这一天", systemImage: "square.and.pencil") }
            Text(times > 0 ? "这天亲密 \(times) 次" : "这天还没有亲密记录")
            Button { Task { await love.setCount(times + 1, on: date) } } label: { Label("加一次", systemImage: "plus") }
            if times > 0 { Button { Task { await love.setCount(times - 1, on: date) } } label: { Label("减一次", systemImage: "minus") } }
        }
    }

    // 1116：荷包、食单、纸条不要了，药盒挪到「柯的」那朵花里——这页只剩在一起的日子和日历。
    // 那几页的代码留着（page(_:)），食单以后接进记忆库。

    // MARK: 纪念日

    // 106：她选了方案 B——寄语收成一行小字，纪念日放大当主角，点名字换成别的纪念日。
    private var hero: Anniversary? { vm.anniversaries.first { $0.id == heroID } ?? vm.anniversaries.first }

    static func shortName(_ a: Anniversary) -> String {
        ["together": "在一起", "confession": "表白日", "mine": "我的生日", "ke": "柯的生日"][a.id] ?? a.title
    }
    /// 1116 她：生日往回数（还有 N 天），纪念日往前数（在一起 N 天，一天比一天大）。
    /// 生日不一定带「每年」这个标记（服务器回来的可能没有），按 id / 名字再兜一层；
    /// 「管理日期」里加的、还没到的日子（比如「下次见面」）也当倒数。
    /// 每年来一次的日子（生日）；它们按「下一次是几月几号」倒数
    private func isRecurring(_ a: Anniversary) -> Bool {
        a.isLunar || a.isYearly || a.id == "mine" || a.id == "ke" || a.title.contains("生日")
    }

    private func countsDown(_ a: Anniversary) -> Bool {
        isRecurring(a) || a.date > Date.now
    }

    private func numbers(_ a: Anniversary) -> (days: Int, past: Bool) {
        if countsDown(a) {
            // 每年生日按下一次倒数，一次性日子按实际日期，跨年也不折算。
            return (isRecurring(a) ? vm.daysUntil(a) : vm.daysAhead(to: a.date), false)
        }
        // 和柯的计日口径一致，当天是第一天。
        return (vm.daysTogether(since: a.date) + 1, true)
    }

    private var anniversarySheet: some View {
        OurDaysPicker(days: ourDays, selected: hero?.id, line: line) { id in
            heroID = id
            choosingAnniversary = false
        } reload: {
            Task { await vm.loadReminders() }
        }
    }

    // MARK: 当天面板

    /// 经期那几天连成一条粉色的块：前一天也在经期就和左边接上，后一天也在就和右边接上；
    /// 一周的头（周一）、尾（周日）和经期的头尾收成小圆角
    private func periodBand(_ date: Date) -> some View {
        let c = Calendar.current
        let weekday = c.component(.weekday, from: date)   // 1 = 周日，2 = 周一
        let prev = c.date(byAdding: .day, value: -1, to: date).map(isPeriod) ?? false
        let next = c.date(byAdding: .day, value: 1, to: date).map(isPeriod) ?? false
        let left = !prev || weekday == 2, right = !next || weekday == 1
        // 11-28 她：「姨妈期前后都是圆的，就是（）这样的」——两头半圆，像一颗胶囊；
        // 粉块只包住数字，矮一点，不再压到下面「副班」那行小字
        let r: CGFloat = 10.5
        return UnevenRoundedRectangle(topLeadingRadius: left ? r : 0, bottomLeadingRadius: left ? r : 0,
                                      bottomTrailingRadius: right ? r : 0, topTrailingRadius: right ? r : 0,
                                      style: .continuous)
            .fill(BloomInk.range)
            .frame(height: 21)
            .padding(.top, 4.5)
            .padding(.leading, left ? 4 : 0)
            .padding(.trailing, right ? 12 : 0)
            .accessibilityHidden(true)
    }

    /// 11-28 她：过去的日子也要能改姨妈期。看这一天跟哪一次挨着，给最顺手的一两个按钮。
    @ViewBuilder private func pastPeriodControls(_ date: Date) -> some View {
        let key = HomeReminderCoordinator.dayKey(date)
        let records = periods.records
        let inside = records.first { r in
            let end = periods.shownEnd(of: r)
            let marked = periods.pendingEnds[r.id] != nil || r.end_date != nil
            return r.start_date <= key && (marked ? key < end || key == r.start_date : key <= end)
        }
        // 走了的那天（粉色后面紧挨着的空白那天）
        let endsHere = records.first { r in (periods.pendingEnds[r.id] ?? r.end_date) == key }
        let startsNext = records.first { $0.start_date == PeriodStore.dayKey(key, plus: 1) }
        // 今天：「来了 / 走了」右上角已经有，这里只在今天落在某一次里时给「删掉这一次」
        let isToday = key == periods.today
        if key <= periods.today, !isToday || inside != nil {
            HStack(spacing: 8) {
                if let r = inside {
                    if r.start_date != key {
                        periodPill("这天就走了") { Task { await periods.setEnd(r, to: key) } }
                    }
                    periodPill("删掉这一次", quiet: true) { deletingPeriod = r }
                } else if let r = endsHere, let next = PeriodStore.dayKey(key, plus: 1) {
                    periodPill("这天还在") { Task { await periods.setEnd(r, to: next) } }
                } else if let r = startsNext {
                    periodPill("这天就来了") { Task { await periods.moveStart(r, to: key) } }
                } else {
                    periodPill("这天来了") { Task { await periods.addStart(on: key) } }
                }
                Spacer(minLength: 0)
            }
            .disabled(periods.saving)
            .padding(.horizontal, 20).padding(.top, 8)
            .confirmationDialog("删掉这一次？", isPresented: Binding(get: { deletingPeriod != nil }, set: { if !$0 { deletingPeriod = nil } }),
                                titleVisibility: .visible) {
                Button("删掉", role: .destructive) {
                    if let r = deletingPeriod { Task { await periods.delete(r) } }
                    deletingPeriod = nil
                }
                Button("先不删", role: .cancel) { deletingPeriod = nil }
            } message: {
                if let r = deletingPeriod { Text("\(r.start_date) 那次会从日历上拿掉，柯那边也会删。") }
            }
        }
    }

    private func periodPill(_ title: String, quiet: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(KeFont.body(14, .medium))
                .foregroundStyle(quiet ? KeColor.accentText : Color.white)
                .padding(.horizontal, 16).frame(height: 36)
                .background(Capsule().fill(quiet ? KeColor.accentSoft : KeColor.accent))
        }
        .buttonStyle(.plain)
    }

    private func isPeriod(_ date: Date) -> Bool {
        let key = HomeReminderCoordinator.dayKey(date)
        // 127 她：「昨天还是粉色的显示来了，我不舒服」——她点了「走了」的那天就不染粉了
        return periods.records.contains { record in
            let end = periods.shownEnd(of: record)
            let marked = periods.pendingEnds[record.id] != nil || record.end_date != nil
            return record.start_date <= key && (marked ? key < end || key == record.start_date : key <= end)
        }
    }
    /// 这个月哪几天是纪念日：一个月算一次（以前每画一格都把农历换算一遍）
    private func anniversaryKeys(_ month: Date) -> Set<String> {
        Set(vm.monthCells(for: month).compactMap { $0 }.filter(isAnniversary).map(HomeReminderCoordinator.dayKey))
    }

    private func isAnniversary(_ date: Date) -> Bool {
        let c = Calendar.current
        return vm.anniversaries.contains {
            if let m = $0.lunarMonth, let d = $0.lunarDay { return LunarDay.matches(date, month: m, day: d) }
            return c.component(.month, from: $0.date) == c.component(.month, from: date) && c.component(.day, from: $0.date) == c.component(.day, from: date)
        }
    }

    private static let dayTitleFormatter: DateFormatter = {
        let f = DateFormatter(); f.locale = Locale(identifier: "zh_CN"); f.dateFormat = "M月d日 EEE"
        return f
    }()

    /// 点一天：排班（沿用原来的排班编辑），月经来了 / 走了。
    /// 137：最上面写点的是哪一天、右上「关上」；整张面板一个样子（细宋体、粉白强调色）
    private func daySheet(_ date: Date) -> some View {
        VStack(spacing: 0) {
            // 1118 她给的稿：上面「日期 + 今日安排」，下面一张张卡片
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(Self.dayTitleFormatter.string(from: date)).font(Ink.song(12)).foregroundStyle(Ink.secondary)
                    Text("今日安排").font(Ink.song(21)).tracking(2).foregroundStyle(Ink.primary)
                        .accessibilityAddTraits(.isHeader)
                }
                Spacer()
                Button { editDay = nil } label: {
                    Image(systemName: "xmark").font(.system(size: 13, weight: .medium))
                        .foregroundStyle(Ink.secondary)
                        .frame(width: 36, height: 36)
                        .background(Circle().fill(Ink.primary.opacity(0.05)))
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("关上")
                .accessibilityIdentifier("day-sheet-close")
            }
            .padding(.horizontal, 20).padding(.top, 32).padding(.bottom, 8)

            ScrollView {
                VStack(spacing: 10) {
                    sheetCard {
                        DayEventsSection(store: events, date: date)
                        // 1118 稿子上有这句：那天没排日程就说一声
                        if events.events(on: date).isEmpty {
                            Text("今天还没有日程")
                                .font(Ink.song(12)).foregroundStyle(Ink.secondary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, 24).padding(.top, 6).padding(.bottom, 12)
                        }
                    }

                    sheetCard {
                        HStack {
                            Text("月经记录").font(Ink.song(15)).foregroundStyle(Ink.primary)
                            Spacer()
                            // 11-28 她点开 26 号，按了右上角「今天来了」——那是记在今天（28 号）的，又多出一条。
                            // 不是今天的那天就不放「今天…」，只放下面那一天自己的按钮
                            if Calendar.current.isDateInToday(date) { PeriodCalendarControls(store: periods) }
                        }
                        .padding(.horizontal, 20).padding(.top, 9)

                        // 11-28：不是今天的那天，也能改这一天（以前只能记今天）
                        // 11-28：今天也要能删掉（她误点出来一条 28 号的，今天的面板里只有「今天来了/走了」删不掉）
                        pastPeriodControls(date)
                        Text(periods.summary).font(Ink.song(12)).foregroundStyle(Ink.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 20).padding(.top, 6)
                            .accessibilityIdentifier("period-summary")
                        periodSyncRow
                        Text("记录状态会自动更新周期信息")
                            .font(Ink.song(11.5)).foregroundStyle(Ink.secondary.opacity(0.8))
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 20).padding(.top, 2).padding(.bottom, 9)
                    }

                    sheetCard {
                        HStack {
                            Text("亲密记录").font(Ink.song(15)).foregroundStyle(Ink.primary)
                            Spacer()
                            let times = love.count(on: date)
                            Button { Task { await love.setCount(times - 1, on: date) } } label: {
                                Image(systemName: "minus").frame(width: 40, height: 40).contentShape(Rectangle())
                            }.disabled(times == 0).accessibilityLabel("减一次")
                            Text("\(times) 次").font(Ink.song(15)).monospacedDigit().frame(minWidth: 52)
                            Button { Task { await love.setCount(times + 1, on: date) } } label: {
                                Image(systemName: "plus").frame(width: 40, height: 40).contentShape(Rectangle())
                            }.accessibilityLabel("加一次")
                        }
                        .foregroundStyle(Ink.accent)
                        .padding(.horizontal, 20).padding(.top, 8)

                        Text("轻点 + 记录今天的次数")
                            .font(Ink.song(11.5)).foregroundStyle(Ink.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 20).padding(.top, 2)
                        if let error = love.error {
                            Text(error).font(Ink.song(12)).foregroundStyle(Ink.secondary)
                                .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 20)
                        }
                        Color.clear.frame(height: 9)
                    }

                    sheetCard {
                        HStack {
                            Text("今日班次").font(Ink.song(15)).foregroundStyle(Ink.primary)
                            Spacer()
                            Text("选择一项").font(Ink.song(11.5)).foregroundStyle(Ink.secondary)
                        }
                        .padding(.horizontal, 20).padding(.top, 9)

                        ScheduleEditorSheet(model: vm, date: date,
                                            currentShift: vm.shift(on: date),
                                            currentNote: vm.shiftNote(on: date),
                                            showsTitle: false) { shift, note in
                            vm.setShift(shift, note: note, on: date); editDay = nil
                        }
                        .padding(.bottom, 4)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 6)
                .padding(.bottom, 24)
            }
            .scrollIndicators(.hidden)
        }
        // 1118 她：底下不要空着一大块，也别顶到最上面——按内容高度停在下面，想拉到全屏也能拉
        .presentationDetents([.fraction(0.87), .large])
        .presentationBackground(paper)
        .foregroundStyle(Ink.primary)
    }

    /// 1118：「今日安排」里的一张卡片（里面先包一层 VStack，背景才会整块，不会一行一条）
    private func sheetCard<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 0) { content() }
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(Ink.primary.opacity(0.035))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(Ink.line.opacity(0.45), lineWidth: 0.7)
            )
    }

    /// 137：经期记没记上，在面板里直接说；没告诉上柯的「走了」给一个「再告诉柯一次」
    @ViewBuilder private var periodSyncRow: some View {
        if periods.hasUnsentEnd && !periods.saving {
            Button { Task { await periods.syncEnds() } } label: {
                Text("再告诉柯一次").font(Ink.song(13)).foregroundStyle(Ink.accent).frame(minHeight: 44).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 24)
            .accessibilityIdentifier("period-retry-sync")
        } else if let status = periods.status {
            Text(status).font(Ink.song(12)).foregroundStyle(Ink.secondary)
                .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 24).padding(.top, 2)
        }
        if let error = periods.error {
            Button { Task { await periods.load() } } label: {
                Text(error).font(Ink.song(12)).foregroundStyle(Ink.accent).frame(minHeight: 44).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 24)
        }
    }

    @ViewBuilder private func page(_ e: PondEntry) -> some View {
        let close = { open = nil; Task { await book.load(); await notes.load() } }
        switch e {
        case .purse: PursePage(store: book, paper: paper, onClose: close)
        case .menu: MenuPage(store: book, paper: paper, onClose: close)
        case .meds: MedsPage(store: book, paper: paper, onClose: close)
        case .notes: NotesPage(notes: notes, api: book.api, paper: paper, onClose: close)
        }
    }
}

struct PondDay: Identifiable { let date: Date; var id: Date { date } }

enum PondEntry: String, Identifiable {
    case purse, menu, notes, meds
    var id: String { rawValue }
    var title: String { ["purse": "荷包", "menu": "食单", "notes": "纸条", "meds": "药盒"][rawValue]! }
    var sub: String { ["purse": "Bourse", "menu": "Menu", "notes": "Billets", "meds": "Remèdes"][rawValue]! }
}

/// 140：「我们」页清冷水彩的颜色和字（Design/UsWatercolorReview/cool.css）。
/// 原型里的浅字太淡（班次 #94a1b3 约 2.6:1），这里正文、班次、星期都加深到 4.5:1 以上；只有装饰的斜体英文和箭头用淡色。
/// 11-17 她：「设置的那个统一，就应该统一所有的背景颜色」——「我们」「柯的」原来是一套冷的蓝灰（纸偏蓝、字蓝灰），
/// 跟设置、聊天的暖墨对不上。现在纸跟她在「主题色」里挑的那张走，字、线、强调色都用设置那套暖墨（Ink）。
enum Cool {
    // 11-28 换成「柯的设计规范」（KE-DESIGN.md / Theme.swift 的 KeColor）：这页的颜色都从那里来。
    // 纸色照旧跟她在素笺里挑的走。
    static var paper: Color { CamelliaPalette.stored().paper }
    static var ink: Color { KeColor.ink }
    static var number: Color { KeColor.ink }
    static var secondary: Color { KeColor.inkSoft }
    static var mauve: Color { KeColor.accent }
    static var faint: Color { KeColor.inkSoft.opacity(0.6) }
    static var line: Color { KeColor.line }
    static var today: Color { KeColor.accent }
    /// 经期：藕粉淡一层（浅底 accentSoft 在纸上几乎看不出来）
    static var period: Color { KeColor.accent.opacity(0.24) }
    static var heart: Color { KeColor.accent }
    static var pink: Color { KeColor.accent }          // 今天的圆、选中的下划线、有事的小圆点
    static var pinkSoft: Color { KeColor.accentSoft }
    static var pinkText: Color { KeColor.accentText }
    static var lilac: Color { KeColor.note }           // 提醒卡：奶油粉（跟今天的藕粉区分开）
    static var lilacSoft: Color { KeColor.noteSoft }
    static var lilacText: Color { KeColor.noteText }
    /// 11-25 她：要锁屏时钟那种衬线数字。锁屏那档是苹果的 New York（系统自带衬线），
    /// 取不到就退回 Didot，不至于变成无衬线。
    private static let numberFont: String = {
        // 11-25 她定的：Source Serif 4 正体（跟中文的思源宋体是一套字形，小字号也清楚）
        // 11-25：包里那份字体的 PostScript 名是 SourceSerif4Roman-Regular（原来找 SourceSerif4-Regular 找不到，悄悄退回了 Didot）
        for name in ["SourceSerif4Roman-Regular", "SourceSerif4-Regular", "Source Serif 4", "SourceSerif4"]
        where UIFont(name: name, size: 12) != nil {
            return name
        }
        return "Didot"
    }()
    static func didot(_ size: CGFloat, _ style: Font.TextStyle) -> Font { .custom(numberFont, size: size, relativeTo: style) }
    static func didotItalic(_ size: CGFloat, _ style: Font.TextStyle) -> Font { .custom("Didot-Italic", size: size, relativeTo: style) }
    /// 跟 Ink.song 同一款思源宋体细字，只是跟着系统字号放大
    /// 思源宋体：13 号以上用极细（原型的宋体是细的），更小的用细一档
    static func song(_ size: CGFloat, _ style: Font.TextStyle) -> Font {
        .custom(size >= 13 ? "NotoSerifSC-ExtraLight" : "NotoSerifSC-Light", size: size, relativeTo: style)
    }
    /// 星期、班次、小标签：原型用的是系统无衬线细字，小字号下比宋体干净
    static func tiny(_ style: Font.TextStyle = .caption2) -> Font { .system(style).weight(.light) }
}

// MARK: - 「我们」页的数据，按线路各留一份

/// 137：以前每次切到别的页再回来，「我们」整页重建、几样数据全部重新联网，寄语先闪一下英文默认那句。
/// 现在每条线路只建一份（一个 APIClient），换页回来先画上次的，再在后台悄悄刷新。
@MainActor final class UsPondStores {
    private static var all: [String: UsPondStores] = [:]
    static func shared(_ line: ChatLine) -> UsPondStores {
        if let stores = all[line.rawValue] { return stores }
        let stores = UsPondStores(line: line)
        all[line.rawValue] = stores
        return stores
    }

    let vm: UsViewModel
    let periods: PeriodStore
    let notes: StickyNotesStore
    let book: NotebookStore
    let love: LoveLogStore
    /// 11-17 奶茶、粑粑
    let bodyLog: BodyLogStore
    /// 寄语在手机上留一份：刚开 App、还没拉到时先画上次那句
    private(set) var savedVerse: (en: String, zh: String)?
    private let verseKey: String
    private var lastLoad: Date?
    private var loading: Task<Void, Never>?
    static let foregroundGap: TimeInterval = 5 * 60

    private init(line: ChatLine) {
        let api = APIClient(baseURL: line.apiBaseURL)
        vm = UsViewModel(api: api)
        periods = PeriodStore(api: api, scope: line.rawValue)
        notes = StickyNotesStore(api: api, scope: line.rawValue)
        book = NotebookStore(api: api)
        love = LoveLogStore(api: api, scope: line.rawValue)
        bodyLog = BodyLogStore(api: api, scope: line.rawValue)
        CalendarEventStore.shared.attach(api)
        verseKey = "us.verse." + line.rawValue
        if let saved = UserDefaults.standard.stringArray(forKey: verseKey), saved.count == 2 { savedVerse = (saved[0], saved[1]) }
    }

    /// 拉一遍。放在不跟着页面走的 Task 里：拉到一半切走了也会拉完，不会被取消、错写成「没接上」。
    /// onlyIfStale（回前台）：5 分钟内好好拉过就不再整页重拉，只把没告诉上柯的「走了」再送一次。
    func refresh(month: Date, onlyIfStale: Bool = false) async {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-ui-test-many-events") { return }
        #endif
        if let loading { await loading.value; return }
        // 11-16：日程每次都拉（柯刚记的号要马上出现），很轻
        Task { await CalendarEventStore.shared.sync() }
        if onlyIfStale, let lastLoad, Date().timeIntervalSince(lastLoad) < Self.foregroundGap {
            if periods.hasUnsentEnd { await periods.syncEnds() }
            return
        }
        let task = Task { @MainActor [vm, periods, notes, book, love, bodyLog] in
            async let a: Void = vm.loadReminders()
            async let b: Void = periods.load()
            async let c: Void = notes.load()
            async let d: Void = book.load()
            async let e: Void = love.load(month)
            async let f: Void = bodyLog.load(month)
            async let g: Void = bodyLog.loadWeights()
            _ = await (a, b, c, d, e, f, g)
        }
        loading = task
        await task.value
        loading = nil
        if let verse = book.snapshot?.verse {
            savedVerse = (verse.en, verse.zh)
            UserDefaults.standard.set([verse.en, verse.zh], forKey: verseKey)
        }
        // 有一样没接上就不算拉过，回前台还会再拉
        let ok = periods.error == nil && !book.loadFailed && vm.reminderLoadError == nil
        lastLoad = ok ? .now : nil
    }
}

/// 11-30：月历上左右划换月份，但不碰上下划。
/// iOS 18 起 SwiftUI 的 DragGesture 放在 ScrollView 里会把竖着的划也吃掉，所以换成 UIKit 的横向 pan：
/// 一开始就看方向，不是明显横着划（横向 > 竖向 × 1.5）就根本不开始，竖着划原样交给外面的滚动；点格子不受影响。
/// iOS 17 没有这个问题，照旧用 DragGesture（同样的 1.5 倍判断）。
private struct MonthSwipe: ViewModifier {
    let ratio: CGFloat
    let onChanged: (_ dx: CGFloat, _ dy: CGFloat) -> Void
    let onEnded: (_ dx: CGFloat, _ dy: CGFloat, _ predictedX: CGFloat) -> Void

    func body(content: Content) -> some View {
        if #available(iOS 18.0, *) {
            content.gesture(HorizontalPan(ratio: ratio, onChanged: onChanged, onEnded: onEnded))
        } else {
            content.simultaneousGesture(
                DragGesture(minimumDistance: 10)
                    .onChanged { onChanged($0.translation.width, $0.translation.height) }
                    .onEnded { onEnded($0.translation.width, $0.translation.height, $0.predictedEndTranslation.width) }
            )
        }
    }
}

@available(iOS 18.0, *)
private struct HorizontalPan: UIGestureRecognizerRepresentable {
    let ratio: CGFloat
    let onChanged: (_ dx: CGFloat, _ dy: CGFloat) -> Void
    let onEnded: (_ dx: CGFloat, _ dy: CGFloat, _ predictedX: CGFloat) -> Void

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator(ratio: ratio) }

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let pan = UIPanGestureRecognizer()
        pan.delegate = context.coordinator
        pan.cancelsTouchesInView = false   // 点格子照常是点
        return pan
    }

    func handleUIGestureRecognizerAction(_ pan: UIPanGestureRecognizer, context: Context) {
        let t = pan.translation(in: pan.view)
        switch pan.state {
        case .changed:
            onChanged(t.x, t.y)
        case .ended, .cancelled, .failed:
            // 跟 DragGesture 的 predictedEndTranslation 差不多：按松手时的速度再往前推一小段
            let v = pan.velocity(in: pan.view)
            onEnded(t.x, t.y, t.x + v.x * 0.25)
        default:
            break
        }
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        let ratio: CGFloat
        init(ratio: CGFloat) { self.ratio = ratio }

        /// 只有明显横着划才开始；竖着、斜着都不开始，外面的 ScrollView 自己接
        func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
            guard let pan = recognizer as? UIPanGestureRecognizer else { return true }
            let v = pan.velocity(in: pan.view)
            let t = pan.translation(in: pan.view)
            let x = abs(v.x) + abs(t.x), y = abs(v.y) + abs(t.y)
            return x > y * ratio
        }
    }
}

/// 11-30：只剪上边——上边对齐这块的顶，左右、下边都放得很宽，等于不剪
private struct ClipTopEdgeOnly: Shape {
    func path(in rect: CGRect) -> Path {
        Path(CGRect(x: rect.minX - 1000, y: rect.minY, width: rect.width + 2000, height: rect.height + 1000))
    }
}

/// 只用滚动距离驱动首次显现；金线、圆点和文字在同一层，回滑不会错开。
private struct AgendaReveal: ViewModifier {
    let reduceMotion: Bool
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @State private var progress: CGFloat = 0

    func body(content: Content) -> some View {
        let t = voiceOver ? 1 : progress
        content
            .opacity(t * t * (3 - 2 * t))
            .offset(y: reduceMotion ? 0 : 12 * (1 - t))
            .allowsHitTesting(t > 0.5)
            .accessibilityHidden(t == 0)
            .onGeometryChange(for: CGFloat.self) { geometry in
                let origin = geometry.frame(in: .named("us-calendar-content")).minY
                let y = geometry.frame(in: .named("us-shift-viewport")).minY
                let offset = max(0, origin - y)
                return reduceMotion ? (offset > 4 ? 1 : 0) : min(1, offset / 96)
            } action: { progress = $0 }
    }
}

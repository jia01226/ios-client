import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

// 140：「我们」页换成清冷水彩（Design/UsWatercolorReview，她 10-29 定的）：
// 页首团子小鱼依偎无叶山茶、Didot 细数字；日期下面就是班次，不再单列班次卡片；月历在首页原地展开收起；
// 荷包、食单、药盒、纸条两列纯文字。锦鲤池拿掉了（换之前的样子在 backup/us-pond-before-watercolor-1029 分支）。
// 数据照旧是真的：纪念日、排班、月经、亲密、寄语都沿用 UsViewModel / PeriodStore / LoveLogStore / 小本子；
// 1116 她：一屏放下不用滑——月历常驻展开（不再有周历、展开收起）；荷包、纸条、「柯留下的话」拿掉，药盒挪去「柯的」，
// 食单以后挪进记忆库；日历里能记看医生这类日程、到点提醒（CalendarEvents.swift），有日程的那天挂个小点。
// 点一天还是打开原来那张当天面板（排班、月经来了走了、亲密几次）。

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
    /// 12-03 她：「日期变了，数字跟着跳着变」——记着上次给她看的天数；今天第一次打开先摆上次那个数，再跳到今天的
    @AppStorage("us.hero.lastNumber") private var heroLastNumber = ""
    @State private var heroHopFrom: String?
    /// 11-25 她：「翻月有点卡，还容易误触到具体日子」——月历跟着手指走；在滑就不算点格子
    @State private var swipeX: CGFloat = 0
    @State private var swiping = false
    @State private var tapQuietUntil = Date.distantPast
    /// 1116：她自己记的日程（看医生的号），存在这台手机上
    @ObservedObject private var events = CalendarEventStore.shared
    @State private var floating = false
    /// 11-17 她：「天数是滚轮滑动，改成往上滑」——这次往哪边滚（往上划 = 下一个，数字从下面滚上来）
    @State private var rollingUp = true
    @State private var editDay: PondDay?
    /// 11-28 删掉某一次经期前先问一声
    @State private var deletingPeriod: RemotePeriod?
    /// 11-17 她：「点进去就弹窗出来」——日历下面那行一点，直接弹出这个日程
    @State private var openEvent: CalendarEvent?
    @State private var open: PondEntry?
    @State private var choosingAnniversary = false
    @State private var managingDates = false
    @AppStorage("us.hero.anniversary") private var heroID = "together"
    /// 126：底栏浮在页面上，滚到最底时让出它那一截
    @Environment(\.floatingDockInset) private var dockInset
    /// 11-30：排班那面分两页——第一页页首 + 月历，第二页接下来 + 概览；翻到哪页
    @State private var usPage: UsPage? = .calendar
    /// 第一页的高度（= 底栏以上一整屏），翻页吸附就吸在这个位置
    @State private var pageHeight: CGFloat = 0
    /// 第二页正在屏幕上：提醒卡一张张淡入、概览数字从 0 滚上去
    @State private var agendaOnScreen = false
    @State private var overviewRevealed = false
    /// 提醒卡多于 4 张时，点「还有 N 件」才全部展开
    @State private var agendaExpanded = false
    /// 翻页吸附记着「上一次停在哪」，下一次划就拿它判断往哪边翻（不靠速度的正负）
    @State private var pageSnapMemory = UsPageSnapMemory()

    private var paper: Color { Cool.paper }

    init(line: ChatLine) {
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
        // 11-17 她：「日历占满空间了，不要再往下了，直接做里面的回滚」——整页不滚，
        // 天数和月历钉住，只有下面的日程在自己那一块里上下滑
        // 11-28 她给的新样子（图例、彩色班次、接下来、本月概览）一屏放不下：整页一起往下滑
        // 11-30 她：排班那面改成两页翻页（往下划一次整页到第二页，往上划一次回来）；体重、出恭两面照旧整页滚
        Group {
            if face == .shift { shiftPages } else { classicScroll }
        }
        // 往上滑时字不要钻到时间、电量那一条底下。
        // 11-30：原来是在顶上盖一条纸色，换成同一层底色后那一条量错了位置，把页首压住了一截。
        // 现在不盖东西了：只把滚动内容的「上边」剪在安全区顶（状态栏下沿），状态栏那一截露出的就是底下同一层底色；
        // 左右和下边不剪（翻月时月历会横着挪，底下要能滑到浮着的底栏后面）
        .clipShape(ClipTopEdgeOnly())
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        // 11-30 她选「最统一」：不再铺纸，透出底下跟聊天同一层底色（RootTabView 的 AppAtmosphere）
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
        .sheet(isPresented: $choosingAnniversary) { anniversarySheet }
        .sheet(isPresented: $managingDates, onDismiss: { Task { await vm.loadReminders() } }) {
            CompanionPages(page: .anniversaries, line: line).environmentObject(Theme.shared)
        }
        .fullScreenCover(item: $open) { entry in page(entry).swipeBackToClose { open = nil; Task { await book.load(); await notes.load() } } }
    }

    // MARK: 页首：在一起的日子 + 团子小鱼

    private var verseEn: String { book.snapshot?.verse?.en ?? stores.savedVerse?.en ?? "With you, even ordinary days shine." }
    private var verseZh: String { book.snapshot?.verse?.zh ?? stores.savedVerse?.zh ?? "和你一起，平常的日子也有光。" }

    private func eyebrow(_ a: Anniversary) -> String { a.id == "together" ? "在一起的日子" : Self.shortName(a) }

    private var heroBlock: some View {
        // 插画浮在右上，字照常从左排到右：插画在天数旁边，下面两行字从它底下过（不再跟插画抢同一行的宽度）
        ZStack(alignment: .topTrailing) {
            VStack(alignment: .leading, spacing: 0) {
                // 1116 她：左右转一下就能换日子（在一起、我的生日、柯的生日……），数字跟着转过去
                Group {
                    if let a = hero {
                        let n = numbers(a)
                        // 106：点名字换成别的纪念日（还有几天、今天是……）
                        // 11-17 她：「上面的说明也会动」——名字原地淡入淡出，不跟着走
                        Button { choosingAnniversary = true } label: {
                            Text(eyebrow(a)).font(KeFont.body(12, .medium)).tracking(2)
                                .foregroundStyle(Cool.pinkText)
                                .id("eyebrow-" + a.id)
                                .transition(.opacity)
                                .frame(minHeight: 32, alignment: .leading).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("换一个纪念日，现在是\(Self.shortName(a))")
                        .accessibilityIdentifier("us-anniversary-pick")
                        // 11-17 她：「天数是滚轮滑动，改成往上滑」——一格窗口里，旧的数字往上滚出去、新的从下面滚上来
                        ZStack(alignment: .bottomLeading) {
                            HStack(alignment: .lastTextBaseline, spacing: 6) {
                                let shown = (a.id == "together" ? heroHopFrom : nil) ?? n.number
                                Text(shown).font(n.number == "今天" ? KeFont.title(36, .largeTitle) : KeFont.number(56))
                                    .foregroundStyle(Cool.number).lineLimit(1).minimumScaleFactor(0.6)
                                    .monospacedDigit()
                                    // 变了的那几位往上一跳、落下来是新的数，没变的那位不动
                                    .contentTransition(reduceMotion ? .identity : .numericText(countsDown: false))
                                    .animation(reduceMotion ? nil : .spring(response: 0.45, dampingFraction: 0.55), value: shown)
                                Text(n.unit).font(KeFont.title(22)).foregroundStyle(Cool.ink)
                            }
                            .id("number-" + a.id)
                            .transition(rollTransition)
                        }
                        .frame(maxWidth: .infinity, minHeight: 68, maxHeight: 68, alignment: .bottomLeading)
                        .clipped()
                        .accessibilityElement(children: .combine)
                        .accessibilityHint("往上划换下一个日子，往下划换回上一个")
                    }
                }
                // 原型那两行：一句中文、一行斜体英文（她：留白克制，日期那行挪到纪念日面板里看）
                Text(verseZh).font(KeFont.title(14, .footnote)).tracking(0.6).lineSpacing(6).foregroundStyle(Cool.secondary)
                    .lineLimit(2).fixedSize(horizontal: false, vertical: true).padding(.top, 10)
                Text(verseEn).font(KeFont.script(18, .footnote)).tracking(0.4).lineSpacing(3).foregroundStyle(Cool.faint)
                    .lineLimit(2).fixedSize(horizontal: false, vertical: true).padding(.top, 7)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Image("UsFishCamellia").resizable().scaledToFit()
                .containerRelativeFrame(.horizontal) { w, _ in min(190, w * 0.44) }
                .offset(x: 16, y: floating ? -14 : -9)
                // 11-16 她：「日历下方的提醒在动」——以前用 withAnimation(repeatForever) 起浮，
                // 同一拍里排出来的日程行也被卷进这个永远来回的动画，一直上下晃。动画只挂在小鱼自己身上。
                .animation(reduceMotion ? nil : .easeInOut(duration: 3.4).repeatForever(autoreverses: true), value: floating)
                .opacity(0.92)
                // 1116 她：点小鱼也能挑日子（加生日、纪念日）
                .contentShape(Rectangle())
                .onTapGesture { choosingAnniversary = true }
                .accessibilityHidden(true)
        }
        // 1116：整块都能划（插画上也行），不是只有字那一小块
        .contentShape(Rectangle())
        .simultaneousGesture(heroSwipe)
        .sensoryFeedback(.selection, trigger: heroID)
        // 小鱼轻轻浮着；系统开了「减弱动态效果」就不动
        .onAppear {
            heroHop()
            guard !reduceMotion, !floating else { return }
            floating = true
        }
        .onChange(of: scenePhase) { _, phase in if phase == .active { heroHop() } }
    }

    /// 12-03：在一起的天数跟上次给她看的不一样（过了零点、隔天第一次打开），先摆旧数，半秒后跳到今天的
    private func heroHop() {
        guard let a = vm.anniversaries.first(where: { $0.id == "together" }) else { return }
        let now = numbers(a).number
        defer { heroLastNumber = now }
        guard !reduceMotion, !heroLastNumber.isEmpty, heroLastNumber != now, heroHopFrom == nil else { return }
        heroHopFrom = heroLastNumber
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { heroHopFrom = nil }
    }

    /// 11-17 她：「左滑卡卡的」「改成往上滑」——手指划的时候什么都不跟着动（以前整块跟手走、每帧重排，就卡），
    /// 松手时看方向：往上划换下一个，往下划换回上一个，数字像滚轮一样滚一格，轻轻震一下。
    private var heroSwipe: some Gesture {
        DragGesture(minimumDistance: 12)
            .onEnded { value in
                let dy = value.translation.height, dx = value.translation.width
                guard abs(dy) > abs(dx) * 1.2,
                      abs(dy) > 28 || abs(value.predictedEndTranslation.height) > 90 else { return }
                cycleAnniversary(dy < 0 ? 1 : -1)
            }
    }

    private var rollTransition: AnyTransition {
        guard !reduceMotion else { return .opacity }
        return .asymmetric(
            insertion: .move(edge: rollingUp ? .bottom : .top).combined(with: .opacity),
            removal: .move(edge: rollingUp ? .top : .bottom).combined(with: .opacity)
        )
    }

    /// 1116：换到上/下一个纪念日——先转到侧面，换完再从另一侧转回来（像翻牌）
    private func cycleAnniversary(_ step: Int) {
        let list = vm.anniversaries
        guard list.count > 1 else { return }
        let index = list.firstIndex { $0.id == heroID } ?? 0
        let next = list[(index + step + list.count) % list.count]
        guard next.id != heroID else { return }
        guard !reduceMotion else { heroID = next.id; return }
        // 先把方向定下来、画一遍，旧数字才知道该往哪边滚出去；下一拍再换
        rollingUp = step > 0
        DispatchQueue.main.async {
            withAnimation(.spring(response: 0.46, dampingFraction: 0.92)) { heroID = next.id }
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
        let flip = wasSwiping && abs(dx) > abs(dy) * Self.monthSwipeRatio && (abs(dx) > 40 || abs(predictedX) > 90)
        guard flip else {
            withAnimation(.snappy(duration: 0.18)) { swipeX = 0 }
            return
        }
        let step = dx < 0 ? 1 : -1
        if reduceMotion {
            month = vm.month(byAdding: step, to: month)
        } else {
            // 新的一月从手指来的那一侧滑进来
            var quiet = Transaction(); quiet.disablesAnimations = true
            withTransaction(quiet) {
                month = vm.month(byAdding: step, to: month)
                swipeX = CGFloat(step) * 60
            }
            withAnimation(.snappy(duration: 0.2)) { swipeX = 0 }
        }
        UISelectionFeedbackGenerator().selectionChanged()
    }

    // MARK: 这一周 / 月历（原地展开）

    private static var mondayCalendar: Calendar { var c = Calendar.current; c.firstWeekday = 2; return c }
    private static let monthNames = ["一月", "二月", "三月", "四月", "五月", "六月", "七月", "八月", "九月", "十月", "十一月", "十二月"]
    private static let weekdayNames = ["一", "二", "三", "四", "五", "六", "日"]

    private var calendarHeader: some View {
        VStack(spacing: 0) {
            // 11-17：原来的「日历 · 亲密几次」换成「排班 · 奶茶 · 出恭」三面切换（亲密的小心照旧挂在排班那面的格子上）
            HStack(alignment: .center, spacing: 6) {
                CalendarFacePicker(face: $face)
                Spacer(minLength: 4)
                // 137：点的范围放到 44×44，箭头本身不变
                Button { month = vm.month(byAdding: -1, to: month) } label: {
                    Image(systemName: "chevron.left").font(.system(size: 14, weight: .medium)).foregroundStyle(Cool.pink).frame(width: 36, height: 44).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("上个月")
                // 不在本月时点年月回到本月（原来那个「回到本月」挪到这里，顶上放不下了）
                Button { if !vm.isCurrentMonth(month) { month = vm.startOfMonth(for: .now) } } label: {
                    // 11-28 她：「优化视觉层级」——年月是日历的标题，跟数字一个颜色、大一号；箭头退到最淡
                    // 11-30 统一：年月用宋体；今年只写「11 月」，别的年份才带年
                    Text(Self.yearMonth(month)).font(KeFont.title(18))
                        .foregroundStyle(vm.isCurrentMonth(month) ? Cool.ink : Cool.mauve)
                        .lineLimit(1).fixedSize()
                        .frame(minHeight: 44).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                // 不用 .disabled：系统会把禁用的字自动调灰，年月就又退成背景了
                .accessibilityLabel(vm.monthTitle(for: month) + (vm.isCurrentMonth(month) ? "" : "，点一下回到本月"))
                Button { month = vm.month(byAdding: 1, to: month) } label: {
                    Image(systemName: "chevron.right").font(.system(size: 14, weight: .medium)).foregroundStyle(Cool.pink).frame(width: 36, height: 44).contentShape(Rectangle())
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
        return VStack(spacing: 10) {
            HStack(spacing: 0) {
                ForEach(Self.weekdayNames, id: \.self) { name in
                    Text(name).font(KeFont.body(12)).foregroundStyle(Cool.secondary)
                        .frame(maxWidth: .infinity).frame(height: 30).accessibilityHidden(true)
                }
            }
            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                HStack(spacing: 0) {
                    ForEach(0..<7, id: \.self) { i in
                        if i < row.count, let date = row[i] { cell(date, anniversaries: annDays) }
                        else { Color.clear.frame(maxWidth: .infinity).frame(height: 68) }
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

    // MARK: 页首 + 月历（两种排法共用）

    @ViewBuilder private var heroAndCalendar: some View {
        // 10-31 她：最上面不要标题。右上那枚月牙是 RootTabView 画的，页面从它下面起
        // 11-29：页首不再挂「左右划翻月」——整页往下滑时每一下都被它先接住判断一遍，滑着卡
        heroBlock.padding(.top, 0)
        // 11-30 她：页首下面那道细线去掉，月历往上挪
        // 1116：一屏放下——月历常驻展开，翻月的箭头并进标题那一行
        calendarHeader.padding(.top, 4)
        // 11-28 她：图例不要
        // 换一面就是一整张新的月历：旧的淡出，新的从下面轻轻浮上来
        // 11-28 她：不要最外面的框（卡片拿掉，月历直接铺在纸上）
        monthGrid
            .offset(x: swipeX)
            // 11-30：竖着划不再被它拦住（之前按在月历上往上划翻不到第二页）
            .modifier(MonthSwipe(ratio: Self.monthSwipeRatio,
                                 onChanged: monthSwipeChanged,
                                 onEnded: monthSwipeEnded))
            .id(face)
            .transition(reduceMotion ? .opacity : .asymmetric(insertion: .opacity.combined(with: .offset(y: 12)),
                                                              removal: .opacity))
            .padding(.horizontal, -4)
            .padding(.top, 2)
    }

    /// 体重、出恭两面：页首 + 月历 + 下面的面板，整页一起滚（跟以前一样）
    private var classicScroll: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                heroAndCalendar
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
            .padding(.top, 8)
            .padding(.bottom, 24 + dockInset)
        }
        .scrollIndicators(.hidden)
    }

    // MARK: 11-30 排班那面：两页翻页

    /// 翻页时离开的那页淡出、进来的那页淡入并轻轻上浮；慢、柔、不弹
    private static let pageFade = ScrollTransitionConfiguration.animated(.easeInOut(duration: 0.6)).threshold(.visible(0.6))

    private var shiftPages: some View {
        let still = reduceMotion
        return ScrollView {
            VStack(spacing: 0) {
                // 第一页：页首 + 月历，正好一屏（底栏以上）
                VStack(alignment: .leading, spacing: 0) { heroAndCalendar }
                    .padding(.horizontal, 28)
                    .padding(.top, 8)
                    .padding(.bottom, dockInset)
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                    .containerRelativeFrame(.vertical, alignment: .top)
                    .onGeometryChange(for: CGFloat.self, of: { $0.size.height }) { pageHeight = $0 }
                    .id(UsPage.calendar)
                    .scrollTransition(still ? .identity : Self.pageFade) { [still] content, phase in
                        content
                            .opacity(still || phase.isIdentity ? 1 : 0)
                            .offset(y: still ? 0 : phase.value * 12)
                    }
                // 第二页：接下来 + 概览，在这一屏里上下居中；展开全部后可以变长、照常往下滚
                VStack(alignment: .leading, spacing: 40) {
                    upcomingSection
                    monthOverview
                }
                // 11-30 她：概览不要被撑满——这一组只按内容自己的高度，再整组在第二页里上下居中
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 28)
                .padding(.vertical, 24)
                .padding(.bottom, dockInset)
                .frame(maxWidth: .infinity, minHeight: pageHeight > 0 ? pageHeight : nil)
                .id(UsPage.agenda)
                .scrollTransition(still || agendaExpanded ? .identity : Self.pageFade) { [still] content, phase in
                    content
                        .opacity(still || phase.isIdentity ? 1 : 0)
                        .offset(y: still ? 0 : phase.value * 12)
                }
            }
            .scrollTargetLayout()
        }
        .scrollIndicators(.hidden)
        .scrollTargetBehavior(UsPageSnap(split: pageHeight, memory: pageSnapMemory))
        // 从体重 / 出恭切回来是一张新的滚动区，从第一页开始
        .onAppear { pageSnapMemory.settled = 0 }
        .scrollPosition(id: $usPage)
        .onChange(of: usPage) { _, page in pageChanged(page) }
    }

    private func pageChanged(_ page: UsPage?) {
        let onAgenda = page == .agenda
        guard onAgenda != agendaOnScreen else { return }
        if reduceMotion {
            agendaOnScreen = onAgenda
            overviewRevealed = true
            return
        }
        if onAgenda {
            agendaOnScreen = true   // 卡片各自带错开的延迟淡入（见 upcomingSection）
            // 11-30：翻到第二页才让概览的数字从 0 滚到真实的数
            withAnimation(.easeOut(duration: 1.2).delay(0.35)) { overviewRevealed = true }
        } else {
            // 回到第一页：等第二页淡出完了再悄悄归零，下次翻过去还能再浮一次、再滚一次
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) {
                guard usPage != .agenda else { return }
                var quiet = Transaction(); quiet.disablesAnimations = true
                withTransaction(quiet) {
                    agendaOnScreen = false
                    overviewRevealed = false
                }
            }
        }
    }

    // MARK: 接下来（日历下面的日程行）

    /// 1116 她：「提醒在下面，就是多几行，比如预约几号去哪里看医生挂号」。
    /// 只列今天起最近的 6 条，按时间排；点一行还是打开那天的面板。
    private var upcomingSection: some View {
        let upcoming = Array(
            events.events
                .filter { $0.start >= Calendar.current.startOfDay(for: .now) }
                .sorted { $0.start < $1.start }
                .prefix(30)
        )
        let guess = nextPeriodGuess
        _ = guess
        let count = upcoming.count
        return VStack(alignment: .leading, spacing: 12) {
            // 11-30 她：「接下来 · N 件事」那行字和中间的小点都不要了；读屏还是先读这一句
            Color.clear.frame(height: 0)
                .accessibilityElement()
                .accessibilityLabel("接下来 \(count) 件事")
                .accessibilityAddTraits(.isHeader)
            if count == 0 {
                Text("这几天没有要记着的事").font(KeFont.body(14)).foregroundStyle(Cool.secondary)
            } else {
                // 11-28 她比完选了卡片
                // 11-30：一屏放不下时最多 4 张，多的点「还有 N 件」再展开
                let shown = agendaExpanded ? upcoming : Array(upcoming.prefix(4))
                let hidden = count - shown.count
                let calm = reduceMotion || agendaOnScreen
                VStack(spacing: 10) {
                    ForEach(Array(shown.enumerated()), id: \.element.id) { index, event in
                        upcomingCard(event)
                            // 翻到第二页时一张张错开淡入、轻轻上浮；减弱动态效果时直接显示
                            .opacity(calm ? 1 : 0)
                            .offset(y: calm ? 0 : 16)
                            .animation(reduceMotion ? nil : .easeOut(duration: 0.6).delay(0.2 + Double(min(index, 4)) * 0.12),
                                       value: agendaOnScreen)
                    }
                    if hidden > 0 {
                        Button {
                            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.4)) { agendaExpanded = true }
                        } label: {
                            Text("还有 \(hidden) 件").font(KeFont.body(13)).foregroundStyle(KeColor.inkSoft)
                                .frame(maxWidth: .infinity, minHeight: 44)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityHint("展开全部")
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityIdentifier("us-upcoming")
    }

    static func relativeDay(_ date: Date) -> String {
        let c = Calendar.current
        let days = c.dateComponents([.day], from: c.startOfDay(for: .now), to: c.startOfDay(for: date)).day ?? 0
        return days == 0 ? "今天" : days == 1 ? "明天" : days == 2 ? "后天" : "\(days) 天后"
    }
    /// 「明天 · 周日 18:30」「3 天后 · 周二 14:00」
    private static func whenLine(_ date: Date) -> String {
        let c = Calendar.current
        let days = c.dateComponents([.day], from: c.startOfDay(for: .now), to: c.startOfDay(for: date)).day ?? 0
        let rel = days == 0 ? "今天" : days == 1 ? "明天" : days == 2 ? "后天" : "\(days) 天后"
        let weekday = weekdayNames[(c.component(.weekday, from: date) + 5) % 7]
        return "\(rel) · 周\(weekday) \(date.formatted(.dateTime.hour().minute()))"
    }
    /// 标题下面那行小字：看医生写诊室、序号；有提醒写「柯会提前…提醒」
    private static func eventDetail(_ event: CalendarEvent) -> String {
        if event.title == "看医生", !event.note.isEmpty {
            let parts = event.note.components(separatedBy: "·").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
            return parts.dropFirst().joined(separator: " · ")
        }
        if !event.note.isEmpty { return event.note }
        // 11-30 统一：每张卡都重复「柯会提前…提醒」是说明书式小字，去掉
        return ""
    }
    private static func eventTitle(_ event: CalendarEvent) -> String {
        if event.title == "看医生", !event.note.isEmpty {
            return event.note.components(separatedBy: "·").first?.trimmingCharacters(in: .whitespaces) ?? event.title
        }
        return event.title
    }

    /// 时间线（她给的第 3 张）：竖线 + 小圆圈，第一行是「明天 · 周日 18:30」，第二行标题，第三行细节
    private func upcomingTimeline(_ items: [CalendarEvent], guess: Date?) -> some View {
        struct Row: Identifiable { let id: String; let date: Date; let when: String; let title: String; let detail: String; let tint: Color; let event: CalendarEvent? }
        var rows = items.map { e in
            Row(id: e.id, date: e.start, when: Self.whenLine(e.start), title: Self.eventTitle(e), detail: Self.eventDetail(e),
                tint: e.title == "看医生" ? KeTag.doctor.text : Cool.pinkText, event: e)
        }
        if let guess {
            let c = Calendar.current
            rows.append(Row(id: "period-guess", date: guess,
                            when: "约 \(c.component(.month, from: guess)) 月 \(c.component(.day, from: guess)) 日前后 · 按周期推测",
                            title: "生理期可能开始", detail: "只有你们看得到", tint: Cool.pinkText, event: nil))
        }
        rows.sort { $0.date < $1.date }
        return VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(rows.enumerated()), id: \.element.id) { i, row in
                HStack(alignment: .top, spacing: 14) {
                    VStack(spacing: 0) {
                        Circle().strokeBorder(row.tint, lineWidth: 2).frame(width: 16, height: 16).padding(.top, 2)
                        if i < rows.count - 1 { Rectangle().fill(Cool.line).frame(width: 2).frame(maxHeight: .infinity) }
                    }
                    .frame(width: 16)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(row.when).font(KeFont.body(13, .semibold)).foregroundStyle(row.tint)
                        Text(row.title).font(KeFont.body(17, .semibold)).foregroundStyle(Cool.ink)
                        if !row.detail.isEmpty {
                            Text(row.detail).font(KeFont.body(13)).foregroundStyle(Cool.secondary).lineLimit(2)
                        }
                    }
                    .padding(.bottom, 20)
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
                .onTapGesture { if let e = row.event { openEvent = e } }
                .accessibilityElement(children: .combine)
            }
        }
        .padding(.horizontal, 20).padding(.top, 20).padding(.bottom, 4)
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Color.white))
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(Cool.line, lineWidth: 1))
    }

    /// 卡片（她给的第 2 张）：白卡细边，左边粉色日期块，中间标题和小字，右边周几时间
    private func upcomingCard(_ event: CalendarEvent) -> some View {
        let c = Calendar.current
        let weekday = Self.weekdayNames[(c.component(.weekday, from: event.start) + 5) % 7]
        let detail = Self.eventDetail(event)
        // 11-30 统一：按规范的提醒卡——奶油粉浅底、左边 3pt 奶油粉竖条、白底小日期块；不描边、不加阴影
        return HStack(spacing: 12) {
            VStack(spacing: 0) {
                Text("\(c.component(.month, from: event.start)) 月").font(KeFont.body(10, .medium)).foregroundStyle(KeColor.noteText)
                Text("\(c.component(.day, from: event.start))").font(KeFont.number(20, .title3)).foregroundStyle(KeColor.ink).monospacedDigit()
            }
            .frame(width: 44, height: 48)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.white))
            VStack(alignment: .leading, spacing: 4) {
                Text(Self.eventTitle(event)).font(KeFont.body(15, .medium)).foregroundStyle(KeColor.ink).lineLimit(1)
                if !detail.isEmpty { Text(detail).font(KeFont.body(12)).foregroundStyle(KeColor.inkSoft).lineLimit(1) }
            }
            Spacer(minLength: 6)
            // 11-28 她：时间前面加「明天 · 周日」「后天 · 周一」「4 天后 · 周三」
            VStack(alignment: .trailing, spacing: 3) {
                Text(Self.relativeDay(event.start) + " · 周\(weekday)").font(KeFont.body(12, .medium)).foregroundStyle(KeColor.noteText)
                Text(event.start.formatted(.dateTime.hour().minute())).font(KeFont.body(12)).foregroundStyle(KeColor.inkSoft)
            }
            .fixedSize()
        }
        .padding(.vertical, 10)
        .padding(.leading, 15)
        .padding(.trailing, 14)
        .background(alignment: .leading) {
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 12, style: .continuous).fill(KeColor.noteSoft)
                Rectangle().fill(KeColor.note).frame(width: 3)
            }
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .contentShape(Rectangle())
        .onTapGesture { openEvent = event }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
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

    /// 11 月概览（她给的第 2 张）：生理期几天、亲密几次、上班几天
    private var monthOverview: some View {
        let c = Calendar.current
        let days = (c.range(of: .day, in: .month, for: month) ?? 1..<31).compactMap { c.date(byAdding: .day, value: $0 - 1, to: month) }
        let periodDays = days.filter(isPeriod)
        let love = days.reduce(0) { $0 + self.love.count(on: $1) }
        let shifts = days.compactMap { d in vm.shift(on: d).map { vm.shiftDisplay($0, on: d) } }
        let early = shifts.filter { $0.contains("早") }.count, assist = shifts.filter { $0.contains("副") }.count
        let md: (Date) -> String = { "\(c.component(.month, from: $0))/\(c.component(.day, from: $0))" }
        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text("\(c.component(.month, from: month)) 月概览").font(KeFont.body(18, .semibold)).foregroundStyle(Cool.ink)
                Spacer()
                Text("只有你们看得到").font(KeFont.body(13)).foregroundStyle(Cool.secondary)
            }
            HStack(spacing: 0) {
                overviewCell("生理期", periodDays.count, "天",
                             periodDays.isEmpty ? "这个月没有" : "\(md(periodDays.first!)) – \(md(periodDays.last!))", tint: Cool.pinkText)
                Rectangle().fill(Cool.line).frame(width: 1).padding(.vertical, 8)
                overviewCell("亲密", love, "次", "本月", tint: Cool.heart)
                Rectangle().fill(Cool.line).frame(width: 1).padding(.vertical, 8)
                overviewCell("上班", shifts.count, "天", "早 \(early) · 副 \(assist)", tint: Cool.ink)
            }
            // 11-30 她：外框不要，只留两条细竖线把三栏分开；竖线只跟字一样高
            .fixedSize(horizontal: false, vertical: true)
            .padding(.vertical, 8)
        }
    }
    private func overviewCell(_ title: String, _ number: Int, _ unit: String, _ foot: String, tint: Color) -> some View {
        // 还没滑到时写 0，滑到了滚到真实的数；减弱动态效果时直接写真实的数
        let shown = overviewRevealed || reduceMotion ? number : 0
        return VStack(spacing: 6) {
            Text(title).font(KeFont.body(13)).foregroundStyle(Cool.secondary)
            HStack(alignment: .lastTextBaseline, spacing: 2) {
                Text("\(shown)").font(KeFont.number(32, .title)).foregroundStyle(tint)
                    .contentTransition(.numericText(value: Double(shown)))
                    .accessibilityLabel("\(number)")
                Text(unit).font(KeFont.body(13)).foregroundStyle(Cool.ink)
            }
            Text(foot).font(KeFont.body(13)).foregroundStyle(Cool.ink.opacity(0.8)).lineLimit(1).minimumScaleFactor(0.8)
        }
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
                Text("\(c.component(.month, from: event.start))月").font(.system(size: 9, weight: .medium))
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
        let isToday = Calendar.current.isDateInToday(date)
        // 11-28：过去的日子退后一点，今天和以后的更清楚
        let isPast = !isToday && date < Calendar.current.startOfDay(for: .now)
        let period = isPeriod(date)
        let times = love.count(on: date)
        let dayEvents = events.events(on: date)
        // 1116：没排班的那天，格子下面写第一个日程的名字（像苹果月历那样）；有班照旧写班
        let shiftName = vm.shift(on: date).map { vm.shiftDisplay($0, on: date) }
        let firstEvent = dayEvents.first
        let label: String? = shiftName ?? firstEvent.map { ($0.title == "看医生" || $0.title == "就医") ? "就医" : Self.cellLabel($0) }
        // 字调到很大时，班次只写第一个字（白 / 夜 / 休），七格不挤爆
        let shown = label.map { typeSize >= .accessibility1 ? String($0.prefix(1)) : $0 }
        // 11-28 她给的样子：班次 / 日程是带淡底色的小标签，一类一个颜色
        let tag: KeTagStyle = {
            if let n = shiftName {
                return n.contains("早") ? KeTag.morning : n.contains("副") ? KeTag.assist : n.contains("会") ? KeTag.meeting : KeTag.outing
            }
            return label == "就医" ? KeTag.doctor : KeTag.outing
        }()
        return Button {
            // 刚滑过月就不算点了这一天
            guard !swiping, Date() > tapQuietUntil else { return }
            editDay = PondDay(date: date)
        } label: {
            VStack(spacing: 4) {
                Text("\(Calendar.current.component(.day, from: date))")
                    .font(KeFont.number(18, .body)).fontWeight(isToday ? .semibold : .regular).monospacedDigit()
                    .foregroundStyle(isToday ? KeColor.buttonText : (period ? Cool.pinkText : (isPast ? Cool.secondary.opacity(0.75) : Cool.number)))
                    .lineLimit(1).minimumScaleFactor(0.7)
                    .frame(width: 38, height: 38)
                    // 11-30 统一：今天是藕粉实心圆 + 深藕粗字（跟主按钮同一对颜色），在不在经期都一样
                    .background(Circle().fill(isToday ? KeColor.accent : .clear))
                    // 亲密：大一点的爱心挂右上；纪念日 / 生日：金色小星挂左上
                    .overlay(alignment: .topTrailing) {
                        if times > 0 {
                            Image(systemName: "heart.fill").font(.system(size: 11)).foregroundStyle(Cool.heart).offset(x: 7, y: -4)
                        }
                    }
                    .overlay(alignment: .topLeading) {
                        if anniversary {
                            Image(systemName: "sparkle").font(.system(size: 12)).foregroundStyle(KeTag.star).offset(x: -7, y: -4)
                        }
                    }
                    // 有安排但下面写的是班：数字底下挂一个小点
                    .overlay(alignment: .bottom) {
                        if !dayEvents.isEmpty && shiftName != nil {
                            Circle().fill(Cool.mauve).frame(width: 5, height: 5).offset(y: 4)
                        }
                    }
                if let shown {
                    // 11-30 她选 ③：不要底色小胶囊。早班 / 副班只写一个字；开会、就医、秋游这些写全、加粗，自己跳出来
                    let isDailyShift = shiftName.map { $0.contains("早") || $0.contains("副") } ?? false
                    Text(isDailyShift ? String(shown.prefix(1)) : shown)
                        .font(KeFont.body(12, isDailyShift ? .medium : .semibold)).lineLimit(1).minimumScaleFactor(0.7)
                        .foregroundStyle(tag.text)
                        .frame(height: 22)
                        .opacity(isPast ? 0.6 : 1)
                } else {
                    Color.clear.frame(height: 22)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 68, maxHeight: 68, alignment: .top)   // 三面同一个高度，切换不跳
            .background(alignment: .top) { if period { periodBand(date) } }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(vm.calendarDayAccessibilityLabel(date) + (period ? "，月经" : "") + (anniversary ? "，纪念日" : "")
                            + (times > 0 ? "，亲密 \(times) 次" : "")
                            + (dayEvents.isEmpty ? "" : "，\(dayEvents.count) 个日程"))
        .accessibilityHint("打开这一天：日程、排班、月经、亲密")
        .accessibilityIdentifier(vm.calendarDayIdentifier(date))
        .contextMenu {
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
        a.isYearly || a.id == "mine" || a.id == "ke" || a.title.contains("生日")
    }

    private func countsDown(_ a: Anniversary) -> Bool {
        isRecurring(a) || a.date > Date.now
    }

    private func numbers(_ a: Anniversary) -> (number: String, unit: String, line: String, past: Bool) {
        let c = Calendar.current, comps = c.dateComponents([.year, .month, .day], from: a.date)
        if countsDown(a) {
            // 生日按年循环（只看月日）；一次性的日子按真实日期倒数，隔一年以上也不会算少
            let left = isRecurring(a) ? vm.daysUntil(a) : vm.daysAhead(to: a.date)
            let line = a.isLunar
                ? "每年" + LunarDay.label(month: a.lunarMonth ?? 1, day: a.lunarDay ?? 1)
                : a.isYearly
                ? "每年 \(comps.month ?? 0) 月 \(comps.day ?? 0) 日"
                : "\(comps.year ?? 0) 年 \(comps.month ?? 0) 月 \(comps.day ?? 0) 日"
            return left == 0 ? ("今天", "", "今天是" + Self.shortName(a), false) : ("\(left)", "天后", line, false)
        }
        // 那天就算第一天，和柯那边说的「今天第 113 天」一样
        return ("\(vm.daysTogether(since: a.date) + 1)", "天", "从 \(comps.year ?? 0) 年 \(comps.month ?? 0) 月 \(comps.day ?? 0) 日那天起", true)
    }

    private var anniversarySheet: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(vm.anniversaries) { a in
                        let n = numbers(a)
                        Button { heroID = a.id; choosingAnniversary = false } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(Self.shortName(a)).font(Ink.song(17))
                                    Text(n.line).font(.system(size: 12)).foregroundStyle(Ink.secondary)
                                }
                                Spacer()
                                Text(n.number == "今天" ? "就是今天" : (n.past ? "已过 " : "还有 ") + n.number + " 天")
                                    .font(Ink.latin(17)).monospacedDigit()
                                Image(systemName: a.id == heroID ? "checkmark.circle.fill" : "circle")
                                    .foregroundStyle(a.id == heroID ? Ink.accent : Ink.line).font(.system(size: 20))
                            }
                            .frame(minHeight: 52).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                } footer: {
                    Text("在一起、表白日往前数；生日每年往后数。").font(.system(size: 12))
                }
            }
            .navigationTitle("我们的纪念日").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("关上") { choosingAnniversary = false } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("管理日期") { choosingAnniversary = false; DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { managingDates = true } }
                }
            }
        }
        .presentationDetents([.medium])
        .tint(Ink.accent)
        .foregroundStyle(Ink.primary)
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
        let r: CGFloat = 17
        return UnevenRoundedRectangle(topLeadingRadius: left ? r : 0, bottomLeadingRadius: left ? r : 0,
                                      bottomTrailingRadius: right ? r : 0, topTrailingRadius: right ? r : 0,
                                      style: .continuous)
            .fill(Cool.period)
            .frame(height: 34)
            .padding(.top, 2)
            .padding(.leading, left ? 4 : 0)
            .padding(.trailing, right ? 4 : 0)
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

/// 11-30：排班那面的两页
enum UsPage: Hashable { case calendar, agenda }

/// 11-30：上一次停在哪（第一页 0、第二页顶 split，展开后在第二页里面就是那里）。
/// 用 class 是为了在吸附行为里改它而不触发页面重画。
final class UsPageSnapMemory {
    var settled: CGFloat = 0
}

/// 11-30：两页之间整页吸附。方向不看速度的正负（模拟器里快甩时方向判断是反的），
/// 而是比「这一下自然会停在哪」和「上一次停在哪」：比上次靠下就翻到第二页，靠上就回第一页——快甩、慢划都一样。
/// 已经在第二页（展开后变长）里继续往下滚，不吸，照常滚。
private struct UsPageSnap: ScrollTargetBehavior {
    let split: CGFloat
    let memory: UsPageSnapMemory
    func updateTarget(_ target: inout ScrollTarget, context: TargetContext) {
        guard split > 0 else { return }
        let y = target.rect.minY
        let from = memory.settled
        let maxY = max(0, context.contentSize.height - context.containerSize.height)
        defer { memory.settled = min(max(target.rect.minY, 0), maxY) }
        // 在第二页或更下面，这一下也停在第二页顶以下：展开后的长页照常滚
        if from >= split - 2 && y >= split { return }
        let delta = y - from
        // 几乎没动（轻点、按住不放）就吸到近的那页
        let down = abs(delta) > 4 ? delta > 0 : y > split / 2
        if down {
            // 从第一页往下：不管甩多远都只到第二页顶
            target.rect.origin.y = split
        } else if y < split {
            target.rect.origin.y = 0
        }
    }
}

/// 11-30：月历上左右划换月份，但不碰上下划。
/// iOS 18 起 SwiftUI 的 DragGesture 放在 ScrollView 里会把竖着的划也吃掉，所以换成 UIKit 的横向 pan：
/// 一开始就看方向，不是明显横着划（横向 > 竖向 × 1.5）就根本不开始，竖着划原样交给外面的翻页；点格子不受影响。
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

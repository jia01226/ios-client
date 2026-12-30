import SwiftUI
import Charts

struct UsagePeriod: Decodable, Identifiable {
    let key: String
    let label: String
    let calls: Int
    let input_tokens: Int
    let output_tokens: Int
    let cached_tokens: Int
    let estimated_usd: Double
    let average_ms: Double
    var id: String { key }
}

struct UsageDay: Decodable, Identifiable {
    let day: String
    let calls: Int
    let input_tokens: Int
    let output_tokens: Int
    var id: String { day }
    var tokens: Int { input_tokens + output_tokens }
}

struct UsageModelTotal: Decodable, Identifiable {
    let model: String
    let calls: Int
    let input_tokens: Int
    let output_tokens: Int
    var id: String { model }
}

struct UsageDashboardReport: Decodable {
    let updated_at: String
    let started_at: String?
    let periods: [UsagePeriod]
    let daily: [UsageDay]
    let models: [UsageModelTotal]
    let notice: String
}

struct UsageCallRecord: Decodable, Identifiable {
    let id: Int
    let sessionID: Int
    let model: String
    let requestedModel: String
    let returnedModel: String
    let finishReason: String
    let inputTokens: Int
    let outputTokens: Int
    let cachedTokens: Int
    let cacheReadTokens: Int
    let cacheCreationTokens: Int?
    let cacheCreation1HTokens: Int?
    let cacheCreation5MTokens: Int?
    let uncachedInputTokens: Int
    let firstTokenMS: Int
    let totalMS: Int
    let qualityRetry: Int
    let httpStatus: Int
    let costUSD: Double
    let createdAt: String
    let tools: [ChatToolRun]

    enum CodingKeys: String, CodingKey {
        case id, model, tools
        case sessionID = "session_id"
        case requestedModel = "requested_model"
        case returnedModel = "returned_model"
        case finishReason = "finish_reason"
        case inputTokens = "input_tokens"
        case outputTokens = "output_tokens"
        case cachedTokens = "cached_tokens"
        case cacheReadTokens = "cache_read_tokens"
        case cacheCreationTokens = "cache_creation_tokens"
        case cacheCreation1HTokens = "cache_creation_1h_tokens"
        case cacheCreation5MTokens = "cache_creation_5m_tokens"
        case uncachedInputTokens = "uncached_input_tokens"
        case firstTokenMS = "first_token_ms"
        case totalMS = "total_ms"
        case qualityRetry = "quality_retry"
        case httpStatus = "http_status"
        case costUSD = "cost_usd"
        case createdAt = "created_at"
    }
}

struct UsageCallPage: Decodable {
    let calls: [UsageCallRecord]
    let nextBeforeID: Int?

    enum CodingKeys: String, CodingKey {
        case calls
        case nextBeforeID = "next_before_id"
    }
}

struct UsageDashboardView: View {
    @EnvironmentObject private var theme: Theme
    @Environment(\.dismiss) private var dismiss
    let line: ChatLine
    @State private var report: UsageDashboardReport?
    @State private var quotas: ChatModelQuotaCatalog?
    @State private var selectedPeriod = "today"
    @State private var loading = false
    @State private var error: String?
    @State private var quotaError: String?

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 24) {
                if let quotas { quotaSection(quotas) }
                else if let quotaError {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("订阅额度").font(theme.font.sectionTitle)
                        Text("额度暂时没读到：\(quotaError)")
                            .font(.caption).foregroundStyle(theme.pageColor.textSecondary)
                    }
                }
                if let report {
                    Picker("统计时段", selection: $selectedPeriod) {
                        ForEach(report.periods) { Text($0.label).tag($0.key) }
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("usage-period-picker")
                    if let period = report.periods.first(where: { $0.key == selectedPeriod }) {
                        metricSection(period)
                    }
                    if !report.daily.isEmpty { trendSection(report.daily) }
                    modelSection(report.models)
                    Text(report.notice)
                        .font(.caption).foregroundStyle(theme.pageColor.textSecondary)
                    if let started = report.started_at {
                        Text("从 \(started.prefix(10)) 开始统计")
                            .font(.caption).foregroundStyle(theme.pageColor.textSecondary)
                    }
                    NavigationLink("查看 DeepSeek 记忆整理明细") {
                        MemoryUsageView(line: line).environmentObject(theme)
                    }
                    NavigationLink("查看最近调用记录") {
                        UsageCallHistoryView(line: line).environmentObject(theme)
                    }
                }
                if loading { ProgressView("读取用量与额度…") }
                if let error {
                    ContentUnavailableView("暂时没读到完整数据", systemImage: "chart.line.downtrend.xyaxis", description: Text(error))
                    Button("重试") { Task { await load() } }
                        .frame(maxWidth: .infinity)
                }
            }
            .padding()
        }
        .background(theme.pageColor.bg.ignoresSafeArea())
        .navigationTitle("用量与额度")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("完成") { dismiss() } } }
        .tint(theme.pageAccent)
        .task { await load() }
        .refreshable { await load() }
        .accessibilityIdentifier("usage-dashboard-page")
    }

    private func quotaSection(_ catalog: ChatModelQuotaCatalog) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("订阅额度").font(theme.font.sectionTitle)
            ForEach(catalog.groups.filter { $0.configured }) { group in
                VStack(alignment: .leading, spacing: 8) {
                    HStack { Text(group.label).font(.headline); Spacer(); Text(quotaStatus(group)).font(.caption) }
                    ForEach(Array(group.windows.enumerated()), id: \.offset) { _, window in
                        VStack(alignment: .leading, spacing: 5) {
                            HStack {
                                Text(windowLabel(window.windowMinutes))
                                Spacer()
                                Text(remainingText(window.remainingPercent))
                            }.font(.caption).foregroundStyle(theme.pageColor.textSecondary)
                            if let remaining = window.remainingPercent {
                                ProgressView(value: max(0, min(100, remaining)), total: 100).tint(theme.pageAccent)
                            }
                            if let reset = resetText(window.resetAt) { Text(reset).font(.caption2).foregroundStyle(theme.pageColor.textSecondary) }
                        }
                    }
                    if group.windows.isEmpty {
                        Text("官方额度暂时没读到，稍后下拉刷新。")
                            .font(.caption).foregroundStyle(theme.pageColor.textSecondary)
                    }
                }
                .padding(14)
                .background(theme.pageColor.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
        }
    }

    private func metricSection(_ value: UsagePeriod) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("实际调用").font(theme.font.sectionTitle)
            Grid(horizontalSpacing: 12, verticalSpacing: 12) {
                GridRow { metric("调用", "\(value.calls.formatted()) 次"); metric("总 Token", count(value.input_tokens + value.output_tokens)) }
                GridRow { metric("输入", count(value.input_tokens)); metric("输出", count(value.output_tokens)) }
                GridRow { metric("缓存命中", count(value.cached_tokens)); metric("平均耗时", duration(value.average_ms)) }
            }
            HStack { Text("API 等价费用估算"); Spacer(); Text(String(format: "$%.4f", value.estimated_usd)).monospacedDigit() }
                .font(.subheadline)
        }
    }

    private func metric(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(label).font(.caption).foregroundStyle(theme.pageColor.textSecondary)
            Text(value).font(.title3.weight(.semibold)).monospacedDigit().minimumScaleFactor(0.7)
        }.frame(maxWidth: .infinity, minHeight: 66, alignment: .leading)
            .padding(12).background(theme.pageColor.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func trendSection(_ days: [UsageDay]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("近 30 天").font(theme.font.sectionTitle)
            Chart(days) { day in
                BarMark(x: .value("日期", day.day), y: .value("Token", day.tokens))
                    .foregroundStyle(theme.pageAccent.gradient)
            }.frame(height: 150).chartXAxis(.hidden)
        }
    }

    private func modelSection(_ models: [UsageModelTotal]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("累计模型构成").font(theme.font.sectionTitle)
            ForEach(models) { model in
                LabeledContent(model.model, value: "\(model.calls.formatted()) 次 · \(count(model.input_tokens + model.output_tokens)) Token")
                    .font(.subheadline)
            }
        }
    }

    private func quotaStatus(_ quota: ChatModelQuotaGroup) -> String {
        if quota.status == "auth_required" { return "需要重新登录" }
        if quota.status == "unknown" { return "暂时没读到" }
        return quota.stale ? "上次数据" : (quota.available ? "可用" : "暂不可用")
    }
    private func remainingText(_ value: Double?) -> String {
        guard let value else { return "暂时没读到" }
        return "剩余 \(Int(value.rounded()))%"
    }
    private func windowLabel(_ minutes: Int?) -> String {
        guard let minutes else { return "订阅额度" }
        if minutes == 300 { return "5 小时额度" }
        if minutes == 10_080 { return "7 天额度" }
        return minutes % 60 == 0 ? "\(minutes / 60) 小时额度" : "\(minutes) 分钟额度"
    }
    private func resetText(_ epoch: TimeInterval?) -> String? {
        guard let epoch else { return nil }
        let style = Date.FormatStyle(date: .abbreviated, time: .shortened)
            .locale(Locale(identifier: "zh_CN"))
        return "重置于 \(Date(timeIntervalSince1970: epoch).formatted(style))"
    }
    private func count(_ value: Int) -> String { value.formatted(.number.notation(.compactName)) }
    private func duration(_ ms: Double) -> String { ms <= 0 ? "—" : String(format: "%.1f 秒", ms / 1000) }

    @MainActor private func load() async {
        loading = true; error = nil
#if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-ui-test-usage-dashboard") {
            report = UsageDashboardReport(updated_at: "2026-09-09", started_at: "2026-08-01", periods: [
                UsagePeriod(key: "today", label: "今天", calls: 7, input_tokens: 184200, output_tokens: 12600, cached_tokens: 138000, estimated_usd: 1.28, average_ms: 3200),
                UsagePeriod(key: "7d", label: "7 天", calls: 41, input_tokens: 920000, output_tokens: 68000, cached_tokens: 701000, estimated_usd: 7.16, average_ms: 3600),
                UsagePeriod(key: "30d", label: "30 天", calls: 126, input_tokens: 2800000, output_tokens: 207000, cached_tokens: 2100000, estimated_usd: 21.2, average_ms: 3700),
                UsagePeriod(key: "all", label: "累计", calls: 304, input_tokens: 6200000, output_tokens: 481000, cached_tokens: 4700000, estimated_usd: 46.9, average_ms: 3900)
            ], daily: [UsageDay(day: "09-07", calls: 4, input_tokens: 90000, output_tokens: 7000), UsageDay(day: "09-08", calls: 8, input_tokens: 210000, output_tokens: 15000), UsageDay(day: "09-09", calls: 7, input_tokens: 184200, output_tokens: 12600)], models: [UsageModelTotal(model: "Claude", calls: 5, input_tokens: 150000, output_tokens: 10000), UsageModelTotal(model: "GPT", calls: 2, input_tokens: 34200, output_tokens: 2600)], notice: "费用按已记录的 API 单价折算，仅供比较，不代表订阅账单。")
            quotas = ChatModelQuotaCatalog(updatedAt: Date().timeIntervalSince1970, selectedGroup: "claude_1", currentRouteGroup: "claude_1", groups: [ChatModelQuotaGroup(id: "claude_1", label: "Claude", configured: true, available: true, status: "available", usedPercent: 34, remainingPercent: 66, resetAt: nil, stale: false, source: "anthropic_oauth", windows: [ChatModelQuotaWindow(kind: "five_hour", usedPercent: 34, remainingPercent: 66, windowMinutes: 300, resetAt: Date().addingTimeInterval(7200).timeIntervalSince1970), ChatModelQuotaWindow(kind: "seven_day", usedPercent: 18, remainingPercent: 82, windowMinutes: 10080, resetAt: Date().addingTimeInterval(400000).timeIntervalSince1970)])])
            loading = false; return
        }
#endif
        let usageTask = Task { try await APIClient(baseURL: line.apiBaseURL).usageDashboard() }
        let quotaTask = Task { () throws -> ChatModelQuotaCatalog in
            let api = APIClient(baseURL: line.apiBaseURL)
            let sessionID = try await api.activeSessionID()
            return try await api.fetchModelQuotas(sessionID: sessionID)
        }
        do { report = try await usageTask.value }
        catch { self.error = error.localizedDescription }
        do { quotas = try await quotaTask.value; quotaError = nil }
        catch { quotaError = error.localizedDescription }
        loading = false
    }
}

private struct UsageCallHistoryView: View {
    @EnvironmentObject private var theme: Theme
    let line: ChatLine
    @State private var calls: [UsageCallRecord] = []
    @State private var nextBeforeID: Int?
    @State private var loading = false
    @State private var error: String?

    var body: some View {
        List {
            ForEach(calls) { call in
                DisclosureGroup {
                    LabeledContent("输入 / 输出", value: "\(count(call.inputTokens)) / \(count(call.outputTokens))")
                    LabeledContent("缓存命中", value: count(max(call.cachedTokens, call.cacheReadTokens)))
                    LabeledContent("缓存写入", value: count(call.cacheCreationTokens ?? 0))
                    if (call.cacheCreation1HTokens ?? 0) > 0 || (call.cacheCreation5MTokens ?? 0) > 0 {
                        LabeledContent(
                            "缓存有效期",
                            value: "1小时写入 \(count(call.cacheCreation1HTokens ?? 0)) / 5分钟写入 \(count(call.cacheCreation5MTokens ?? 0))"
                        )
                    } else {
                        LabeledContent("缓存有效期", value: "这次没有返回档位数据")
                    }
                    LabeledContent("未缓存输入", value: count(call.uncachedInputTokens))
                    LabeledContent("首字 / 总耗时", value: "\(duration(call.firstTokenMS)) / \(duration(call.totalMS))")
                    LabeledContent("HTTP / 结束原因", value: "\(call.httpStatus) / \(call.finishReason.isEmpty ? "未知" : call.finishReason)")
                    if call.qualityRetry > 0 { LabeledContent("质量重试", value: "\(call.qualityRetry) 次") }
                    if !call.tools.isEmpty {
                        Text("这轮用到的工具")
                            .font(.subheadline.weight(.semibold))
                        ForEach(call.tools) { tool in
                            VStack(alignment: .leading, spacing: 3) {
                                Text(tool.title)
                                if !tool.detail.isEmpty { Text(tool.detail).font(.caption).foregroundStyle(theme.pageColor.textSecondary) }
                            }
                        }
                    }
                } label: {
                    VStack(alignment: .leading, spacing: 5) {
                        HStack {
                            Text(call.returnedModel.isEmpty ? call.model : call.returnedModel).font(.headline)
                            Spacer()
                            Text(money(call.costUSD)).monospacedDigit()
                        }
                        HStack {
                            Text(dateText(call.createdAt))
                            Spacer()
                            if call.requestedModel != call.returnedModel, !call.returnedModel.isEmpty {
                                Text("由 \(call.requestedModel) 转到 \(call.returnedModel)")
                            }
                        }
                        .font(.caption).foregroundStyle(theme.pageColor.textSecondary)
                    }
                }
            }
            if loading { ProgressView("读取调用记录…").frame(maxWidth: .infinity) }
            if let error {
                VStack(alignment: .leading, spacing: 8) {
                    Text(error).foregroundStyle(theme.pageColor.textSecondary)
                    Button("重试") { Task { await load(reset: calls.isEmpty) } }
                }
            }
            if !loading, nextBeforeID != nil {
                Button("再看 30 条") { Task { await load(reset: false) } }
                    .frame(maxWidth: .infinity)
            }
            if calls.isEmpty, !loading, error == nil {
                ContentUnavailableView("还没有调用记录", systemImage: "waveform.path.ecg", description: Text("新记录会在这里显示模型、缓存、用量和工具。"))
            }
        }
        .scrollContentBackground(.hidden)
        .background(theme.pageColor.bg.ignoresSafeArea())
        .navigationTitle("最近调用")
        .navigationBarTitleDisplayMode(.inline)
        .task { if calls.isEmpty { await load(reset: true) } }
        .refreshable { await load(reset: true) }
    }

    @MainActor private func load(reset: Bool) async {
        guard !loading else { return }
        loading = true
        error = nil
        defer { loading = false }
        do {
            let page = try await APIClient(baseURL: line.apiBaseURL).usageCalls(
                beforeID: reset ? nil : nextBeforeID,
                limit: 30
            )
            calls = reset ? page.calls : calls + page.calls
            nextBeforeID = page.nextBeforeID
        } catch {
            self.error = error.localizedDescription
        }
    }

    private func count(_ value: Int) -> String { value.formatted(.number.notation(.compactName)) }
    private func duration(_ value: Int) -> String { value > 0 ? String(format: "%.1f 秒", Double(value) / 1000) : "—" }
    private func money(_ value: Double) -> String { value > 0 ? String(format: "$%.4f", value) : "费用未知" }
    private func dateText(_ raw: String) -> String { String(raw.replacingOccurrences(of: "T", with: " ").prefix(16)) }
}

struct MemoryUsageTotals: Decodable {
    let calls: Int
    let input_tokens: Int?
    let output_tokens: Int?
    let cache_hit_tokens: Int?
    let cache_miss_tokens: Int?
    let cache_hit_percent: Double?
    let estimated_cny: Double?
    let priced_calls: Int
    let unknown_calls: Int
}
struct MemoryUsageCall: Decodable, Identifiable {
    let id: String
    let kind: String
    let started_at: String
    let status: String
    let model: String?
    let input_tokens: Int?
    let output_tokens: Int?
    let cache_hit_tokens: Int?
    let estimated_cny: Double?
}
struct MemoryUsageReport: Decodable {
    let started_at: String?
    let today: MemoryUsageTotals
    let total: MemoryUsageTotals
    let recent: [MemoryUsageCall]
    let notice: String
    let price_version: String
}

struct MemoryUsageView: View {
    @EnvironmentObject private var theme: Theme
    let line: ChatLine
    @State private var report: MemoryUsageReport?
    @State private var error: String?
    @State private var loading = false

    var body: some View {
        List {
            Section {
                Text("DeepSeek · \(line.title)").font(theme.font.sectionTitle)
                Text("记忆整理的用量，包含 App 新对话和 CC 实录。")
                    .font(theme.font.caption).foregroundStyle(theme.pageColor.textSecondary)
            }
            if let report {
                Section("今天") { totals(report.today) }
                Section("接入以来") {
                    totals(report.total)
                    Text(report.started_at.map { "统计开始于 \(dateText($0))" } ?? "第一笔整理调用后开始计数。")
                        .font(theme.font.caption).foregroundStyle(theme.pageColor.textSecondary)
                    Text(report.notice).font(theme.font.caption).foregroundStyle(theme.pageColor.textSecondary)
                    Text("单价核实于 \(report.price_version)").font(theme.font.caption)
                    Link("查看 DeepSeek 官方单价", destination: URL(string: "https://api-docs.deepseek.com/zh-cn/quick_start/pricing/")!)
                }
                Section("最近 20 次") {
                    ForEach(report.recent) { call in
                        VStack(alignment: .leading, spacing: theme.metric.gapS) {
                            HStack {
                                Text(call.kind == "cc_memory" ? "CC 记忆整理" : "App 记忆整理")
                                Spacer()
                                Text(money(call.estimated_cny)).monospacedDigit()
                            }
                            Text("输入 \(count(call.input_tokens)) · 输出 \(count(call.output_tokens)) · 缓存 \(count(call.cache_hit_tokens))")
                                .font(theme.font.caption)
                            Text(dateText(call.started_at)).font(theme.font.caption)
                                .foregroundStyle(theme.pageColor.textSecondary)
                            if call.status != "received" {
                                Text(call.status == "requesting" ? "请求已发出，用量尚未确认" : "未取得完整用量，费用未知")
                                    .font(theme.font.caption)
                            }
                        }
                    }
                }
            }
            if loading { ProgressView("读取用量") }
            if let error {
                Text(error)
                Button("重试") { Task { await load() } }
            }
        }
        .font(theme.font.body)
        .navigationTitle("整理用量")
        .tint(theme.pageAccent)
        .task { await load() }
        .refreshable { await load() }
        .accessibilityIdentifier("memory-usage-page")
    }

    @ViewBuilder private func totals(_ value: MemoryUsageTotals) -> some View {
        HStack {
            Text("估算费用（人民币）")
            Spacer()
            Text(money(value.estimated_cny)).font(theme.font.sectionTitle).monospacedDigit()
        }
        LabeledContent("整理调用", value: "\(value.calls) 次")
        LabeledContent("输入 token", value: count(value.input_tokens))
        LabeledContent("输出 token", value: count(value.output_tokens))
        LabeledContent("缓存命中 token", value: count(value.cache_hit_tokens))
        if let hit = value.cache_hit_percent {
            LabeledContent("输入缓存命中率", value: String(format: "%.1f%%", hit))
            ProgressView(value: min(100, max(0, hit)), total: 100).tint(theme.pageAccent)
        }
        if value.priced_calls < value.calls {
            Text("\(value.calls - value.priced_calls) 次尚无可核实费用，未计入上方估算。")
                .font(theme.font.caption).foregroundStyle(theme.pageColor.textSecondary)
        }
    }
    private func count(_ value: Int?) -> String { value.map { $0.formatted() } ?? "未知" }
    private func money(_ value: Double?) -> String { value.map { String(format: "¥%.6f", $0) } ?? "待核实" }
    private func dateText(_ value: String) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        guard let date = formatter.date(from: value) else { return value }
        return date.formatted(date: .abbreviated, time: .shortened)
    }
    private func load() async {
        loading = true
#if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-ui-test-memory-usage") {
            let totals = MemoryUsageTotals(calls: 12, input_tokens: 18000, output_tokens: 2400,
                cache_hit_tokens: 14400, cache_miss_tokens: 3600, cache_hit_percent: 80,
                estimated_cny: 0.00456, priced_calls: 11, unknown_calls: 1)
            report = MemoryUsageReport(started_at: "2026-09-09T03:00:00.000000+00:00",
                today: totals, total: totals, recent: [], notice: "匿名测试数据。费用为人民币估算。", price_version: "2026-09-09")
            loading = false
            return
        }
#endif
        do {
            report = try await APIClient(baseURL: line.apiBaseURL).memoryUsage()
            error = nil
        } catch { self.error = error.localizedDescription }
        loading = false
    }
}

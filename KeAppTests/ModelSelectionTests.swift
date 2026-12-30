import XCTest
@testable import KeApp

final class ModelSelectionTests: XCTestCase {
    func testPro4HasIndependentModelsIncludingCachedLegacyOptions() throws {
        let options = try JSONDecoder().decode([ChatModelOption].self, from: Data("""
        [{"id":"claude-subscription-opus-5","family":"claude_1"},
         {"id":"claude-subscription-pro4-opus","family":"claude_1"},
         {"id":"claude-subscription-pro4-opus-4-6","family":"claude_4","group":"claude_subscription"}]
        """.utf8))
        let groups = ChatModelSection.make(options: options)
        XCTAssertEqual(groups.map(\.id), ["claude_1","claude_4","gpt","deepseek"])
        XCTAssertEqual(groups[0].options, [options[0]])
        XCTAssertEqual(groups[1].options, [options[1], options[2]])
        XCTAssertEqual(ChatModelSection.normalizedGroup("claude-4"), "claude_4")
        XCTAssertEqual(ChatModelSection.nextAccountID(options[2].id), "claude_4")
        XCTAssertEqual(ChatModelSection.nextAccountID(options[0].id), "claude_1")
        XCTAssertEqual(ChatModelSection.nextAccountID("codex2-subscription:gpt"), "gpt_2")
        XCTAssertNil(ChatModelSection.nextAccountID("deepseek-v4-pro"))
    }

    @MainActor
    func testClaudeRefreshTracksConnectionLossAndRecovery() async {
        let vm = ChatViewModel(monitorConnectivity: false)
        vm.phase = .ready
        vm.selectedModel = "claude2-subscription-opus-5"
        vm.setNetworkPathAvailable(true)
        XCTAssertTrue(vm.canRefreshClaude)
        vm.setNetworkPathAvailable(false)
        XCTAssertFalse(vm.canRefreshClaude)
        await vm.refreshClaudeSession()
        XCTAssertFalse(vm.isRefreshingClaude)
        XCTAssertNil(vm.claudeRefreshNotice)
        vm.setNetworkPathAvailable(true)
        XCTAssertTrue(vm.canRefreshClaude)
        vm.isSending = true
        XCTAssertFalse(vm.canRefreshClaude)
        vm.isSending = false
        vm.isSelectingModel = true
        XCTAssertFalse(vm.canRefreshClaude)
        vm.isSelectingModel = false
        vm.selectedModel = "deepseek-v4-pro"
        XCTAssertFalse(vm.canRefreshClaude)
    }

    func testClaudeRefreshResponseKeepsAppSessionAndReportsPendingRebuild() throws {
        let data = Data(#"{"ok":true,"id":1,"model":"claude2-subscription-opus-5","refreshed":true}"#.utf8)
        let result = try JSONDecoder().decode(ClaudeSessionRefreshResult.self, from: data)
        XCTAssertTrue(result.ok)
        XCTAssertEqual(result.id, 1)
        XCTAssertEqual(result.model, "claude2-subscription-opus-5")
        XCTAssertTrue(result.refreshed)
    }

    func testCatalogRendersClaudeGPTAndDeepSeekGroups() throws {
        let data = Data(#"""
        {
          "models":["claude-subscription-opus-5","claude2-subscription-opus-5","codex-subscription:gpt-5.6-terra","deepseek-v4-pro"],
          "default":"claude2-subscription-opus-5",
          "options":[
            {"id":"deepseek-v4-pro","provider":"deepseek","label":"V4 Pro","group":"deepseek","available":true},
            {"id":"claude2-subscription-opus-5","provider":"claude_subscription","label":"Opus 5","group":"claude_2","available":true},
            {"id":"claude-subscription-opus-5","provider":"claude_subscription","label":"Opus 5","group":"claude_1","available":true},
            {"id":"codex-subscription:gpt-5.6-terra","provider":"codex_subscription","label":"GPT-5.6 Terra","group":"gpt","available":true}
          ],
          "groups":[
            {"id":"claude_1","label":"Claude 1","available":true,"configured":true,"message":""},
            {"id":"claude_2","label":"Claude 2","available":true,"configured":true,"message":""},
            {"id":"gpt","label":"GPT","available":true,"configured":true,"message":""},
            {"id":"deepseek","label":"DPSK","available":true,"configured":true,"message":""}
          ]
        }
        """#.utf8)

        let catalog = try JSONDecoder().decode(ChatModelCatalog.self, from: data)
        let sections = ChatModelSection.make(
            options: catalog.options,
            groups: catalog.groups ?? []
        )

        // 12-19 起 2 号不再显示，服务器返回了也不列
        XCTAssertEqual(sections.map(\.id), ["claude_1", "gpt", "deepseek"])
        XCTAssertEqual(sections.map(\.title), ["Claude 1", "GPT", "DPSK"])
        XCTAssertEqual(sections.map { $0.options.count }, [1, 1, 1])
        XCTAssertEqual(sections[0].options.first?.id, "claude-subscription-opus-5")
    }

    func testClaudeOptionsCreateAVisibleSectionWithFable() {
        let options = [
            ChatModelOption(
                id: "claude-subscription-opus-5", provider: "claude_subscription", label: "Opus 5",
                description: nil, group: "claude_subscription_backup", family: nil,
                available: true
            ),
            ChatModelOption(
                id: "claude-subscription-fable-5", provider: "claude_subscription", label: "Fable 5",
                description: nil, group: "claude_subscription", family: nil,
                available: true
            ),
            ChatModelOption(
                id: "old-codex", provider: "codex_subscription", label: nil,
                description: nil, group: "codex_subscription", family: nil,
                available: true
            ),
        ]

        let sections = ChatModelSection.make(options: options)

        XCTAssertEqual(sections.map(\.id), ["claude_1", "gpt", "deepseek"])
        XCTAssertEqual(sections[0].options.map(\.id), ["claude-subscription-opus-5", "claude-subscription-fable-5"])
        XCTAssertEqual(sections[1].options.map(\.id), ["old-codex"])
        XCTAssertTrue(sections[2].options.isEmpty)
        XCTAssertTrue(sections.flatMap(\.options).contains { $0.id.contains("fable") })   // 135 起 Fable 显示
    }

    /// 12-19：生产服务器两个 Claude 号的 group 都是 claude_subscription，靠 family 分号；codex 订阅在 GPT 栏
    func testProductionShapedOptionsSplitClaudeAccountsByFamilyAndKeepCodexUnderGPT() {
        let options = [
            ChatModelOption(
                id: "claude-subscription-fable-5-1", provider: "claude_subscription", label: "Fable 5.1",
                description: nil, group: "claude_subscription", family: "claude_1", available: true
            ),
            ChatModelOption(
                id: "claude2-subscription-fable-5-1", provider: "claude_subscription", label: "Fable 5.1",
                description: nil, group: "claude_subscription", family: "claude_2", available: true
            ),
            ChatModelOption(
                id: "claude2-subscription-haiku", provider: "claude_subscription", label: "Haiku 4.5",
                description: nil, group: "claude_subscription_backup", family: "claude_2", available: true
            ),
            ChatModelOption(
                id: "codex-subscription:gpt-6.3-astra", provider: "codex_subscription", label: "GPT-6.3 Astra",
                description: nil, group: "codex_subscription", family: "gpt", available: true
            ),
            ChatModelOption(
                id: "deepseek-v4-pro", provider: "deepseek", label: "V4 Pro",
                description: nil, group: "deepseek", family: "deepseek", available: true
            ),
        ]
        let groups = ["claude_1", "claude_2", "gpt", "deepseek"].map {
            ChatModelGroup(id: $0, label: $0, available: true, configured: true, message: "", email: nil, plan: nil)
        }

        let sections = ChatModelSection.make(options: options, groups: groups)

        XCTAssertEqual(sections.map(\.id), ["claude_1", "gpt", "deepseek"])
        XCTAssertEqual(sections[0].options.map(\.id), ["claude-subscription-fable-5-1"])
        XCTAssertEqual(sections[1].options.map(\.id), ["codex-subscription:gpt-6.3-astra"])
        XCTAssertEqual(sections[2].options.map(\.id), ["deepseek-v4-pro"])
        XCTAssertFalse(sections.flatMap(\.options).contains { $0.id.hasPrefix("claude2-") }, "2 号的型号一个都不能漏出来")
    }

    func testUnavailableClaudeMetadataKeepsItsSectionVisible() {
        let groups = [
            ChatModelGroup(
                id: "claude_3", label: "Claude 3", available: false,
                configured: true, message: "额度冷却中", email: nil, plan: nil
            )
        ]
        let option = ChatModelOption(
            id: "claude3-subscription-opus-5", provider: "claude_subscription",
            label: "Opus 5", description: nil, group: "claude_subscription",
            family: "claude_3", available: false
        )

        let sections = ChatModelSection.make(options: [option], groups: groups)

        XCTAssertEqual(sections.map(\.id), ["claude_3", "gpt", "deepseek"])
        XCTAssertEqual(sections[0].options.map(\.id), [option.id])
        XCTAssertFalse(sections[0].isAvailable)
    }

    /// 12-19 她：「claude2 号可以清了，号坏了」——服务器还返回 2 号的模型和元数据，App 也不显示；1 号不能跟着藏
    func testRetiredClaude2IsHiddenEvenWhenServerStillReturnsIt() {
        let groups = [
            ChatModelGroup(id: "claude_1", label: "Claude 1", available: true, configured: true, message: "", email: nil, plan: nil),
            ChatModelGroup(id: "claude_2", label: "Claude 2", available: true, configured: true, message: "", email: nil, plan: nil),
        ]
        let options = [
            ChatModelOption(
                id: "claude-subscription-fable-5-1", provider: "claude_subscription", label: "Fable 5.1",
                description: nil, group: "claude_subscription", family: "claude_1", available: true
            ),
            ChatModelOption(
                id: "claude2-subscription-fable-5-1", provider: "claude_subscription", label: "Fable 5.1",
                description: nil, group: "claude_subscription", family: "claude_2", available: true
            ),
        ]

        let sections = ChatModelSection.make(options: options, groups: groups)

        XCTAssertEqual(sections.map(\.id), ["claude_1", "gpt", "deepseek"])
        XCTAssertEqual(sections[0].options.map(\.id), ["claude-subscription-fable-5-1"])
        XCTAssertTrue(ChatModelSection.isRetired(options[1]))
        XCTAssertFalse(ChatModelSection.isRetired(options[0]))
    }

    func testQuotaCatalogKeepsUnknownClaudePercentagesAndProviderGPTWindow() throws {
        let data = Data(#"""
        {
          "updatedAt":1788080000,
          "selectedGroup":"claude_1",
          "currentRouteGroup":"claude_2",
          "groups":[
            {
              "id":"claude_1","label":"Claude 1","configured":true,
              "available":false,"status":"cooldown","usedPercent":null,
              "remainingPercent":null,"resetAt":1788087600,"stale":false,
              "source":"circuit_breaker","windows":[]
            },
            {
              "id":"claude_2","label":"Claude 2","configured":true,
              "available":true,"status":"available","usedPercent":null,
              "remainingPercent":null,"resetAt":null,"stale":false,
              "source":"circuit_breaker","windows":[]
            },
            {
              "id":"gpt","label":"GPT","configured":true,
              "available":true,"status":"available","usedPercent":4,
              "remainingPercent":96,"resetAt":1788666713,"stale":false,
              "source":"provider","windows":[
                {
                  "kind":"primary","usedPercent":4,"remainingPercent":96,
                  "windowMinutes":10080,"resetAt":1788666713
                }
              ]
            }
          ]
        }
        """#.utf8)

        let catalog = try JSONDecoder().decode(ChatModelQuotaCatalog.self, from: data)

        XCTAssertEqual(catalog.groups.map(\.id), ["claude_1", "claude_2", "gpt"])
        XCTAssertEqual(catalog.selectedGroup, "claude_1")
        XCTAssertEqual(catalog.currentRouteGroup, "claude_2")
        XCTAssertNil(catalog.groups[0].remainingPercent)
        XCTAssertEqual(catalog.groups[0].resetAt, 1_788_087_600)
        XCTAssertEqual(catalog.groups[2].remainingPercent, 96)
        XCTAssertEqual(catalog.groups[2].windows.first?.windowMinutes, 10_080)
        XCTAssertEqual(catalog.groups[2].windows.first?.remainingPercent, 96)
        XCTAssertFalse(catalog.groups.contains { $0.id == "deepseek" })
    }
}

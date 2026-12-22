import XCTest
@testable import KeApp

/// 12-22 电话：括号里的动作、暗号不念（照 callhome 2.3 / 2.9）
final class KeCallSpokenTests: XCTestCase {
    func testStripsStageDirectionsAndMarkers() {
        let raw = "（把你往怀里带了带）崽崽，*低头亲一下* 困了吗？⟪挂断⟫ 【小声】晚安。"
        XCTAssertEqual(KeCallEngine.spoken(raw), "崽崽， 困了吗？ 晚安。")
    }

    func testOnlyStageDirectionsLeavesNothingToSay() {
        XCTAssertEqual(KeCallEngine.spoken("（抱住你）"), "")
    }
}

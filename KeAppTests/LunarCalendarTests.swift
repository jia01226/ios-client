import XCTest
import MetalKit
@testable import KeApp

final class LunarCalendarTests: XCTestCase {
    func testAcrossNewYearAndDST() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "America/Los_Angeles"))
        for (year,month,day,expected) in [(2027,1,1,[28,29,30,31,1,2,3]), (2026,12,26,[21,22,23,24,25,26,27]), (2026,3,8,[2,3,4,5,6,7,8])] {
            let d = try XCTUnwrap(calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 17)))
            let dates = LunarWeek.days(containing: d, calendar: calendar)
            XCTAssertEqual(dates.map { calendar.component(.day, from: $0) }, expected)
            XCTAssertEqual(dates.map { calendar.component(.weekday, from: $0) }, [2,3,4,5,6,7,1])
            XCTAssertTrue(dates.allSatisfy { calendar.component(.hour, from: $0) == 0 })
        }
    }

    @MainActor func testWaterShaderAndTexture() throws {
        guard MTLCreateSystemDefaultDevice() != nil else { throw XCTSkip("Metal unavailable") }
        let pipeline = try XCTUnwrap(LunarPipeline.shared)
        XCTAssertEqual(pipeline.texture.width, pipeline.texture.height)
        XCTAssertGreaterThan(pipeline.texture.width, 1000)
    }
}

extension LunarCalendarTests {
    func testRoseRevealFollowsScrollBothWays() {
        func sample(_ depth: CGFloat) -> RoseRevealSample {
            RoseRevealSample.sample(visibleDepth: depth, endDepth: 420)
        }
        XCTAssertEqual(sample(-1), .clear)
        XCTAssertEqual(sample(5), .clear)
        XCTAssertEqual(sample(85).opacity, 0.5, accuracy: 0.001)
        XCTAssertEqual(sample(85).settled, 1)
        XCTAssertEqual(sample(165), .visible)
        XCTAssertEqual(sample(85).opacity, 0.5, accuracy: 0.001)
        XCTAssertEqual(sample(0), .clear)
    }

    func testOverviewStaggersAndFullyRevealsAtBottom() {
        let depths: [CGFloat] = [108, 136, 165]
        for bottom in depths {
            let part = (0...2).map { RoseRevealSample.sample(visibleDepth: 57, endDepth: bottom, column: $0).opacity }
            XCTAssertGreaterThan(part[0], part[1])
            XCTAssertGreaterThan(part[1], part[2])
            for i in 0...2 {
                XCTAssertEqual(RoseRevealSample.sample(visibleDepth: bottom, endDepth: bottom, column: i), .visible)
            }
        }
    }
}

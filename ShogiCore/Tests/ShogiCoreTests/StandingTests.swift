import XCTest
@testable import ShogiCore

final class StandingTests: XCTestCase {
    private func title(_ points: Int, _ wins: [Level: Int] = [:]) -> String { Standing(points: points, wins: wins).title }

    func testPointsAloneStopBeforeEachMilestone() {
        XCTAssertEqual(title(0), "十五級")
        XCTAssertEqual(title(90), "十四級")
        XCTAssertEqual(title(99_999), "十一級")
        XCTAssertEqual(title(99_999, [.first: 50]), "八級")
        XCTAssertEqual(title(99_999, [.rabbit: 50]), "四級")
        XCTAssertEqual(title(99_999, [.easy: 50]), "一級")
        XCTAssertEqual(title(99_999, [.easy: 50, .normal: 2]), "一級")
    }
    func testWinsGrantTheRank() {
        XCTAssertEqual(title(0, [.first: 1]), "十級")
        XCTAssertEqual(title(0, [.rabbit: 1]), "七級")
        XCTAssertEqual(title(0, [.easy: 1]), "三級")
        XCTAssertEqual(title(0, [.normal: 3]), "初段")
        XCTAssertEqual(title(0, [.hard: 3]), "二段")
        XCTAssertEqual(title(0, [.master: 3]), "免許皆伝")
    }
    func testGraduationNeedsThreeWinsOverFoxOrStronger() {
        XCTAssertFalse(Standing(points: 99_999, wins: [.normal: 2]).graduated)
        XCTAssertTrue(Standing(points: 0, wins: [.normal: 2, .hard: 1]).graduated)
        XCTAssertEqual(Standing(points: 0, wins: [.normal: 3, .hard: 1]).winsLeft, 2)
    }
    func testProgressStaysInRange() {
        for p in stride(from: 0, through: 2000, by: 7) {
            for l in Level.allCases { for n in 0...4 {
                let s = Standing(points: p, wins: [l: n])
                XCTAssert((0...1).contains(s.progress)); XCTAssertGreaterThan(s.pointsLeft ?? 1, 0)
            } }
        }
    }
    func testSavedLevelNumbersNeverChange() {
        XCTAssertEqual([Level.first, .easy, .normal, .hard, .master, .rabbit].map(\.rawValue), [1, 2, 3, 4, 5, 6])
        XCTAssertEqual(Level.allCases.map(\.order), [1, 2, 3, 4, 5, 6])
    }
}

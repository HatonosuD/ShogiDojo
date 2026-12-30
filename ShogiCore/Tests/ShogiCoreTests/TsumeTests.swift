import XCTest
import ShogiCore

final class TsumeTests: XCTestCase {
    func testEveryProblemHasOneSolution() {
        XCTAssertGreaterThanOrEqual(TsumeBook.all.count, 30)
        XCTAssertEqual(Set(TsumeBook.all.map(\.sfen)).count, TsumeBook.all.count)
        for t in TsumeBook.all {
            guard let p = Position(sfen: t.sfen) else { XCTFail(t.id); continue }
            XCTAssertEqual(TsumeSolver.matingMoves(p, plies: t.plies).count, 1, t.id)
            if t.plies > 1 { XCTAssertFalse(TsumeSolver.canMate(p, plies: t.plies - 2), t.id) }
        }
    }
}

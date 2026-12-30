import XCTest
import ShogiCore

final class RulesTests: XCTestCase {
    func perft(_ p: Position, _ d: Int) -> Int {
        let ms = p.legalMoves()
        return d == 1 ? ms.count : ms.reduce(0) { $0 + perft(p.playing($1), d - 1) }
    }
    func testPerftFromStart() {   // 公知の値と照合
        XCTAssertEqual(perft(Position(), 1), 30)
        XCTAssertEqual(perft(Position(), 2), 900)
        XCTAssertEqual(perft(Position(), 3), 25470)
        XCTAssertEqual(perft(Position(), 4), 719731)
    }
    func testPerftMaxMoves() {    // 合法手593手の有名局面
        let p = Position(sfen: "R8/2K1S1SSk/4B4/9/9/9/9/9/1L1L1L3 b RBGSNLP3g3n17p")!
        XCTAssertEqual(p.legalMoves().count, 593)
    }
    func testSfenRoundTrip() {
        var p = Position()
        for u in ["7g7f", "3c3d", "8h2b+", "3a2b", "B*4e"] { let m = Move(usi: u)!; XCTAssertTrue(p.isLegal(m)); p.play(m) }
        XCTAssertEqual(Position(sfen: p.sfen)!.key, p.key)
        XCTAssertEqual(Position(sfen: p.sfen)!.sfen, p.sfen)
    }
    func testNifuAndDeadSquares() {
        let p = Position(sfen: "4k4/9/9/9/9/9/4P4/9/4K4 b PLN")!
        XCTAssertFalse(p.isLegal(Move(usi: "P*5e")!)); XCTAssertTrue(p.isLegal(Move(usi: "P*4e")!))
        XCTAssertFalse(p.isLegal(Move(usi: "P*4a")!)); XCTAssertFalse(p.isLegal(Move(usi: "N*4b")!))
        XCTAssertTrue(p.dropProblem(.pawn, at: Square(usi: "5e")!)!.contains("二歩"))
    }
    func testPawnDropMate() {
        // 1一玉、1二に歩を打つと詰み → 反則
        let p = Position(sfen: "6snk/6G1p/8N/9/9/9/9/9/4K4 b Pr2b3g3s2n4l16p")!
        _ = p
        let q = Position(sfen: "7nk/9/7GL/9/9/9/9/9/4K4 b P")!
        XCTAssertFalse(q.isLegal(Move(usi: "P*1b")!))
        XCTAssertTrue(q.dropProblem(.pawn, at: Square(usi: "1b")!)!.contains("打ち歩詰め"))
    }
    func testNotation() {
        var p = Position(sfen: "4k4/9/9/9/9/9/9/9/3GKG3 b G")!
        XCTAssertEqual(p.notation(Move(usi: "6i5h")!), "☗５八金左")
        XCTAssertEqual(p.notation(Move(usi: "4i5h")!), "☗５八金右")
        XCTAssertEqual(p.notation(Move(usi: "G*5h")!), "☗５八金打")
        p = Position(sfen: "4k4/9/9/9/9/9/9/7R1/4K4 b -")!
        XCTAssertEqual(p.notation(Move(usi: "2h2c+")!), "☗２三飛成")
        XCTAssertEqual(p.notation(Move(usi: "2h2c")!), "☗２三飛不成")
    }
    func testEngineTakesFreePieceAndMates() {
        let e = Engine()
        let p = Position(sfen: "4k4/9/4P4/9/9/9/9/9/4K4 b G")!
        let r = e.search(p, maxDepth: 4, time: 5)
        XCTAssertEqual(r.move?.usi, "G*5b"); XCTAssertTrue(r.isMate)
    }
}

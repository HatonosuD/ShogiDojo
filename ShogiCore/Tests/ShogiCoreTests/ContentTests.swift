import XCTest
import ShogiCore

/// 教材の手順がすべてルール通りに再生でき、教えている内容が実際に良い手かを調べる
class LessonReplay: XCTestCase {
    /// 各「あなたの手」の直前局面と正解手を列挙する
    func replay(_ l: Lesson, visit: (Position, Move, [Move], [String]) -> Void = { _, _, _, _ in }) {
        var p = Position()
        for (i, step) in l.steps.enumerated() {
            let at = "\(l.id)#\(i)"
            func check(_ marks: [String]) { for m in marks { XCTAssertNotNil(Square(usi: m), at) } }
            switch step {
            case .say(_, let marks): check(marks)
            case let .set(sfen, moves, _, marks):
                check(marks)
                guard let q = Position(sfen: sfen, moves: moves) else { return XCTFail("\(at) bad sfen") }
                p = q
            case let .opp(u, _):
                guard let m = Move(usi: u), p.isLegal(m) else { return XCTFail("\(at) illegal \(u)") }
                XCTAssertNotEqual(p.side, l.user, at)
                p.play(m)
            case let .you(accept, _, _, _, wrong):
                XCTAssertEqual(p.side, l.user, at)
                let ms = accept.compactMap(Move.init(usi:))
                XCTAssertEqual(ms.count, accept.count, at)
                for m in ms { XCTAssertTrue(p.isLegal(m), "\(at) illegal \(m.usi)") }
                for w in wrong.keys {
                    XCTAssertTrue(Move(usi: w).map(p.isLegal) ?? false, "\(at) illegal wrong-move \(w)")
                    XCTAssertFalse(accept.contains(w), at)
                }
                guard let first = ms.first, p.isLegal(first) else { return }
                visit(p, first, ms, Array(wrong.keys))
                if i + 1 < l.steps.count, case let .opp(next, _) = l.steps[i + 1] {   // どの正解でも続きが指せること
                    for m in ms { XCTAssertTrue(p.playing(m).isLegal(Move(usi: next)!), "\(at) \(m.usi) -> \(next)") }
                }
                p.play(first)
                if l.solo { p.passTurn() }
            case let .capture(sfen, _, best):
                XCTAssertEqual(Self.minCaptures(Position(sfen: sfen)!), best, "\(at) shortest")
            case let .quiz(_, options, answer, _): XCTAssertTrue(options.indices.contains(answer), at)
            }
        }
    }

    static func targets(_ p: Position) -> Int { Square.all.filter { p[$0]?.side == .white }.count }
    static func minCaptures(_ start: Position) -> Int {
        var frontier = [start], seen: Set<UInt64> = [start.key]
        for d in 1...8 {
            var next: [Position] = []
            for p in frontier {
                for m in p.legalMoves() where m.drop == nil {
                    var q = p.playing(m); q.passTurn()
                    if targets(q) == 0 { return d }
                    if seen.insert(q.key).inserted { next.append(q) }
                }
            }
            frontier = next
        }
        return -1
    }
}

final class ContentTests: LessonReplay {
    func testAllLessonsReplay() {
        XCTAssertEqual(Set(Curriculum.allLessons.map(\.id)).count, Curriculum.allLessons.count)
        for l in Curriculum.allLessons { replay(l) }
    }

    func testPromotionIsNotAskedBeforeItIsTaught() {
        for l in Curriculum.allLessons.prefix(while: { $0.id != "promotion" }) {
            for case let .capture(sfen, _, _) in l.steps {
                let p = Position(sfen: sfen)!
                XCTAssertFalse(Square.all.contains { $0.rank <= 3 && p[$0] != nil }, l.id)
            }
        }
    }

    /// 序盤・戦法・ハメ手・手筋で教える手が、エンジンの最善手から大きく損をしていないこと
    func testTaughtMovesAreSound() {
        // 失敗例をわざと指させる手、駒損の説明用の手は除く
        // パックマンを取らない手と７八金は、教材の中で「激しい最善手より安全な手」と説明している
        let demo: Set<String> = ["vs-pacman:4d8h", "vs-pacman:3i4h", "vs-pacman:2g2f", "vs-pacman:7i7h", "vs-pacman:7i6h",
                                 "vs-pacman:5i6h", "vs-pacman:4i5h", "rook-pawn:6i7h"]
        var jobs: [(String, Position, Move)] = []
        for l in Curriculum.chapters.dropFirst().flatMap(\.lessons) where !l.solo {
            replay(l) { p, _, ms, _ in for m in ms where !demo.contains("\(l.id):\(m.usi)") { jobs.append((l.id, p, m)) } }
        }
        let lock = NSLock()
        DispatchQueue.concurrentPerform(iterations: jobs.count) { i in
            let (id, p, m) = jobs[i]
            let e = Engine()
            let best = e.search(p, maxDepth: 6, time: 2)
            if best.move == m { return }
            let taught = p.playing(m).hasLegalMove() ? -e.search(p.playing(m), maxDepth: 5, time: 2).score : Engine.mate
            lock.lock(); defer { lock.unlock() }
            XCTAssertLessThan(best.score - taught, 160, "\(id): \(p.notation(m)) \(taught) / 最善 \(p.notation(best.move!)) \(best.score)")
        }
    }
}

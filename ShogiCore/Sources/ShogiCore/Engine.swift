import Foundation

public enum PieceValue {
    static let table: [Int] = [0, 100, 300, 360, 520, 580, 850, 1000, 0, 480, 500, 520, 560, 1100, 1350]
    public static func of(_ t: PieceType) -> Int { table[t.rawValue] }
}

/// 反復深化 alpha-beta。初心者の相手とヒント、教材の検証に使う。1つのインスタンスを同時に使わないこと。
public final class Engine {
    public struct Result {
        public let move: Move?
        public let score: Int      // 手番側から見た点数(歩1枚 = 100)
        public let pv: [Move]
        public let depth: Int
        public var isMate: Bool { abs(score) > Engine.mate - 200 }
    }
    public static let mate = 100_000

    private struct Entry { var key: UInt64 = 0; var move: Move?; var score: Int32 = 0; var depth: Int8 = -1; var flag: Int8 = 0 }
    private var tt = [Entry](repeating: Entry(), count: 1 << 17)
    private var history = [Int](repeating: 0, count: 143 * 143)
    private var killers = [Move?](repeating: nil, count: 128)
    private var pos = Position()
    private var deadline = Date.distantFuture
    private var nodes = 0
    private var stopped = false
    private var path: [UInt64] = []

    public init() {}

    public func search(_ position: Position, maxDepth: Int, time: TimeInterval, exclude: Set<Move> = []) -> Result {
        pos = position
        deadline = Date().addingTimeInterval(time)
        nodes = 0; stopped = false
        for i in history.indices { history[i] /= 8 }
        for i in killers.indices { killers[i] = nil }
        path = [position.key]
        var root = position.legalMoves().filter { !exclude.contains($0) }
        guard !root.isEmpty else { return Result(move: nil, score: -Engine.mate, pv: [], depth: 0) }
        order(&root, ttMove: nil, ply: 0)
        var best = root[0], bestScore = -Engine.mate, done = 0
        for depth in 1...max(1, maxDepth) {
            var alpha = -Engine.mate - 1
            var localBest = root[0]
            for (i, m) in root.enumerated() {
                let u = pos.make(m)
                path.append(pos.key)
                var s: Int
                if i == 0 {
                    s = -negamax(depth - 1, -Engine.mate - 1, -alpha, 1, true)
                } else {
                    s = -negamax(depth - 1, -alpha - 1, -alpha, 1, true)
                    if s > alpha && !stopped { s = -negamax(depth - 1, -Engine.mate - 1, -alpha, 1, true) }
                }
                path.removeLast()
                pos.unmake(m, u)
                if stopped { break }
                if s > alpha { alpha = s; localBest = m }
            }
            if stopped && depth > 1 { break }
            best = localBest; bestScore = alpha; done = depth
            if let i = root.firstIndex(of: best) { root.remove(at: i); root.insert(best, at: 0) }
            if abs(alpha) > Engine.mate - 200 || root.count == 1 && depth >= 4 { break }
        }
        return Result(move: best, score: bestScore, pv: principalVariation(from: position, first: best), depth: done)
    }

    private func principalVariation(from p: Position, first: Move) -> [Move] {
        var q = p, out = [first], seen: Set<UInt64> = [p.key]
        q.make(first)
        while out.count < 8, seen.insert(q.key).inserted {
            let e = tt[Int(truncatingIfNeeded: q.key & UInt64(tt.count - 1))]
            guard e.key == q.key, let m = e.move, q.isLegal(m) else { break }
            out.append(m); q.make(m)
        }
        return out
    }

    private func order(_ list: inout [Move], ttMove: Move?, ply: Int) {
        let k = ply < 128 ? killers[ply] : nil
        let scored = list.map { m -> (Int, Move) in
            if m == ttMove { return (10_000_000, m) }
            var s = 0
            let cap = Int(abs(pos.board[Int(m.toIndex)]))
            if cap != 0 {
                s += 1_000_000 + PieceValue.table[cap] * 16 - PieceValue.table[Int(abs(pos.board[Int(m.fromIndex)]))]
            }
            if m.promote { s += 500_000 }
            if m == k { s += 400_000 }
            if m.dropRaw == 0 { s += min(history[Int(m.fromIndex) * 143 + Int(m.toIndex)], 300_000) } else { s -= 50 }
            return (s, m)
        }
        list = scored.sorted { $0.0 > $1.0 }.map(\.1)
    }

    private func timeUp() -> Bool {
        nodes += 1
        if nodes & 1023 == 0 && Date() > deadline { stopped = true }
        return stopped
    }

    private func negamax(_ depthIn: Int, _ alphaIn: Int, _ beta: Int, _ ply: Int, _ allowNull: Bool) -> Int {
        if timeUp() { return 0 }
        if ply > 1, path.dropLast().contains(pos.key) { return 0 }
        let check = pos.inCheck(pos.side)
        let depth = depthIn + (check && ply < 40 ? 1 : 0)
        if depth <= 0 { return quiesce(alphaIn, beta, ply, 0) }
        var alpha = alphaIn
        let slot = Int(truncatingIfNeeded: pos.key & UInt64(tt.count - 1))
        let e = tt[slot]
        var ttMove: Move?
        if e.key == pos.key {
            ttMove = e.move
            if Int(e.depth) >= depth {
                let s = Int(e.score)
                if abs(s) < Engine.mate - 200 {
                    if e.flag == 0 || (e.flag == 1 && s >= beta) || (e.flag == 2 && s <= alpha) { return s }
                }
            }
        }
        if allowNull && !check && depth >= 3 && beta < Engine.mate - 200 && evaluate() >= beta {
            pos.passTurn()
            let s = -negamax(depth - 3, -beta, -beta + 1, ply + 1, false)
            pos.passTurn()
            if stopped { return 0 }
            if s >= beta { return min(s, Engine.mate - 201) }
        }
        var list: [Move] = []
        list.reserveCapacity(128)
        pos.pseudoMoves(into: &list)
        order(&list, ttMove: ttMove, ply: ply)
        var best = -Engine.mate - 1, bestMove: Move?, count = 0
        let us = pos.side
        for m in list {
            let quiet = pos.board[Int(m.toIndex)] == 0 && !m.promote
            let u = pos.make(m)
            if pos.inCheck(us) || (m.dropRaw == 1 && pos.inCheck(pos.side) && !pos.hasLegalMove()) {
                pos.unmake(m, u); continue
            }
            path.append(pos.key)
            count += 1
            var s: Int
            if count == 1 {
                s = -negamax(depth - 1, -beta, -alpha, ply + 1, true)
            } else {
                var r = 0
                if quiet && !check && depth >= 3 && count > 6 { r = count > 24 ? 2 : 1 }
                s = -negamax(depth - 1 - r, -alpha - 1, -alpha, ply + 1, true)
                if s > alpha && (r > 0 || s < beta) && !stopped { s = -negamax(depth - 1, -beta, -alpha, ply + 1, true) }
            }
            path.removeLast()
            pos.unmake(m, u)
            if stopped { return 0 }
            if s > best { best = s; bestMove = m }
            if s > alpha { alpha = s }
            if alpha >= beta {
                if quiet {
                    if ply < 128 { killers[ply] = m }
                    if m.dropRaw == 0 { history[Int(m.fromIndex) * 143 + Int(m.toIndex)] += depth * depth }
                }
                break
            }
        }
        if count == 0 { return -Engine.mate + ply }
        tt[slot] = Entry(key: pos.key, move: bestMove, score: Int32(best), depth: Int8(clamping: depth),
                         flag: best >= beta ? 1 : (best <= alphaIn ? 2 : 0))
        return best
    }

    private func quiesce(_ alphaIn: Int, _ beta: Int, _ ply: Int, _ qply: Int) -> Int {
        if timeUp() { return 0 }
        var alpha = alphaIn
        let stand = evaluate()
        if stand >= beta || qply >= 10 { return stand }
        if stand > alpha { alpha = stand }
        var best = stand
        var list: [Move] = []
        pos.pseudoMoves(capturesOnly: true, into: &list)
        order(&list, ttMove: nil, ply: 127)
        let us = pos.side
        for m in list {
            let cap = Int(abs(pos.board[Int(m.toIndex)]))
            if stand + PieceValue.table[cap] * 2 + (m.promote ? 500 : 0) + 100 < alpha { continue }
            let u = pos.make(m)
            if pos.inCheck(us) { pos.unmake(m, u); continue }
            let s = -quiesce(-beta, -alpha, ply + 1, qply + 1)
            pos.unmake(m, u)
            if stopped { return 0 }
            if s > best { best = s }
            if s > alpha { alpha = s }
            if alpha >= beta { break }
        }
        return best
    }

    // MARK: 評価

    public static func evaluate(_ p: Position) -> Int {
        let e = Engine(small: true); e.pos = p; return e.evaluate()
    }
    private init(small: Bool) { tt = [Entry()] }

    private func evaluate() -> Int {
        var score = 0
        let bk = pos.kings[0], wk = pos.kings[1]
        for s in Tables.squares {
            let c = pos.board[s]
            if c == 0 { continue }
            let t = Int(abs(c))
            if c > 0 {
                score += PieceValue.table[t] + placement(t, s, own: bk, enemy: wk, rank: Tables.rankOf[s])
            } else {
                score -= PieceValue.table[t] + placement(t, s, own: wk, enemy: bk, rank: 10 - Tables.rankOf[s])
            }
        }
        for t in 1...7 { score += (Int(pos.hand[t]) - Int(pos.hand[8 + t])) * (PieceValue.table[t] * 11 / 10) }
        return pos.side == .black ? score + 15 : -score + 15
    }

    @inline(__always) private func dist(_ a: Int, _ b: Int) -> Int {
        max(abs(a % 11 - b % 11), abs(a / 11 - b / 11))
    }

    private func placement(_ t: Int, _ s: Int, own: Int, enemy: Int, rank: Int) -> Int {
        var v = 0
        switch t {
        case 1: v = (9 - rank) * 4
        case 4, 5, 9, 10, 11, 12:
            if own != 0 { let d = dist(s, own); if d <= 2 { v += t == 5 ? 28 : 22 } }
            if enemy != 0 { let d = dist(s, enemy); if d <= 2 { v += 70 - d * 15 } else if d <= 4 && t != 5 { v += 12 } }
            if t == 4 && rank == 9 { v -= 15 }
        case 7, 14:
            if enemy != 0 && t == 14 { v += max(0, 50 - dist(s, enemy) * 8) }
        case 13:
            if enemy != 0 { v += max(0, 40 - dist(s, enemy) * 6) }
            if own != 0 { v += max(0, 40 - dist(s, own) * 10) }
        case 8:
            // 玉は端に寄せて下段に置くほど安全。中央の居玉は減点。
            v += abs(s % 11 - 5) * 14
            v -= rank < 8 ? (8 - rank) * 45 : 0
        default: break
        }
        return v
    }
}

// MARK: - 詰将棋ソルバー

public enum TsumeSolver {
    /// 攻め方(手番側)が `plies` 手以内(奇数)に詰ませる初手をすべて返す
    public static func matingMoves(_ p: Position, plies: Int) -> [Move] {
        p.legalMoves().filter { m in
            let q = p.playing(m)
            return q.inCheck(q.side) && defenderLoses(q, plies: plies - 1)
        }
    }
    public static func canMate(_ p: Position, plies: Int) -> Bool {
        for m in p.legalMoves() {
            let q = p.playing(m)
            if q.inCheck(q.side) && defenderLoses(q, plies: plies - 1) { return true }
        }
        return false
    }
    private static func defenderLoses(_ q: Position, plies: Int) -> Bool {
        let replies = q.legalMoves()
        if replies.isEmpty { return true }
        if plies < 2 { return false }
        return replies.allSatisfy { canMate(q.playing($0), plies: plies - 1) }
    }
    /// 受け方の応手。詰みを一番長く延ばす手を選び、詰まない手があればそれを返す。
    public static func bestDefense(_ q: Position, plies: Int) -> Move? {
        let replies = q.legalMoves()
        if let escape = replies.first(where: { !canMate(q.playing($0), plies: plies) }) { return escape }
        if plies >= 3, let long = replies.first(where: { !canMate(q.playing($0), plies: plies - 2) }) { return long }
        return replies.first { q[$0.to] != nil } ?? replies.first
    }
}

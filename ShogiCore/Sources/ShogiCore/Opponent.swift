import Foundation

public enum Level: Int, CaseIterable, Codable, Sendable, Identifiable {
    // 並びは弱い順。rawValue は端末に保存しているので、あとから足した rabbit は末尾の番号にしてある。
    case first = 1, rabbit = 6, easy = 2, normal = 3, hard = 4, master = 5
    public var id: Int { rawValue }
    /// 弱い方から 1, 2, 3 …
    public var order: Int { Self.allCases.firstIndex(of: self)! + 1 }
}

public enum PlayStyle: String, CaseIterable, Codable, Sendable, Identifiable {
    case any, silver, fourthFile, centralRook, yagura, demon, ishida, oddBishop
    public var id: String { rawValue }

    /// 先手から見た駒組みの順番。後手番では盤を180度回して使う。
    var script: [String] {
        switch self {
        case .any: return []
        case .silver: return ["2g2f", "2f2e", "3i3h", "3h2g", "2g2f", "1g1f", "2f1e", "2e2d"]
        case .fourthFile: return ["7g7f", "6g6f", "2h6h", "5i4h", "4h3h", "3h2h", "3i3h", "6i5h", "7i7h", "8h7g"]
        case .centralRook: return ["5g5f", "2h5h", "5f5e", "7g7f", "5i4h", "4h3h", "3h2h", "3i3h"]
        case .yagura: return ["7g7f", "7i6h", "6h7g", "6i7h", "5g5f", "4i5h", "6g6f", "5h6g", "8h7i", "7i6h", "5i6i", "6i7i", "7i8h"]
        case .demon: return ["7g7f", "8i7g", "7g6e", "7f7e", "2h7h"]
        case .ishida: return ["7g7f", "7f7e", "2h7h", "5i4h", "4h3h", "3h2h", "3i3h"]
        case .oddBishop: return ["7g7f", "8h2b+", "B*4e"]
        }
    }
    var tolerance: Int { self == .demon ? 320 : (self == .oddBishop ? 200 : 110) }
}

extension Square { var rotated: Square { Square(file: 10 - file, rank: 10 - rank) } }
extension Move {
    var rotated: Move {
        if let d = drop { return Move(drop: d.rawValue, to: to.rotated.index) }
        return Move(from: from!.rotated.index, to: to.rotated.index, promote: promote)
    }
}

extension Engine {
    /// 強さと戦法に合わせてCPUの指し手を選ぶ
    public func choose(_ p: Position, level: Level, style: PlayStyle, played: [Move]) -> Move? {
        let legal = p.legalMoves()
        if legal.count <= 1 { return legal.first }
        if played.count < 40, let m = scripted(p, style: style, played: played) { return m }
        switch level {
        case .master: return search(p, maxDepth: 30, time: 2.5).move
        case .hard: return search(p, maxDepth: 5, time: 1.2).move
        case .first, .rabbit, .easy, .normal:
            // うっかり(でたらめな手)の割合。ひよこは加えて、優勢になると詰ませ方が分からなくなる
            let slip = level == .first ? 20 : (level == .rabbit ? 15 : 0)
            if Int.random(in: 0..<100) < slip { return legal.randomElement() }
            let noise = level == .normal ? 45 : (level == .easy ? 140 : 320)
            var best: (Int, Move)?
            for m in legal {
                let q = p.playing(m)
                var s = -search(q, maxDepth: level == .normal ? 2 : 1, time: 0.05).score
                if level == .first { s = max(-1500, min(1500, s)) }
                s += Int.random(in: -noise...noise)
                if best == nil || s > best!.0 { best = (s, m) }
            }
            return best?.1
        }
    }

    private func scripted(_ p: Position, style: PlayStyle, played: [Move]) -> Move? {
        // 同じ側がすでに指した手を順番に消していき、次の予定手を探す
        let mine = played.enumerated().filter { ($0.offset % 2) == (played.count % 2) }.map(\.element)
        let script = style.script.compactMap(Move.init(usi:)).map { p.side == .black ? $0 : $0.rotated }
        var i = 0
        for m in mine where i < script.count && script[i] == m { i += 1 }
        guard i < script.count, p.isLegal(script[i]) else { return nil }
        let best = search(p, maxDepth: 4, time: 0.5).score
        let s = -search(p.playing(script[i]), maxDepth: 3, time: 0.5).score
        return best - s <= style.tolerance ? script[i] : nil
    }
}

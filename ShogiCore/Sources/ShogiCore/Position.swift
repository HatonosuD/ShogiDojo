import Foundation

public enum Side: Int, Codable, Sendable {
    case black = 0, white = 1   // 先手 / 後手
    public var opponent: Side { self == .black ? .white : .black }
    public var mark: String { self == .black ? "☗" : "☖" }
}

public enum PieceType: Int, CaseIterable, Codable, Sendable {
    case pawn = 1, lance, knight, silver, gold, bishop, rook, king
    case tokin, promotedLance, promotedKnight, promotedSilver, horse, dragon

    public var canPromote: Bool { (1...4).contains(rawValue) || self == .bishop || self == .rook }
    public var promoted: PieceType {
        switch self {
        case .pawn: return .tokin
        case .lance: return .promotedLance
        case .knight: return .promotedKnight
        case .silver: return .promotedSilver
        case .bishop: return .horse
        case .rook: return .dragon
        default: return self
        }
    }
    public var base: PieceType {
        switch self {
        case .tokin: return .pawn
        case .promotedLance: return .lance
        case .promotedKnight: return .knight
        case .promotedSilver: return .silver
        case .horse: return .bishop
        case .dragon: return .rook
        default: return self
        }
    }
    public var isPromoted: Bool { rawValue > 8 }
    /// 盤上の駒に書く一文字
    public var kanji: String {
        ["", "歩", "香", "桂", "銀", "金", "角", "飛", "玉", "と", "杏", "圭", "全", "馬", "龍"][rawValue]
    }
    /// 棋譜・解説で使う名前
    public var name: String {
        ["", "歩", "香", "桂", "銀", "金", "角", "飛", "玉", "と", "成香", "成桂", "成銀", "馬", "龍"][rawValue]
    }
}

public struct Piece: Hashable, Sendable {
    public let type: PieceType
    public let side: Side
    public init(_ type: PieceType, _ side: Side) { self.type = type; self.side = side }
    init?(code: Int8) {
        guard code != 0, let t = PieceType(rawValue: Int(abs(code))) else { return nil }
        type = t; side = code > 0 ? .black : .white
    }
    var code: Int8 { Int8(side == .black ? type.rawValue : -type.rawValue) }
}

/// 11 x 13 mailbox index. 筋(file) 1...9 is right-to-left, 段(rank) 1...9 is top-to-bottom.
public struct Square: Hashable, Codable, Sendable {
    public let index: Int
    public init(index: Int) { self.index = index }
    public init(file: Int, rank: Int) { index = (rank + 1) * 11 + (10 - file) }
    public var file: Int { 10 - index % 11 }
    public var rank: Int { index / 11 - 1 }
    public init?(usi: String) {
        let c = Array(usi.utf8)
        guard c.count == 2, (49...57).contains(c[0]), (97...105).contains(c[1]) else { return nil }
        self.init(file: Int(c[0]) - 48, rank: Int(c[1]) - 96)
    }
    public var usi: String { "\(file)" + String(UnicodeScalar(UInt8(96 + rank))) }
    public var japanese: String {
        String(Array("１２３４５６７８９")[file - 1]) + String(Array("一二三四五六七八九")[rank - 1])
    }
    public static let all: [Square] = (1...9).flatMap { r in (1...9).map { Square(file: 10 - $0, rank: r) } }
}

public struct Move: Hashable, Codable, Sendable {
    public let fromIndex: UInt8   // 0 = 打つ手
    public let toIndex: UInt8
    public let dropRaw: UInt8     // 0 = 盤上の駒を動かす手
    public let promote: Bool

    init(from: Int, to: Int, promote: Bool) {
        fromIndex = UInt8(from); toIndex = UInt8(to); dropRaw = 0; self.promote = promote
    }
    init(drop: Int, to: Int) {
        fromIndex = 0; toIndex = UInt8(to); dropRaw = UInt8(drop); promote = false
    }
    public init?(usi: String) {
        let s = Array(usi)
        guard s.count >= 4, let to = Square(usi: String(s[2...3])) else { return nil }
        if s[1] == "*" {
            guard let i = "PLNSGBR".firstIndex(of: s[0]) else { return nil }
            self.init(drop: "PLNSGBR".distance(from: "PLNSGBR".startIndex, to: i) + 1, to: to.index)
        } else {
            guard let from = Square(usi: String(s[0...1])) else { return nil }
            self.init(from: from.index, to: to.index, promote: s.count > 4 && s[4] == "+")
        }
    }
    public var from: Square? { fromIndex == 0 ? nil : Square(index: Int(fromIndex)) }
    public var to: Square { Square(index: Int(toIndex)) }
    public var drop: PieceType? { dropRaw == 0 ? nil : PieceType(rawValue: Int(dropRaw)) }
    public var usi: String {
        if let d = drop { return String(Array(" PLNSGBR")[d.rawValue]) + "*" + to.usi }
        return from!.usi + to.usi + (promote ? "+" : "")
    }
}

private struct SplitMix {
    var s: UInt64
    mutating func next() -> UInt64 {
        s &+= 0x9E37_79B9_7F4A_7C15
        var z = s
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

enum Tables {
    static let wall: Int8 = 99
    // 先手から見た動き。後手は符号を反転する。
    static let steps: [[Int]] = {
        let gold = [-12, -11, -10, -1, 1, 11]
        return [[], [-11], [], [-23, -21], [-12, -11, -10, 10, 12], gold, [], [],
                [-12, -11, -10, -1, 1, 10, 11, 12], gold, gold, gold, gold,
                [-11, -1, 1, 11], [-12, -10, 10, 12]]
    }()
    static let slides: [[Int]] = {
        let b = [-12, -10, 10, 12], r = [-11, -1, 1, 11]
        return [[], [], [-11], [], [], [], b, r, [], [], [], [], [], b, r]
    }()
    static let squares: [Int] = Square.all.map(\.index)
    static let zPiece: [UInt64] = {
        var g = SplitMix(s: 20_260_101); return (0..<(29 * 143)).map { _ in g.next() }
    }()
    static let zHand: [UInt64] = {
        var g = SplitMix(s: 77); return (0..<(2 * 8 * 19)).map { _ in g.next() }
    }()
    static let zSide: UInt64 = 0xA5A5_1234_9876_F00D
    static let rankOf: [Int] = (0..<143).map { $0 / 11 - 1 }
}

public struct Position: Sendable {
    var board: [Int8]
    var hand: [Int8]          // [side * 8 + type]
    var kings: [Int]          // 0 = 玉なし
    public internal(set) var side: Side
    public private(set) var key: UInt64 = 0

    struct Undo { var captured: Int8; var moved: Int8; var key: UInt64 }

    public static let startSFEN = "lnsgkgsnl/1r5b1/ppppppppp/9/9/9/PPPPPPPPP/1B5R1/LNSGKGSNL b -"

    public init() { self.init(sfen: Position.startSFEN)! }

    public init?(sfen: String) {
        board = [Int8](repeating: Tables.wall, count: 143)
        hand = [Int8](repeating: 0, count: 16)
        kings = [0, 0]
        side = .black
        for s in Tables.squares { board[s] = 0 }
        let parts = sfen.split(separator: " ").map(String.init)
        guard parts.count >= 3 else { return nil }
        let rows = parts[0].split(separator: "/")
        guard rows.count == 9 else { return nil }
        let letters = Array(" PLNSGBRK")
        for (r, row) in rows.enumerated() {
            var col = 1, prom = false
            for ch in row {
                if let n = ch.wholeNumberValue { col += n; continue }
                if ch == "+" { prom = true; continue }
                guard col <= 9, let t = letters.firstIndex(of: Character(ch.uppercased())), t > 0 else { return nil }
                var type = PieceType(rawValue: t)!
                if prom { type = type.promoted; prom = false }
                let idx = (r + 2) * 11 + col
                let s: Side = ch.isUppercase ? .black : .white
                board[idx] = Piece(type, s).code
                if type == .king { kings[s.rawValue] = idx }
                col += 1
            }
            guard col == 10 else { return nil }
        }
        side = parts[1] == "w" ? .white : .black
        if parts[2] != "-" {
            var n = 0
            for ch in parts[2] {
                if let d = ch.wholeNumberValue { n = n * 10 + d; continue }
                guard let t = letters.firstIndex(of: Character(ch.uppercased())), (1...7).contains(t) else { return nil }
                hand[(ch.isUppercase ? 0 : 8) + t] += Int8(max(n, 1)); n = 0
            }
        }
        key = computeKey()
    }

    public var sfen: String {
        let letters = Array(" PLNSGBRK")
        var rows: [String] = []
        for r in 1...9 {
            var row = "", empty = 0
            for f in stride(from: 9, through: 1, by: -1) {
                if let p = self[Square(file: f, rank: r)] {
                    if empty > 0 { row += "\(empty)"; empty = 0 }
                    let l = String(letters[p.type.base.rawValue])
                    row += (p.type.isPromoted ? "+" : "") + (p.side == .black ? l : l.lowercased())
                } else { empty += 1 }
            }
            if empty > 0 { row += "\(empty)" }
            rows.append(row)
        }
        var h = ""
        for s in [Side.black, .white] {
            for t in [7, 6, 5, 4, 3, 2, 1] {
                let n = hand[s.rawValue * 8 + t]
                if n > 0 {
                    let l = String(letters[t])
                    h += (n > 1 ? "\(n)" : "") + (s == .black ? l : l.lowercased())
                }
            }
        }
        return rows.joined(separator: "/") + (side == .black ? " b " : " w ") + (h.isEmpty ? "-" : h)
    }

    public subscript(sq: Square) -> Piece? { Piece(code: board[sq.index]) }
    public func handCount(_ side: Side, _ type: PieceType) -> Int {
        type.rawValue <= 7 ? Int(hand[side.rawValue * 8 + type.rawValue]) : 0
    }
    public func kingSquare(_ s: Side) -> Square? { kings[s.rawValue] == 0 ? nil : Square(index: kings[s.rawValue]) }

    private func computeKey() -> UInt64 {
        var k: UInt64 = side == .white ? Tables.zSide : 0
        for s in Tables.squares where board[s] != 0 { k ^= zp(board[s], s) }
        for i in 0..<16 where hand[i] > 0 { k ^= zh(i, hand[i]) }
        return k
    }
    @inline(__always) private func zp(_ code: Int8, _ sq: Int) -> UInt64 { Tables.zPiece[(Int(code) + 14) * 143 + sq] }
    @inline(__always) private func zh(_ i: Int, _ n: Int8) -> UInt64 { n == 0 ? 0 : Tables.zHand[i * 19 + Int(n)] }

    /// 練習用に手番だけを変える(片側だけ指す「囲いの練習」などで使う)
    public mutating func passTurn() { side = side.opponent; key ^= Tables.zSide }

    // MARK: 着手

    @discardableResult
    mutating func make(_ m: Move) -> Undo {
        let to = Int(m.toIndex), us = side.rawValue
        var u = Undo(captured: 0, moved: 0, key: key)
        if m.dropRaw != 0 {
            let i = us * 8 + Int(m.dropRaw)
            key ^= zh(i, hand[i]); hand[i] -= 1; key ^= zh(i, hand[i])
            let c = us == 0 ? Int8(m.dropRaw) : -Int8(m.dropRaw)
            board[to] = c; key ^= zp(c, to)
        } else {
            let from = Int(m.fromIndex)
            let c = board[from], cap = board[to]
            u.captured = cap; u.moved = c
            if cap != 0 {
                key ^= zp(cap, to)
                let t = PieceType(rawValue: Int(abs(cap)))!.base.rawValue
                if t != 8 {
                    let i = us * 8 + t
                    key ^= zh(i, hand[i]); hand[i] += 1; key ^= zh(i, hand[i])
                }
            }
            var n = c
            if m.promote {
                let p = Int8(PieceType(rawValue: Int(abs(c)))!.promoted.rawValue)
                n = c > 0 ? p : -p
            }
            key ^= zp(c, from) ^ zp(n, to)
            board[from] = 0; board[to] = n
            if abs(c) == 8 { kings[us] = to }
        }
        side = side.opponent
        key ^= Tables.zSide
        return u
    }

    mutating func unmake(_ m: Move, _ u: Undo) {
        side = side.opponent
        let to = Int(m.toIndex), us = side.rawValue
        if m.dropRaw != 0 {
            board[to] = 0; hand[us * 8 + Int(m.dropRaw)] += 1
        } else {
            board[Int(m.fromIndex)] = u.moved; board[to] = u.captured
            if u.captured != 0 {
                let t = PieceType(rawValue: Int(abs(u.captured)))!.base.rawValue
                if t != 8 { hand[us * 8 + t] -= 1 }
            }
            if abs(u.moved) == 8 { kings[us] = Int(m.fromIndex) }
        }
        key = u.key
    }

    public mutating func play(_ m: Move) { make(m) }
    public func playing(_ m: Move) -> Position { var p = self; p.make(m); return p }

    // MARK: 利き

    func isAttacked(_ sq: Int, by s: Side) -> Bool {
        let sign: Int8 = s == .black ? 1 : -1
        let d = s == .black ? 1 : -1
        // sq から逆向きにたどって、そこに利かせている駒を探す
        for step in Tables.steps[8] {
            var x = sq + step
            var c = board[x]
            var dist = 1
            while c == 0 { x += step; c = board[x]; dist += 1 }
            if c == Tables.wall { continue }
            let v = c * sign
            if v <= 0 { continue }
            let t = Int(v), dir = -step * d
            if dist == 1 && Tables.steps[t].contains(dir) { return true }
            if Tables.slides[t].contains(dir) { return true }
        }
        for step in Tables.steps[3] where board[sq - step * d] == 3 * sign { return true }
        return false
    }

    /// `side` の駒で `sq` に利いているもの
    public func attackers(of sq: Square, by s: Side) -> [Square] {
        var out: [Square] = []
        let sign: Int8 = s == .black ? 1 : -1
        let d = s == .black ? 1 : -1
        for step in Tables.steps[8] {
            var x = sq.index + step, c = board[x], dist = 1
            while c == 0 { x += step; c = board[x]; dist += 1 }
            if c == Tables.wall || c * sign <= 0 { continue }
            let t = Int(c * sign), dir = -step * d
            if (dist == 1 && Tables.steps[t].contains(dir)) || Tables.slides[t].contains(dir) { out.append(Square(index: x)) }
        }
        for step in Tables.steps[3] where board[sq.index - step * d] == 3 * sign { out.append(Square(index: sq.index - step * d)) }
        return out
    }

    public func inCheck(_ s: Side) -> Bool {
        let k = kings[s.rawValue]
        return k != 0 && isAttacked(k, by: s.opponent)
    }

    // MARK: 指し手生成

    @inline(__always) private func inZone(_ rank: Int) -> Bool { side == .black ? rank <= 3 : rank >= 7 }
    @inline(__always) private func isDead(_ t: Int, _ rank: Int) -> Bool {
        let r = side == .black ? rank : 10 - rank
        return ((t == 1 || t == 2) && r == 1) || (t == 3 && r <= 2)
    }

    func pseudoMoves(capturesOnly: Bool = false, into out: inout [Move]) {
        let sign: Int8 = side == .black ? 1 : -1
        let d = side == .black ? 1 : -1
        for s in Tables.squares {
            let c = board[s] * sign
            if c <= 0 { continue }
            let t = Int(c), r0 = Tables.rankOf[s]
            let canProm = t <= 7 && t != 5
            func add(_ to: Int, _ cap: Bool) {
                let r1 = Tables.rankOf[to]
                let prom = canProm && (inZone(r0) || inZone(r1))
                if capturesOnly && !cap && !(prom && (t == 1 || t >= 6)) { return }
                if prom { out.append(Move(from: s, to: to, promote: true)) }
                if !isDead(t, r1) && !(capturesOnly && prom && (t == 1 || t >= 6)) {
                    out.append(Move(from: s, to: to, promote: false))
                }
            }
            for st in Tables.steps[t] {
                let to = s + st * d, b = board[to]
                if b == Tables.wall || b * sign > 0 { continue }
                add(to, b != 0)
            }
            for st in Tables.slides[t] {
                var to = s + st * d
                while board[to] == 0 { add(to, false); to += st * d }
                if board[to] != Tables.wall && board[to] * sign < 0 { add(to, true) }
            }
        }
        if capturesOnly { return }
        let h = side.rawValue * 8
        var types: [Int] = []
        for t in 1...7 where hand[h + t] > 0 { types.append(t) }
        if types.isEmpty { return }
        var pawnFile = [Bool](repeating: false, count: 11)
        if hand[h + 1] > 0 { for s in Tables.squares where board[s] == sign { pawnFile[s % 11] = true } }
        for s in Tables.squares where board[s] == 0 {
            let r = Tables.rankOf[s]
            for t in types {
                if isDead(t, r) || (t == 1 && pawnFile[s % 11]) { continue }
                out.append(Move(drop: t, to: s))
            }
        }
    }

    public func legalMoves() -> [Move] {
        var list: [Move] = []
        pseudoMoves(into: &list)
        var p = self
        return list.filter { p.isLegalPseudo($0, checkPawnDropMate: true) }
    }

    mutating func isLegalPseudo(_ m: Move, checkPawnDropMate: Bool) -> Bool {
        let us = side
        let u = make(m)
        defer { unmake(m, u) }
        if inCheck(us) { return false }
        if checkPawnDropMate && m.dropRaw == 1 && inCheck(side) && !hasLegalMove() { return false }
        return true
    }

    public func hasLegalMove() -> Bool {
        var list: [Move] = []
        pseudoMoves(into: &list)
        var p = self
        return list.contains { p.isLegalPseudo($0, checkPawnDropMate: false) }
    }

    public var isCheckmate: Bool { !hasLegalMove() }
    public func isLegal(_ m: Move) -> Bool { legalMoves().contains(m) }

    /// 指せない理由をやさしい言葉で返す(打つ手のみ)
    public func dropProblem(_ t: PieceType, at sq: Square) -> String? {
        if self[sq] != nil { return "駒があるマスには打てません" }
        if isDead(t.rawValue, sq.rank) { return "そこに打つと\(t.name)が二度と動けないので反則です(行き所のない駒)" }
        if t == .pawn {
            for r in 1...9 where self[Square(file: sq.file, rank: r)] == Piece(.pawn, side) {
                return "同じ筋に歩が2枚になるので反則です(二歩)"
            }
        }
        let m = Move(drop: t.rawValue, to: sq.index)
        let next = playing(m)
        if next.inCheck(side) { return "王手を防げていません" }
        if t == .pawn && next.inCheck(next.side) && !next.hasLegalMove() { return "歩を打って詰ますのは反則です(打ち歩詰め)" }
        return nil
    }

    // MARK: 棋譜表記

    public func notation(_ m: Move, previousTo: Square? = nil, withMark: Bool = true) -> String {
        let mark = withMark ? side.mark : ""
        let dest = m.to == previousTo ? "同" : m.to.japanese
        let type = m.drop ?? (m.from.flatMap { self[$0]?.type } ?? .pawn)
        let rivals = legalMoves().filter { $0.to == m.to && $0.from != nil && $0.from != m.from && self[$0.from!]?.type == type }
        var suffix = ""
        if m.drop != nil {
            if !rivals.isEmpty { suffix = "打" }
        } else if let from = m.from {
            let others = Set(rivals.compactMap(\.from))
            if !others.isEmpty {
                func dy(_ s: Square) -> Int { ((s.rank - m.to.rank) * (side == .black ? 1 : -1)).signum() }  // 1=上がる
                func dx(_ s: Square) -> Int { (m.to.file - s.file) * (side == .black ? 1 : -1) }               // +なら右側の駒
                let v = dy(from) > 0 ? "上" : (dy(from) == 0 ? "寄" : "引")
                if !others.contains(where: { dy($0) == dy(from) }) {
                    suffix = v
                } else if dx(from) == 0 && dy(from) > 0 && type != .horse && type != .dragon {
                    suffix = "直"
                } else {
                    let right = others.allSatisfy { dx($0) < dx(from) }, left = others.allSatisfy { dx($0) > dx(from) }
                    suffix = right ? "右" : (left ? "左" : (dx(from) > 0 ? "右" : "左") + v)
                }
            }
            if m.promote { suffix += "成" } else if type.canPromote && (inZone(from.rank) || inZone(m.to.rank)) { suffix += "不成" }
        }
        return mark + dest + type.name + suffix
    }
}

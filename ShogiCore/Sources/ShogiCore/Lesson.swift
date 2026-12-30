import Foundation

public enum LessonStep: Sendable {
    /// 説明だけ。marks は盤上で光らせるマス(USI表記)
    case say(String, marks: [String] = [])
    /// 生徒が指す。accept のどれでも正解。wrong は「惜しい手」への個別の解説
    case you(accept: [String], ask: String, hint: String, ok: String, wrong: [String: String] = [:])
    /// 相手が自動で指す
    case opp(String, String)
    /// 局面を切り替える。moves は sfen からの手順
    case set(sfen: String, moves: String = "", text: String, marks: [String] = [])
    /// 相手の駒をすべて取るミニゲーム
    case capture(sfen: String, ask: String, best: Int)
    /// 択一クイズ
    case quiz(String, options: [String], answer: Int, explain: String)
}

public struct Lesson: Identifiable, Sendable {
    public let id: String
    public let title: String
    public let subtitle: String
    public let glyph: String
    public let user: Side
    /// true なら生徒側だけが続けて指す(囲いの練習など)
    public let solo: Bool
    public let steps: [LessonStep]
    init(_ id: String, _ title: String, _ subtitle: String, glyph: String, user: Side = .black, solo: Bool = false, _ steps: [LessonStep]) {
        self.id = id; self.title = title; self.subtitle = subtitle; self.glyph = glyph
        self.user = user; self.solo = solo; self.steps = steps
    }
}

public struct Chapter: Identifiable, Sendable {
    public let id: String
    public let title: String
    public let lead: String
    public let lessons: [Lesson]
}

public extension Position {
    init?(sfen: String, moves: String) {
        self.init(sfen: sfen == "startpos" ? Position.startSFEN : sfen)
        for u in moves.split(separator: " ") {
            guard let m = Move(usi: String(u)), isLegal(m) else { return nil }
            play(m)
        }
    }
}

public struct Tsume: Identifiable, Sendable {
    public let id: String
    public let sfen: String
    public let plies: Int
}

public struct GlossaryItem: Identifiable, Sendable {
    public var id: String { term }
    public let term: String, reading: String, text: String
}

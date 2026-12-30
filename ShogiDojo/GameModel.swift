import SwiftUI
import ShogiCore

struct GameSetup: Codable, Hashable {
    var level: Level = .easy
    var style: PlayStyle = .any
    var handicap: Handicap = .none
    var userSide: Side = .black
    var coach = true
}

enum Handicap: String, Codable, CaseIterable, Identifiable {
    case none, two, four, six, eight, ten
    var id: String { rawValue }
    var name: String { ["平手(ハンデなし)", "二枚落ち", "四枚落ち", "六枚落ち", "八枚落ち", "十枚落ち"][Self.allCases.firstIndex(of: self)!] }
    var detail: String { ["お互い全部の駒で対局", "相手の飛・角なし", "飛・角・香なし", "飛・角・香・桂なし", "相手は金2枚と歩だけ", "相手は玉と歩だけ"][Self.allCases.firstIndex(of: self)!] }
    var sfen: String {
        let own = "/ppppppppp/9/9/9/PPPPPPPPP/1B5R1/LNSGKGSNL w -"
        switch self {
        case .none: return Position.startSFEN
        case .two: return "lnsgkgsnl/9" + own
        case .four: return "1nsgkgsn1/9" + own
        case .six: return "2sgkgs2/9" + own
        case .eight: return "3gkg3/9" + own
        case .ten: return "4k4/9" + own
        }
    }
}

extension Level {
    var name: String { ["ひよこ", "うさぎ", "こいぬ", "きつね", "たか", "りゅう"][order - 1] }
    var emoji: String { ["🐥", "🐰", "🐶", "🦊", "🦅", "🐲"][order - 1] }
    var detail: String { ["よくうっかりする。最初の一勝に", "うっかりはするけれど、詰ませるのは得意", "ときどきミスをする", "駒の損得をきちんと読む", "数手先まで読んでくる", "このアプリの最強。腕だめしに"][order - 1] }
    /// 勝つと何級・何段か
    var goal: String { let m = Standing.milestone(for: self); return m.wins == 1 ? "勝てば\(m.title)" : "\(m.wins)勝で\(m.title)" }
}
extension PlayStyle {
    var name: String {
        switch self {
        case .any: "おまかせ"; case .silver: "棒銀"; case .fourthFile: "四間飛車"; case .centralRook: "中飛車"
        case .yagura: "矢倉"; case .demon: "鬼殺し"; case .ishida: "早石田"; case .oddBishop: "筋違い角"
        }
    }
}

actor Brain {
    private let engine = Engine()
    func choose(_ p: Position, setup: GameSetup, played: [Move]) -> Move? {
        let style = setup.handicap == .none ? setup.style : .any
        return engine.choose(p, level: setup.level, style: style, played: played)
    }
    func best(_ p: Position, depth: Int = 6, time: Double = 0.5) -> Engine.Result { engine.search(p, maxDepth: depth, time: time) }
    /// 指した手がどれだけ損か。返り値の reply は相手の最善の応手
    func judge(_ p: Position, _ m: Move, time: Double) -> (loss: Int, best: Move?, reply: Move?, score: Int) {
        let b = engine.search(p, maxDepth: 5, time: time)
        let q = p.playing(m)
        guard q.hasLegalMove() else { return (0, b.move, nil, Engine.mate) }
        let r = engine.search(q, maxDepth: 5, time: time)
        return (b.move == m ? 0 : max(0, b.score + r.score), b.move, r.move, -r.score)
    }
}

/// 損な手の理由をやさしく説明する
func explain(_ q: Position, reply: Move?, score: Int, after m: Move) -> String {
    guard let reply else { return "もっと良い手がありそうです。" }
    let s = q.notation(reply, previousTo: m.to)
    if score < -(Engine.mate - 200) { return "このままだと \(s) から、玉が詰まされてしまいます。" }
    if let cap = q[reply.to] {
        let taken = "\(s) と、\(cap.type.name)を取られてしまいます。"
        return q.playing(reply).attackers(of: reply.to, by: q.side.opponent).isEmpty ? taken + "取り返すこともできません。" : taken + "取り返せますが、全体では損になりそうです。"
    }
    let next = q.playing(reply)
    let hit = Square.all.filter { sq in
        guard let p = next[sq], p.side != q.side, p.type != .king, p.type != .pawn else { return false }
        return next.attackers(of: sq, by: q.side).contains(reply.to)
    }
    if next.inCheck(next.side), let h = hit.first { return "\(s) が、王手と\(next[h]!.type.name)取りになってしまいます。" }
    if hit.count >= 2 { return "\(s) で、\(next[hit[0]]!.type.name)と\(next[hit[1]]!.type.name)の両取りをかけられてしまいます。" }
    if reply.promote { return "\(s) と成り込まれてしまいます。" }
    return "\(s) と指されると、苦しくなりそうです。"
}

func reason(_ p: Position, _ m: Move) -> String {
    let q = p.playing(m)
    if !q.hasLegalMove() { return "これで詰みです!" }
    if p.inCheck(p.side) { return "王手をしっかり防ぐ手です。" }
    if let c = p[m.to] { return "\(c.type.name)を取れます。" + (q.inCheck(q.side) ? "王手にもなります。" : "") }
    if q.inCheck(q.side) { return "王手をかけて攻めを続けます。" }
    // ただで取られそうだった駒が、この手で助かるか
    let us = p.side
    func hanging(_ x: Position, _ s: Square) -> Bool { !x.attackers(of: s, by: us.opponent).isEmpty && x.attackers(of: s, by: us).isEmpty }
    let saved = Square.all.filter { s in
        guard s != m.from, s != m.to, let pc = p[s], pc.side == us, pc.type != .king, pc.type != .pawn else { return false }
        return hanging(p, s) && !hanging(q, s)
    }.max { PieceValue.of(p[$0]!.type) < PieceValue.of(p[$1]!.type) }
    if let saved { return "狙われている\(saved.japanese)の\(p[saved]!.type.name)を守ります。" }
    if m.promote { return "敵陣に成り込んで、駒を強くします。" }
    if let f = m.from, let t = p[f]?.type {
        if !p.attackers(of: f, by: p.side.opponent).isEmpty && t != .pawn { return "狙われている\(t.name)を安全にします。" }
        switch t {
        case .king: return "玉を安全な場所へ近づけます。"
        case .gold: return "金で守りを固めます。"
        case .silver: return "銀を前線や守りの要所へ進めます。"
        case .pawn: return "歩を進めて、駒の働く場所を広げます。"
        case .rook, .bishop, .horse, .dragon: return "大駒をよく働く場所へ動かします。"
        default: return "駒を働かせる手です。"
        }
    }
    return "持ち駒を打って、相手にプレッシャーをかけます。"
}

@MainActor @Observable
final class GameModel {
    struct Saved: Codable { var setup: GameSetup; var moves: [Move]; var helped: Bool? }
    struct Warning { let text: String; let loss: Int }
    enum Outcome { case win, lose, draw }

    let setup: GameSetup
    let board: BoardModel
    private(set) var moves: [Move] = []
    private(set) var positions: [Position]
    private(set) var thinking = false
    private(set) var comment = ""
    private(set) var mood: HatoTeacher.Mood = .normal
    private(set) var warning: Warning?
    private(set) var outcome: Outcome?
    private(set) var ending = ""
    private(set) var evalForUser = 0
    /// ヒントか待ったを使ったか(先生に止められて考え直すのは含まない)
    private(set) var helped = false
    /// 昇級・昇段の節目に数える対局か
    var isSolo: Bool { setup.handicap == .none && !helped }
    @ObservationIgnored private let brain = Brain()
    @ObservationIgnored private var token = 0
    @ObservationIgnored var onFinish: (Bool) -> Void = { _ in }

    init(setup: GameSetup, resume: [Move] = [], helped: Bool = false) {
        self.setup = setup; self.helped = helped
        let p = Position(sfen: setup.handicap.sfen)!
        positions = [p]
        board = BoardModel(p, bottom: setup.userSide)
        for m in resume where positions.last!.isLegal(m) { moves.append(m); positions.append(positions.last!.playing(m)) }
        board.set(positions.last!, last: moves.last, animated: false)
        board.onMove = { [weak self] in self?.user($0) }
        comment = resume.isEmpty ? "よろしくお願いします。" : "続きから始めましょう。"
        proceed()
    }

    static func load() -> Saved? { UserDefaults.standard.data(forKey: "game").flatMap { try? JSONDecoder().decode(Saved.self, from: $0) } }
    private func save() {
        if outcome != nil || moves.isEmpty { UserDefaults.standard.removeObject(forKey: "game") }
        else if let d = try? JSONEncoder().encode(Saved(setup: setup, moves: moves, helped: helped)) { UserDefaults.standard.set(d, forKey: "game") }
    }

    var myTurn: Bool { board.position.side == setup.userSide }

    private func push(_ m: Move) {
        moves.append(m); board.play(m); positions.append(board.position); save()
    }

    private func user(_ m: Move) {
        let before = board.position
        push(m); board.active = false; comment = ""
        if checkEnd() { return }
        guard setup.coach else { return proceed() }
        thinking = true; token += 1; let my = token
        Task {
            let j = await brain.judge(before, m, time: 0.45)
            guard my == token else { return }
            evalForUser = j.score
            // 大きく損をする手だけ、相手が指す前に知らせる
            if j.loss >= 280 && j.score < 1500 {
                thinking = false; mood = .worried; Feedback.shared.wrong()
                warning = Warning(text: explain(board.position, reply: j.reply, score: j.score, after: m), loss: j.loss)
            } else { proceed() }
        }
    }
    func acceptWarning() { warning = nil; mood = .normal; proceed() }

    private func proceed() {
        if checkEnd() { return }
        if myTurn { thinking = false; board.active = true; refreshEval(); return }
        board.active = false; thinking = true; token += 1; let my = token
        let p = board.position, played = moves, s = setup
        Task {
            let start = Date()
            let m = await brain.choose(p, setup: s, played: played)
            let wait = 0.6 - Date().timeIntervalSince(start)
            if wait > 0 { try? await Task.sleep(for: .seconds(wait)) }
            guard my == token, let m else { return }
            let note = p.notation(m, previousTo: played.last?.to)
            thinking = false; push(m); mood = .normal
            comment = "\(note) と指しました。" + (board.position.inCheck(setup.userSide) ? "王手です! 逃げる・取る・間に駒を入れる、のどれかで防ぎましょう。" : "あなたの番です。")
            if checkEnd() { return }
            board.active = true
            refreshEval()
        }
    }
    private func refreshEval() {
        guard setup.coach else { return }
        let p = board.position, my = token
        Task {
            let r = await brain.best(p, depth: 4, time: 0.3)
            if my == token && board.position.key == p.key { evalForUser = r.score }
        }
    }

    @discardableResult private func checkEnd() -> Bool {
        let p = board.position
        if !p.hasLegalMove() { end(p.side == setup.userSide ? .lose : .win, "\(moves.count)手で\(p.side == .black ? "後手" : "先手")の勝ち(詰み)"); return true }
        if positions.filter({ $0.key == p.key }).count >= 4 {
            // 繰り返しの間ずっと王手をかけていた側の負け
            let first = positions.firstIndex { $0.key == p.key }!
            for s in [Side.black, .white] {
                let replies = positions[(first + 1)...].filter { $0.side == s.opponent }
                if !replies.isEmpty && replies.allSatisfy({ $0.inCheck($0.side) }) {
                    end(s == setup.userSide ? .lose : .win, "連続王手の千日手"); return true
                }
            }
            end(.draw, "千日手で引き分け"); return true
        }
        return false
    }
    private func end(_ o: Outcome, _ t: String) {
        token += 1; outcome = o; ending = t; thinking = false; board.active = false; warning = nil
        mood = o == .win ? .happy : .normal
        comment = o == .win ? "お見事! あなたの勝ちです。" : (o == .lose ? "負けも大事な一歩。振り返りで、次に生かしましょう。" : "同じ局面が4回現れたので引き分けです。")
        save(); if o == .win { Feedback.shared.success() }
        onFinish(o == .win)
    }
    func resign() { end(.lose, "投了") }

    /// 自分の番まで戻す
    func undo() {
        guard outcome == nil else { return }
        let count = positions.indices.dropLast().last { positions[$0].side == setup.userSide }
        guard let count else { return }
        if warning == nil { helped = true }
        token += 1; warning = nil; mood = .normal
        positions = Array(positions[...count]); moves = Array(moves.prefix(count))
        board.set(positions.last!, last: moves.last); save()
        comment = "戻しました。じっくり考えてみましょう。"
        proceed()
    }
    var canUndo: Bool { outcome == nil && positions.dropLast().contains { $0.side == setup.userSide } }

    func hint() {
        guard board.active else { return }
        let p = board.position, my = token
        comment = "考えています…"; board.active = false
        Task {
            let r = await brain.best(p, depth: 8, time: 1.0)
            guard my == token else { return }
            board.active = true
            guard let m = r.move else { return }
            board.hint = m; helped = true; save()
            comment = "おすすめは \(p.notation(m, previousTo: moves.last?.to))。\(reason(p, m))"
        }
    }
    func stop() { token += 1 }
}

import SwiftUI
import ShogiCore

@MainActor @Observable
final class BoardModel {
    struct Item: Identifiable { let id: Int; var square: Square; var piece: Piece }

    private(set) var position = Position()
    private(set) var items: [Item] = []
    private(set) var last: Move?
    private(set) var legal: [Move] = []
    var selectedSquare: Square?
    var selectedDrop: PieceType?
    var pendingPromotion: (yes: Move, no: Move)?
    var marks: Set<Square> = []
    var hint: Move?
    var notice: String?
    /// 触れるかどうか
    var active = false { didSet { if !active { clearSelection() } } }
    var dropsAllowed = true
    /// 下側に表示する側
    var bottom: Side = .black
    @ObservationIgnored var onMove: (Move) -> Void = { _ in }
    @ObservationIgnored private var nextID = 0

    init(_ p: Position = Position(), bottom: Side = .black) { self.bottom = bottom; set(p, animated: false) }

    func set(_ p: Position, last: Move? = nil, animated: Bool = true) {
        var pool = items
        var fresh: [Item] = []
        var missing: [(Square, Piece)] = []
        for sq in Square.all {
            guard let pc = p[sq] else { continue }
            if let i = pool.firstIndex(where: { $0.square == sq && $0.piece == pc }) { fresh.append(pool.remove(at: i)) }
            else { missing.append((sq, pc)) }
        }
        for (sq, pc) in missing {
            if let i = pool.firstIndex(where: { $0.piece.type.base == pc.type.base && $0.piece.side == pc.side }) {
                var it = pool.remove(at: i); it.square = sq; it.piece = pc; fresh.append(it)
            } else { nextID += 1; fresh.append(Item(id: nextID, square: sq, piece: pc)) }
        }
        fresh.sort { $0.id < $1.id }
        withAnimation(animated ? .snappy(duration: 0.28) : nil) { items = fresh }
        position = p; self.last = last
        refresh()
    }

    func play(_ m: Move) {
        let next = position.playing(m)
        withAnimation(.snappy(duration: 0.24)) {
            items.removeAll { $0.square == m.to }
            if let from = m.from, let i = items.firstIndex(where: { $0.square == from }) {
                items[i].square = m.to
                items[i].piece = next[m.to]!
            } else if let pc = next[m.to] {
                nextID += 1; items.append(Item(id: nextID, square: m.to, piece: pc))
            }
        }
        position = next; last = m
        refresh()
        Feedback.shared.move()
    }
    func passTurn() { position.passTurn(); refresh() }

    private func refresh() { legal = position.legalMoves(); hint = nil; clearSelection() }
    func clearSelection() { selectedSquare = nil; selectedDrop = nil; pendingPromotion = nil }

    var targets: Set<Square> {
        if let s = selectedSquare { return Set(legal.filter { $0.from == s }.map(\.to)) }
        if let d = selectedDrop { return Set(legal.filter { $0.drop == d }.map(\.to)) }
        return []
    }

    func tap(_ sq: Square) {
        guard active, pendingPromotion == nil else { return }
        notice = nil
        if let from = selectedSquare, sq != from {
            let ms = legal.filter { $0.from == from && $0.to == sq }
            if ms.count == 2 { pendingPromotion = (ms.first { $0.promote }!, ms.first { !$0.promote }!); return }
            if let m = ms.first { commit(m); return }
        } else if let d = selectedDrop, position[sq]?.side != position.side {
            if let m = legal.first(where: { $0.drop == d && $0.to == sq }) { commit(m); return }
            notice = position.dropProblem(d, at: sq); Feedback.shared.wrong(); return
        }
        selectedDrop = nil
        if sq == selectedSquare { selectedSquare = nil; return }
        if position[sq]?.side == position.side {
            selectedSquare = sq
            if !legal.contains(where: { $0.from == sq }) {
                notice = position.inCheck(position.side) ? "王手をかけられています。まず王手を防ぎましょう" : "この駒は今は動けません"
            }
        } else {
            if selectedSquare != nil { notice = "そのマスには動けません" }
            selectedSquare = nil
        }
    }
    func tapHand(_ t: PieceType) {
        guard active, dropsAllowed, pendingPromotion == nil, position.handCount(position.side, t) > 0 else { return }
        notice = nil; selectedSquare = nil
        selectedDrop = selectedDrop == t ? nil : t
    }
    func commit(_ m: Move) { clearSelection(); marks = []; hint = nil; onMove(m) }
}

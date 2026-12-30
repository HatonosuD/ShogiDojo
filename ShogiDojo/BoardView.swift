import SwiftUI
import ShogiCore

/// 盤と両者の駒台
struct BoardArea: View {
    @Bindable var model: BoardModel
    var side: CGFloat            // 盤の一辺
    static let handRatio: CGFloat = 0.125
    static func side(width: CGFloat, height: CGFloat) -> CGFloat { min(width, height / (1.06 + handRatio * 2 + 0.03)) }

    var body: some View {
        VStack(spacing: side * 0.015) {
            HandView(model: model, side: model.bottom.opponent, height: side * Self.handRatio)
            BoardView(model: model).frame(width: side, height: side * 1.06)
            HandView(model: model, side: model.bottom, height: side * Self.handRatio)
        }
        .frame(width: side)
    }
}

struct HandView: View {
    let model: BoardModel
    let side: Side
    let height: CGFloat
    var body: some View {
        let mine = side == model.bottom
        let types: [PieceType] = [.rook, .bishop, .gold, .silver, .knight, .lance, .pawn].filter { model.position.handCount(side, $0) > 0 }
        HStack(spacing: height * 0.06) {
            Text(side.mark).font(.system(size: height * 0.42)).foregroundStyle(Theme.ink)
                .padding(.horizontal, height * 0.12)
                .background(model.position.side == side ? Theme.gold.opacity(0.55) : .clear, in: Capsule())
                .accessibilityLabel(side == .black ? "先手の駒台" : "後手の駒台")
            if types.isEmpty { Text("持ち駒なし").font(.caption).foregroundStyle(Theme.sub) }
            ForEach(types, id: \.self) { t in
                let n = model.position.handCount(side, t)
                Button { model.tapHand(t) } label: {
                    KomaView(text: t.kanji)
                        .frame(height: height * 0.82)
                        .overlay(alignment: .bottomTrailing) {
                            if n > 1 {
                                Text("\(n)").font(.system(size: height * 0.26, weight: .bold)).foregroundStyle(.white)
                                    .padding(.horizontal, height * 0.09).background(Theme.indigo, in: Capsule())
                                    .offset(x: height * 0.05)
                            }
                        }
                        .padding(height * 0.04)
                        .background(mine && model.selectedDrop == t ? Theme.accent.opacity(0.4) : .clear, in: RoundedRectangle(cornerRadius: 8))
                        .background(model.hint?.drop == t && model.position.side == side ? Theme.good.opacity(0.5) : .clear, in: RoundedRectangle(cornerRadius: 8))
                }
                .buttonStyle(.plain)
                .allowsHitTesting(model.position.side == side && mine)
                .accessibilityLabel("持ち駒 \(t.name) \(n)枚")
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, height * 0.12)
        .frame(height: height)
        .background(Theme.card.opacity(0.8), in: RoundedRectangle(cornerRadius: height * 0.22))
    }
}

struct BoardView: View {
    @Bindable var model: BoardModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { g in
            let label = g.size.width * 0.045
            let cw = (g.size.width - label - g.size.width * 0.02) / 9
            let ch = (g.size.height - label - g.size.width * 0.02) / 9
            let ox = g.size.width * 0.02, oy = label
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 6)
                    .fill(LinearGradient(colors: [Color(light: 0xEDC98A, dark: 0xC79A58), Color(light: 0xDDB06A, dark: 0xB18446)], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .shadow(color: .black.opacity(0.22), radius: 6, y: 4)
                highlights(cw, ch).offset(x: ox, y: oy)
                grid(cw, ch).offset(x: ox, y: oy).allowsHitTesting(false)
                labels(cw, ch, ox, oy, label)
                ForEach(model.items) { it in
                    KomaView(text: it.piece.type == .king && it.piece.side == .white ? "王" : it.piece.type.kanji, red: it.piece.type.isPromoted)
                        .frame(width: cw * 0.9, height: ch * 0.92)
                        .rotationEffect(.degrees(it.piece.side == model.bottom ? 0 : 180))
                        .scaleEffect(model.selectedSquare == it.square ? 1.12 : 1)
                        .position(center(it.square, cw, ch, ox, oy))
                        .zIndex(model.last?.to == it.square ? 1 : 0)
                        .transition(.opacity)
                }
                .allowsHitTesting(false)
                .accessibilityHidden(true)
                cells(cw, ch).offset(x: ox, y: oy).zIndex(2)
                if let p = model.pendingPromotion { promotion(p, cw) .frame(width: g.size.width, height: g.size.height).background(.black.opacity(0.35)).zIndex(3) }
            }
        }
        .environment(\.layoutDirection, .leftToRight)
    }

    private func col(_ s: Square) -> Int { model.bottom == .black ? 9 - s.file : s.file - 1 }
    private func row(_ s: Square) -> Int { model.bottom == .black ? s.rank - 1 : 9 - s.rank }
    private func square(_ c: Int, _ r: Int) -> Square {
        model.bottom == .black ? Square(file: 9 - c, rank: r + 1) : Square(file: c + 1, rank: 9 - r)
    }
    private func center(_ s: Square, _ cw: CGFloat, _ ch: CGFloat, _ ox: CGFloat, _ oy: CGFloat) -> CGPoint {
        CGPoint(x: ox + (CGFloat(col(s)) + 0.5) * cw, y: oy + (CGFloat(row(s)) + 0.5) * ch)
    }

    private func highlights(_ cw: CGFloat, _ ch: CGFloat) -> some View {
        Canvas { ctx, _ in
            func rect(_ s: Square) -> CGRect { CGRect(x: CGFloat(col(s)) * cw, y: CGFloat(row(s)) * ch, width: cw, height: ch) }
            let red = Color(red: 0.8, green: 0.2, blue: 0.1), green = Color(red: 0.1, green: 0.55, blue: 0.35)
            if let l = model.last {
                ctx.fill(Path(rect(l.to)), with: .color(red.opacity(0.32)))
                if let f = l.from { ctx.fill(Path(rect(f)), with: .color(red.opacity(0.14))) }
            }
            for m in model.marks { ctx.fill(Path(rect(m)), with: .color(Color(red: 1, green: 0.95, blue: 0.4).opacity(0.75))) }
            if let s = model.selectedSquare { ctx.fill(Path(rect(s)), with: .color(green.opacity(0.4))) }
            if let h = model.hint {
                ctx.fill(Path(rect(h.to)), with: .color(green.opacity(0.55)))
                if let f = h.from { ctx.fill(Path(rect(f)), with: .color(green.opacity(0.35))) }
            }
        }
        .frame(width: cw * 9, height: ch * 9)
    }

    private func grid(_ cw: CGFloat, _ ch: CGFloat) -> some View {
        Canvas { ctx, _ in
            var p = Path()
            for i in 0...9 {
                p.move(to: CGPoint(x: CGFloat(i) * cw, y: 0)); p.addLine(to: CGPoint(x: CGFloat(i) * cw, y: ch * 9))
                p.move(to: CGPoint(x: 0, y: CGFloat(i) * ch)); p.addLine(to: CGPoint(x: cw * 9, y: CGFloat(i) * ch))
            }
            let ink = Color(red: 0.25, green: 0.16, blue: 0.06)
            ctx.stroke(p, with: .color(ink.opacity(0.75)), lineWidth: 0.8)
            ctx.stroke(Path(CGRect(x: 0, y: 0, width: cw * 9, height: ch * 9)), with: .color(ink), lineWidth: 1.8)
            for x in [3, 6] { for y in [3, 6] {
                ctx.fill(Path(ellipseIn: CGRect(x: CGFloat(x) * cw - 2.5, y: CGFloat(y) * ch - 2.5, width: 5, height: 5)), with: .color(ink))
            } }
        }
        .frame(width: cw * 9, height: ch * 9)
    }

    private func labels(_ cw: CGFloat, _ ch: CGFloat, _ ox: CGFloat, _ oy: CGFloat, _ size: CGFloat) -> some View {
        ZStack {
            ForEach(0..<9, id: \.self) { i in
                Text("\(square(i, 0).file)").position(x: ox + (CGFloat(i) + 0.5) * cw, y: oy / 2)
                Text(String(Array("一二三四五六七八九")[square(0, i).rank - 1])).position(x: ox + cw * 9 + size / 2, y: oy + (CGFloat(i) + 0.5) * ch)
            }
        }
        .font(.system(size: size * 0.68, weight: .semibold))
        .foregroundStyle(Color(red: 0.25, green: 0.16, blue: 0.06))
        .allowsHitTesting(false).accessibilityHidden(true)
    }

    private func cells(_ cw: CGFloat, _ ch: CGFloat) -> some View {
        let targets = model.targets
        return VStack(spacing: 0) {
            ForEach(0..<9, id: \.self) { r in
                HStack(spacing: 0) {
                    ForEach(0..<9, id: \.self) { c in
                        let s = square(c, r)
                        ZStack {
                            Color.clear.contentShape(Rectangle())
                            if targets.contains(s) {
                                if model.position[s] == nil { Circle().fill(Color(red: 0.1, green: 0.5, blue: 0.32).opacity(0.75)).frame(width: cw * 0.3) }
                                else { Rectangle().strokeBorder(Color(red: 0.8, green: 0.15, blue: 0.08), lineWidth: 3) }
                            }
                        }
                        .frame(width: cw, height: ch)
                        .onTapGesture { model.tap(s) }
                        .accessibilityElement()
                        .accessibilityLabel(describe(s))
                        .accessibilityAddTraits(.isButton)
                        .accessibilityAction { model.tap(s) }
                    }
                }
            }
        }
    }
    private func describe(_ s: Square) -> String {
        guard let p = model.position[s] else { return s.japanese }
        return "\(s.japanese) \(p.side == .black ? "先手" : "後手")の\(p.type.name)"
    }

    private func promotion(_ p: (yes: Move, no: Move), _ cw: CGFloat) -> some View {
        let t = p.yes.from.flatMap { model.position[$0]?.type } ?? .pawn
        return VStack(spacing: 14) {
            Text("成りますか?").font(Theme.title(20)).foregroundStyle(Theme.ink)
            HStack(spacing: 18) {
                Button { model.commit(p.yes) } label: { VStack { KomaView(text: t.promoted.kanji, red: true).frame(height: 76); Text("成る").font(.headline) } }
                    .accessibilityLabel("成る")
                Button { model.commit(p.no) } label: { VStack { KomaView(text: t.kanji).frame(height: 76); Text("成らない").font(.headline) } }
                    .accessibilityLabel("成らない")
            }
            .foregroundStyle(Theme.ink)
            Button("やめる") { model.clearSelection() }.font(.subheadline).foregroundStyle(Theme.sub)
        }
        .padding(20).background(Theme.card, in: RoundedRectangle(cornerRadius: 20))
    }
}

/// 盤と説明パネルの並べ方。縦長なら上下、横長(iPad横向きなど)なら左右に並べる。
struct BoardStage<Panel: View>: View {
    let model: BoardModel
    @ViewBuilder var panel: Panel
    var body: some View {
        GeometryReader { g in
            let wide = g.size.width > g.size.height * 1.05
            if wide {
                let s = BoardArea.side(width: g.size.width * 0.6, height: g.size.height - 24)
                HStack(alignment: .top, spacing: 24) {
                    BoardArea(model: model, side: s)
                    panel.frame(maxWidth: 520, maxHeight: .infinity)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(12)
            } else {
                let roomy = g.size.width > 600
                let s = BoardArea.side(width: g.size.width - (roomy ? 48 : 12), height: g.size.height - (roomy ? 330 : 215))
                VStack(spacing: 8) {
                    BoardArea(model: model, side: s)
                    panel.frame(maxWidth: 720, maxHeight: .infinity).padding(.horizontal, 12)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.vertical, 4)
            }
        }
        .background(Theme.ground)
    }
}

/// はと先生の吹き出し
struct TeacherBubble: View {
    var mood: HatoTeacher.Mood = .normal
    let text: String
    var ask: String?
    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            HatoTeacher(mood: mood).frame(width: 46)
            VStack(alignment: .leading, spacing: 8) {
                if !text.isEmpty { Text(text).font(.callout).foregroundStyle(Theme.ink).fixedSize(horizontal: false, vertical: true) }
                if let ask {
                    Label(ask, systemImage: "hand.tap.fill").font(.callout.bold()).foregroundStyle(Theme.accent).fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .card(14)
    }
}

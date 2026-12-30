import SwiftUI
import ShogiCore

struct TsumeListView: View {
    @Environment(ProgressStore.self) private var progress
    @State private var open: Tsume?
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    TeacherBubble(text: "詰将棋は、王手の連続で玉を詰ますパズルです。毎日1題ずつ解くだけで、終盤の強さがぐんと変わります。")
                    section(1, "1手詰", "一発で決める形を覚える")
                    section(3, "3手詰", "「こう指す、こう逃げる、こう詰ます」を読む")
                }
                .padding(16).frame(maxWidth: 1040)
            }
            .frame(maxWidth: .infinity).background(Theme.ground).navigationTitle("詰将棋")
            .navigationDestination(item: $open) { TsumeView(first: $0) }
        }
    }
    private func section(_ plies: Int, _ title: String, _ lead: String) -> some View {
        let list = TsumeBook.all.filter { $0.plies == plies }
        let done = list.filter { progress.data.tsume.contains($0.id) }.count
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(title).font(Theme.title(24)).foregroundStyle(Theme.ink)
                Text(lead).font(.footnote).foregroundStyle(Theme.sub)
                Spacer(); Text("\(done)/\(list.count)").font(.subheadline.bold().monospacedDigit()).foregroundStyle(Theme.good)
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 58), spacing: 10)], spacing: 10) {
                ForEach(Array(list.enumerated()), id: \.element.id) { i, t in
                    let ok = progress.data.tsume.contains(t.id)
                    Button { open = t } label: {
                        Text("\(i + 1)").font(.title3.bold().monospacedDigit()).foregroundStyle(ok ? .white : Theme.ink)
                            .frame(maxWidth: .infinity, minHeight: 56)
                            .background(ok ? Theme.good : Theme.card, in: RoundedRectangle(cornerRadius: 14))
                    }
                    .buttonStyle(.plain).accessibilityLabel("\(title) 第\(i + 1)問\(ok ? " 正解済み" : "")")
                }
            }
        }
    }
}

struct TsumeView: View {
    @State private var problem: Tsume
    @State private var board = BoardModel()
    @State private var left = 1
    @State private var text = ""
    @State private var mood: HatoTeacher.Mood = .normal
    @State private var solved = false
    @State private var revealed = false
    @State private var token = 0
    @Environment(ProgressStore.self) private var progress

    init(first: Tsume) { _problem = State(initialValue: first) }

    private var number: Int { TsumeBook.all.filter { $0.plies == problem.plies }.firstIndex { $0.id == problem.id }! + 1 }

    var body: some View {
        BoardStage(model: board) {
            VStack(spacing: 10) {
                ScrollView {
                    VStack(spacing: 8) {
                        TeacherBubble(mood: mood, text: text, ask: solved ? nil : "先手(☗)の番。あと\(left)手で詰ましてください")
                        if let n = board.notice { Label(n, systemImage: "exclamationmark.triangle.fill").font(.footnote).foregroundStyle(Theme.accent) }
                    }
                }
                .scrollBounceBehavior(.basedOnSize)
                HStack(spacing: 10) {
                    if solved {
                        Button("もう一度") { load() }.buttonStyle(SoftButton())
                        if let n = following { Button("次の問題") { problem = n; load() }.buttonStyle(PrimaryButton()) }
                    } else {
                        Button { load() } label: { Label("最初から", systemImage: "arrow.counterclockwise") }.buttonStyle(SoftButton())
                        Button { reveal() } label: { Label("答えを見る", systemImage: "lightbulb.fill") }.buttonStyle(SoftButton())
                    }
                }
            }
            .padding(.bottom, 6)
        }
        .navigationTitle("\(problem.plies)手詰 第\(number)問").navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        .onAppear { if text.isEmpty { load() } }
    }

    private var following: Tsume? {
        let i = TsumeBook.all.firstIndex { $0.id == problem.id }!
        return i + 1 < TsumeBook.all.count ? TsumeBook.all[i + 1] : nil
    }

    private func load() {
        token += 1
        board.set(Position(sfen: problem.sfen)!)
        left = problem.plies; solved = false; revealed = false; mood = .normal
        text = problem.plies == 1 ? "王手をかけて、玉の逃げ道がなくなる一手を探しましょう。" : "まずは王手になる手を全部探して、相手が一番逃げにくいものを選びましょう。"
        board.onMove = { attack($0) }
        board.active = true
    }

    private func attack(_ m: Move) {
        let p = board.position
        let good = TsumeSolver.matingMoves(p, plies: left)
        guard good.contains(m) else {
            mood = .worried; Feedback.shared.wrong()
            let q = p.playing(m)
            if !q.inCheck(.white) { text = "\(p.notation(m)) は王手になっていません。詰将棋は、必ず王手を続けます。" }
            else if let d = TsumeSolver.bestDefense(q, plies: max(1, left - 2)) {
                text = "\(p.notation(m)) には \(q.notation(d, previousTo: m.to)) で、\(left)手では詰みません。"
            }
            return
        }
        board.play(m); left -= 1; mood = .normal
        if left == 0 {
            board.active = false; solved = true; mood = .happy; Feedback.shared.success()
            if revealed { text = "これで詰みです。形を覚えたら、答えを見ずにもう一度解いてみましょう。" }
            else { let g = progress.finish(tsume: problem); text = "お見事、詰みです! +\(g)点" }
            return
        }
        text = "いい手です。相手の応手を見てみましょう。"
        board.active = false
        token += 1; let my = token
        Task {
            try? await Task.sleep(for: .milliseconds(650))
            guard my == token, let d = TsumeSolver.bestDefense(board.position, plies: left - 1) else { return }
            let s = board.position.notation(d, previousTo: m.to)
            board.play(d); left -= 1; board.active = true; text = "\(s) と応じました。さあ、仕上げです。"
        }
    }

    private func reveal() {
        guard board.active, let m = TsumeSolver.matingMoves(board.position, plies: left).first else { return }
        revealed = true; board.clearSelection(); board.hint = m; mood = .normal
        text = "正解は \(board.position.notation(m)) です。緑のマスを見て、実際に指してみましょう。"
    }
}

import SwiftUI
import ShogiCore

struct PlaySetupView: View {
    @State private var setup = GameSetup()
    @State private var game: Start?
    @State private var saved = GameModel.load()
    @State private var chosen = false
    @Environment(ProgressStore.self) private var progress
    struct Start: Hashable { let id = UUID(); let setup: GameSetup; let moves: [Move]; var helped = false }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    if let s = saved {
                        Button { game = Start(setup: s.setup, moves: s.moves, helped: s.helped ?? false) } label: {
                            HStack {
                                Text(s.setup.level.emoji).font(.largeTitle)
                                VStack(alignment: .leading) { Text("対局の続きから").font(.headline); Text("\(s.setup.level.name)と対局中・\(s.moves.count)手目まで").font(.footnote) }
                                Spacer(); Image(systemName: "play.fill")
                            }
                            .foregroundStyle(.white).padding(16).background(Theme.indigo, in: RoundedRectangle(cornerRadius: 18))
                        }.buttonStyle(.plain)
                    }
                    group("対戦相手") {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 300), spacing: 8)], spacing: 8) {
                            ForEach(Level.allCases) { l in
                                Button { setup.level = l } label: {
                                    HStack(spacing: 12) {
                                        Text(l.emoji).font(.title)
                                        VStack(alignment: .leading, spacing: 2) { Text(l.name).font(.headline).foregroundStyle(Theme.ink); Text(l.detail).font(.footnote).foregroundStyle(Theme.sub) }
                                        Spacer()
                                        VStack(alignment: .trailing, spacing: 2) {
                                            Text(l.goal).font(.caption.bold()).foregroundStyle(Theme.good)
                                            if progress.soloWins(l) > 0 { Text("自力で\(progress.soloWins(l))勝").font(.caption2).foregroundStyle(Theme.sub) }
                                        }.fixedSize()
                                        Image(systemName: setup.level == l ? "checkmark.circle.fill" : "circle").foregroundStyle(setup.level == l ? Theme.accent : Theme.line).font(.title3)
                                    }
                                    .padding(12).background(Theme.card, in: RoundedRectangle(cornerRadius: 14))
                                    .overlay(RoundedRectangle(cornerRadius: 14).stroke(setup.level == l ? Theme.accent : .clear, lineWidth: 2))
                                }
                                .buttonStyle(.plain).accessibilityAddTraits(setup.level == l ? .isSelected : [])
                            }
                        }
                    }
                    Text("級や段がかかるのは、平手で、ヒントと待ったを使わずに勝った対局です。先生モードの注意は受けてもかまいません。").font(.footnote).foregroundStyle(Theme.sub)
                    group("相手の戦法") {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 92), spacing: 8)], spacing: 8) {
                            ForEach(PlayStyle.allCases) { s in
                                Button { setup.style = s } label: {
                                    Text(s.name).font(.subheadline.bold()).foregroundStyle(setup.style == s ? .white : Theme.ink)
                                        .frame(maxWidth: .infinity, minHeight: 44)
                                        .background(setup.style == s ? Theme.indigo : Theme.card, in: RoundedRectangle(cornerRadius: 12))
                                }.buttonStyle(.plain).accessibilityAddTraits(setup.style == s ? .isSelected : [])
                            }
                        }
                        .disabled(setup.handicap != .none).opacity(setup.handicap != .none ? 0.4 : 1)
                        Text(setup.handicap == .none ? "鬼殺しや早石田を選ぶと、習った受け方を実戦で試せます。" : "駒落ちでは、相手の戦法は選べません。").font(.footnote).foregroundStyle(Theme.sub)
                    }
                    group("ルール") {
                        VStack(spacing: 14) {
                            HStack {
                                VStack(alignment: .leading) { Text("ハンデ").foregroundStyle(Theme.ink); Text(setup.handicap.detail).font(.footnote).foregroundStyle(Theme.sub) }
                                Spacer()
                                Picker("ハンデ", selection: $setup.handicap) { ForEach(Handicap.allCases) { Text($0.name).tag($0) } }
                            }
                            if setup.handicap == .none {
                                Picker("手番", selection: $setup.userSide) { Text("先手で指す").tag(Side.black); Text("後手で指す").tag(Side.white) }.pickerStyle(.segmented)
                            }
                            Toggle(isOn: $setup.coach) {
                                Text("先生モード").foregroundStyle(Theme.ink); Text("大きなミスを、相手が指す前に教えます").font(.footnote).foregroundStyle(Theme.sub)
                            }.tint(Theme.good)
                        }.card()
                    }
                    Button("対局開始") {
                        var s = setup; if s.handicap != .none { s.userSide = .black }
                        game = Start(setup: s, moves: [])
                    }.buttonStyle(PrimaryButton()).frame(maxWidth: 480).frame(maxWidth: .infinity)
                }
                .padding(16).frame(maxWidth: 1040)
            }
            .frame(maxWidth: .infinity).background(Theme.ground).navigationTitle("対局")
            .navigationDestination(item: $game) { GameView(setup: $0.setup, moves: $0.moves, helped: $0.helped).id($0.id) }
            .onAppear {
                saved = GameModel.load()
                // 最初は、次の節目の相手を選んでおく
                if !chosen { chosen = true; setup.level = progress.standing.next?.level ?? .master }
            }
        }
    }
    private func group<C: View>(_ t: String, @ViewBuilder _ c: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 10) { Text(t).font(Theme.title(21)).foregroundStyle(Theme.ink); c() }
    }
}

struct GameView: View {
    @State private var game: GameModel
    @State private var gained: Int?
    @State private var confirmResign = false
    @State private var promoted: String?
    @State private var graduation = false
    @State private var review = false
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(ProgressStore.self) private var progress
    @Environment(\.dismiss) private var dismiss

    init(setup: GameSetup, moves: [Move], helped: Bool) { _game = State(initialValue: GameModel(setup: setup, resume: moves, helped: helped)) }

    var body: some View {
        BoardStage(model: game.board) {
            VStack(spacing: 8) {
                if game.setup.coach && game.outcome == nil { EvalBar(score: game.evalForUser) }
                ScrollView {
                    VStack(spacing: 8) {
                        if let w = game.warning { TeacherBubble(mood: .worried, text: "ちょっと待った! " + w.text) }
                        else if game.outcome != nil { result }
                        else { TeacherBubble(mood: game.mood, text: game.thinking ? "\(game.setup.level.emoji) \(game.setup.level.name)が考えています…" : game.comment) }
                        if let n = game.board.notice { Label(n, systemImage: "exclamationmark.triangle.fill").font(.footnote).foregroundStyle(Theme.accent) }
                        if sizeClass == .regular && !game.moves.isEmpty { KifuList(positions: game.positions, moves: game.moves) }
                    }
                }
                .scrollBounceBehavior(.basedOnSize)
                controls
            }
            .padding(.bottom, 6)
        }
        .navigationTitle("\(game.setup.level.emoji) \(game.setup.level.name)  \(game.moves.count)手目").navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        .onAppear {
            game.onFinish = { won in
                let before = progress.standing
                gained = progress.finishGame(won: won, level: game.setup.level, solo: game.isSolo)
                if progress.standing.rank > before.rank { promoted = progress.rank }
                if progress.standing.graduated && !before.graduated { graduation = true }
            }
        }
        .sheet(isPresented: $graduation) { GraduationView() }
        .onDisappear { if !review { game.stop() } }
        .navigationDestination(isPresented: $review) { ReviewView(setup: game.setup, positions: game.positions, moves: game.moves) }
    }

    @ViewBuilder private var controls: some View {
        if game.warning != nil {
            HStack(spacing: 10) {
                Button("このまま指す") { game.acceptWarning() }.buttonStyle(SoftButton())
                Button("考え直す") { game.undo() }.buttonStyle(PrimaryButton())
            }
        } else if game.outcome != nil {
            HStack(spacing: 10) {
                Button("終わる") { dismiss() }.buttonStyle(SoftButton())
                if !game.moves.isEmpty { Button("振り返る") { review = true }.buttonStyle(PrimaryButton()) }
            }
        } else {
            HStack(spacing: 8) {
                Button { game.undo() } label: { Label("待った", systemImage: "arrow.uturn.backward") }.buttonStyle(SoftButton()).disabled(!game.canUndo).opacity(game.canUndo ? 1 : 0.4)
                Button { game.hint() } label: { Label("ヒント", systemImage: "lightbulb.fill") }.buttonStyle(SoftButton()).disabled(!game.board.active)
                Button { confirmResign = true } label: { Label("投了", systemImage: "flag.fill") }.buttonStyle(SoftButton())
                    .confirmationDialog("投了しますか?", isPresented: $confirmResign, titleVisibility: .visible) { Button("投了する", role: .destructive) { game.resign() } }
            }
        }
    }
    private var result: some View {
        VStack(spacing: 6) {
            HStack(spacing: 14) {
                HatoTeacher(mood: game.outcome == .win ? .happy : .normal).frame(width: 60)
                VStack(alignment: .leading, spacing: 3) {
                    Text(game.outcome == .win ? "勝ち!" : (game.outcome == .lose ? "負け" : "引き分け")).font(Theme.title(26)).foregroundStyle(Theme.ink)
                    Text(game.ending).font(.footnote).foregroundStyle(Theme.sub)
                    if let gained { Text("+\(gained)点  現在 \(progress.rank)").font(.subheadline.bold()).foregroundStyle(Theme.good) }
                }
                Spacer(minLength: 0)
            }
            Text(game.comment).font(.callout).foregroundStyle(Theme.ink).frame(maxWidth: .infinity, alignment: .leading)
            if let promoted { Label("\(promoted)になりました!", systemImage: "rosette").font(.headline).foregroundStyle(Theme.accent).frame(maxWidth: .infinity, alignment: .leading) }
            if game.outcome == .win && !game.isSolo {
                Text(game.setup.handicap == .none ? "ヒントか待ったを使ったので、級や段の勝ちには数えません。" : "駒落ちなので、級や段の勝ちには数えません。")
                    .font(.footnote).foregroundStyle(Theme.sub).frame(maxWidth: .infinity, alignment: .leading)
            }
        }.card(14)
    }
}

/// iPadの広い画面で見せる棋譜。新しい手が上に来る。
struct KifuList: View {
    let positions: [Position]
    let moves: [Move]
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("棋譜").font(Theme.title(17)).foregroundStyle(Theme.ink)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 128), alignment: .leading)], alignment: .leading, spacing: 7) {
                ForEach(moves.indices.reversed(), id: \.self) { i in
                    HStack(spacing: 6) {
                        Text("\(i + 1)").foregroundStyle(Theme.sub).frame(minWidth: 24, alignment: .trailing)
                        Text(positions[i].notation(moves[i], previousTo: i > 0 ? moves[i - 1].to : nil)).foregroundStyle(Theme.ink)
                    }
                    .font(.subheadline.monospacedDigit())
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading).card(14)
    }
}

struct EvalBar: View {
    let score: Int
    var body: some View {
        let r = 1 / (1 + exp(-Double(score) / 600))
        HStack(spacing: 8) {
            Text(label).font(.caption.bold()).foregroundStyle(Theme.ink).frame(width: 78, alignment: .leading)
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.line)
                    Capsule().fill(r >= 0.5 ? Theme.good : Theme.accent).frame(width: max(8, g.size.width * r))
                    Rectangle().fill(Theme.ink.opacity(0.5)).frame(width: 1.5).position(x: g.size.width / 2, y: g.size.height / 2)
                }
            }.frame(height: 9)
        }
        .animation(.easeOut(duration: 0.4), value: score)
        .accessibilityElement().accessibilityLabel("形勢 \(label)")
    }
    private var label: String {
        switch score {
        case ..<(-1500): "敗勢"; case ..<(-600): "不利"; case ..<(-200): "やや不利"; case ...200: "互角"
        case ...600: "やや有利"; case ...1500: "有利"; default: "勝勢"
        }
    }
}

struct ReviewView: View {
    struct Point: Identifiable { let ply: Int; let played: String; let better: Move; let text: String; let loss: Int; var id: Int { ply } }
    let setup: GameSetup
    let positions: [Position]
    let moves: [Move]
    @State private var board: BoardModel
    @State private var ply: Int
    @State private var points: [Point] = []
    @State private var done = 0.0
    @State private var finished = false

    init(setup: GameSetup, positions: [Position], moves: [Move]) {
        self.setup = setup; self.positions = positions; self.moves = moves
        _board = State(initialValue: BoardModel(positions.last!, bottom: setup.userSide))
        _ply = State(initialValue: moves.count)
    }

    var body: some View {
        BoardStage(model: board) {
            VStack(spacing: 8) {
                HStack(spacing: 10) {
                    Button { go(ply - 1) } label: { Image(systemName: "chevron.left").frame(width: 44, height: 44) }.disabled(ply == 0).accessibilityLabel("1手戻る")
                    VStack(spacing: 0) {
                        Text(ply == 0 ? "開始局面" : "\(ply)手目 \(positions[ply - 1].notation(moves[ply - 1], previousTo: ply > 1 ? moves[ply - 2].to : nil))").font(.subheadline.bold()).foregroundStyle(Theme.ink)
                        Slider(value: Binding(get: { Double(ply) }, set: { go(Int($0.rounded())) }), in: 0...Double(max(1, moves.count))).accessibilityLabel("手数")
                    }
                    Button { go(ply + 1) } label: { Image(systemName: "chevron.right").frame(width: 44, height: 44) }.disabled(ply >= moves.count).accessibilityLabel("1手進む")
                }
                ScrollView {
                    VStack(spacing: 8) {
                        if !finished { ProgressView(value: done) { Text("はと先生が棋譜を見ています…").font(.footnote) }.card(12) }
                        else if points.isEmpty { TeacherBubble(mood: .happy, text: "大きなミスはありませんでした。素晴らしい一局です!") }
                        else { Text("学びどころ").font(Theme.title(18)).foregroundStyle(Theme.ink).frame(maxWidth: .infinity, alignment: .leading) }
                        ForEach(points) { p in
                            Button { go(p.ply); board.hint = p.better } label: {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text("\(p.ply + 1)手目 \(p.played)").font(.subheadline.bold()).foregroundStyle(Theme.accent)
                                    Text(p.text).font(.footnote).foregroundStyle(Theme.ink)
                                    Text("おすすめは \(positions[p.ply].notation(p.better))").font(.footnote.bold()).foregroundStyle(Theme.good)
                                }
                                .multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading).card(12)
                            }.buttonStyle(.plain)
                        }
                    }
                }
            }
        }
        .navigationTitle("振り返り").navigationBarTitleDisplayMode(.inline).toolbar(.hidden, for: .tabBar)
        .task { await analyze() }
    }
    private func go(_ n: Int) {
        let n = min(max(0, n), moves.count); guard n != ply || board.hint != nil else { return }
        ply = n; board.set(positions[n], last: n > 0 ? moves[n - 1] : nil)
    }
    private func analyze() async {
        guard !finished else { return }
        let brain = Brain(); var found: [Point] = []
        for i in moves.indices {
            if Task.isCancelled { return }
            done = Double(i) / Double(moves.count)
            guard positions[i].side == setup.userSide else { continue }
            let j = await brain.judge(positions[i], moves[i], time: 0.12)
            if j.loss >= 200, let b = j.best {
                let note = positions[i].notation(moves[i], previousTo: i > 0 ? moves[i - 1].to : nil)
                found.append(Point(ply: i, played: note, better: b, text: explain(positions[i + 1], reply: j.reply, score: j.score, after: moves[i]), loss: j.loss))
            }
        }
        points = Array(found.sorted { $0.loss > $1.loss }.prefix(3)).sorted { $0.ply < $1.ply }
        finished = true
    }
}

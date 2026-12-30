import SwiftUI
import ShogiCore

@MainActor @Observable
final class LessonRunner {
    enum Phase { case reading, playing, answered, quiz, finished }
    let lesson: Lesson
    let board: BoardModel
    private(set) var index = -1
    private(set) var phase: Phase = .reading
    private(set) var text = ""
    private(set) var ask: String?
    private(set) var mood: HatoTeacher.Mood = .normal
    private(set) var chosen: Int?
    private(set) var captureMoves = 0
    private(set) var hintLevel = 0
    @ObservationIgnored private var token = 0

    init(_ l: Lesson) {
        lesson = l
        board = BoardModel(Position(), bottom: l.user)
        board.onMove = { [weak self] in self?.handle($0) }
        next()
    }

    var step: LessonStep? { lesson.steps.indices.contains(index) ? lesson.steps[index] : nil }
    var fraction: Double { Double(max(0, index)) / Double(lesson.steps.count) }

    func restart() { index = -1; board.set(Position()); next() }

    func next() {
        index += 1; token += 1
        board.active = false; board.marks = []; board.notice = nil; board.dropsAllowed = true
        ask = nil; chosen = nil; hintLevel = 0; mood = .normal; captureMoves = 0
        guard let s = step else { phase = .finished; mood = .happy; return }
        switch s {
        case let .say(t, marks): text = t; mark(marks); phase = .reading; mergeAsk()
        case let .set(sfen, moves, t, marks):
            if let p = Position(sfen: sfen, moves: moves) { board.set(p) }
            text = t; mark(marks); phase = .reading; mergeAsk()
        case let .opp(u, t):
            text = t; phase = .reading
            let my = token
            Task {
                try? await Task.sleep(for: .milliseconds(450))
                guard my == token, let m = Move(usi: u) else { return }
                board.play(m); mergeAsk()
            }
        case .you: text = ""; beginAsk()
        case .capture: text = ""; beginAsk()
        case .quiz: text = ""; phase = .quiz
        }
    }

    private func mark(_ m: [String]) { board.marks = Set(m.compactMap(Square.init(usi:))) }

    /// 解説のすぐ後が「指す番」なら、続けて指せるようにする
    private func mergeAsk() {
        guard lesson.steps.indices.contains(index + 1), case .you = lesson.steps[index + 1] else { return }
        index += 1; beginAsk()
    }
    private func beginAsk() {
        switch step {
        case let .you(_, a, _, _, _): ask = a
        case let .capture(sfen, a, _):
            ask = a; board.dropsAllowed = false; captureMoves = 0
            if let p = Position(sfen: sfen) { board.set(p) }
        default: return
        }
        phase = .playing; board.active = true
    }

    private func handle(_ m: Move) {
        switch step {
        case let .you(accept, _, _, ok, wrong):
            if accept.contains(m.usi) {
                board.play(m)
                if lesson.solo { board.passTurn() }
                board.active = false; phase = .answered; ask = nil; text = ok; mood = .happy
            } else {
                mood = .worried; Feedback.shared.wrong()
                text = wrong[m.usi] ?? "\(board.position.notation(m)) ですね。ここでは別の手がおすすめです。もう一度考えてみましょう。"
            }
        case let .capture(_, _, best):
            board.play(m); board.passTurn(); captureMoves += 1
            if !Square.all.contains(where: { board.position[$0]?.side == lesson.user.opponent }) {
                board.active = false; phase = .answered; ask = nil; mood = .happy
                text = captureMoves <= best ? "お見事! 最短の\(best)手で取れました。" : "全部取れました! 最短は\(best)手です。余裕があれば、もう一度挑戦してみましょう。"
                Feedback.shared.success()
            } else if board.legal.isEmpty {
                text = "もう動けなくなりました。やり直してみましょう。"; mood = .worried
            }
        default: break
        }
    }
    func retryCapture() { beginAsk(); text = ""; mood = .normal }

    func hint() {
        guard case let .you(accept, _, h, _, _) = step else { return }
        hintLevel += 1; mood = .normal; text = h
        if hintLevel >= 2, let m = accept.first.flatMap(Move.init(usi:)) { board.clearSelection(); board.hint = m }
    }
    func answer(_ i: Int) {
        guard case let .quiz(_, _, a, e) = step, chosen == nil else { return }
        chosen = i; mood = i == a ? .happy : .worried
        text = (i == a ? "正解! " : "残念、正解は「\(quizOptions[a])」です。") + e
        if i == a { Feedback.shared.success() } else { Feedback.shared.wrong() }
    }
    var quizOptions: [String] { if case let .quiz(_, o, _, _) = step { return o }; return [] }
}

struct LessonView: View {
    let lesson: Lesson
    let onNext: (Lesson) -> Void
    @State private var run: LessonRunner
    @State private var gained: Int?
    @Environment(ProgressStore.self) private var progress
    @Environment(\.dismiss) private var dismiss

    init(lesson: Lesson, onNext: @escaping (Lesson) -> Void) { self.lesson = lesson; self.onNext = onNext; _run = State(initialValue: LessonRunner(lesson)) }

    var body: some View {
        VStack(spacing: 0) {
            ProgressView(value: run.fraction).tint(Theme.gold).padding(.horizontal, 16)
            BoardStage(model: run.board) { panel }
        }
        .background(Theme.ground)
        .navigationTitle(lesson.title).navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("最初から", systemImage: "arrow.counterclockwise") { gained = nil; run.restart() }
            }
        }
        .onChange(of: run.phase) { _, p in
            if p == .finished && gained == nil { gained = progress.finish(lesson: lesson); Feedback.shared.success() }
        }
    }

    private var panel: some View {
        VStack(spacing: 10) {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(spacing: 10) {
                        if run.phase == .finished { finished } else {
                            if case let .quiz(q, _, _, _) = run.step { quiz(q) }
                            else { TeacherBubble(mood: run.mood, text: run.text, ask: run.ask) }
                            if let n = run.board.notice { Label(n, systemImage: "exclamationmark.triangle.fill").font(.footnote).foregroundStyle(Theme.accent) }
                        }
                    }
                    .frame(maxWidth: .infinity).id("top")
                }
                .scrollBounceBehavior(.basedOnSize)
                .onChange(of: run.index) { _, _ in proxy.scrollTo("top", anchor: .top) }
            }
            controls
        }
        .padding(.bottom, 6)
    }

    @ViewBuilder private var controls: some View {
        switch run.phase {
        case .reading, .answered: Button("次へ") { run.next() }.buttonStyle(PrimaryButton())
        case .playing:
            if case .capture = run.step { Button("置き直す") { run.retryCapture() }.buttonStyle(SoftButton()) }
            else { Button { run.hint() } label: { Label(run.hintLevel == 0 ? "ヒント" : "答えの場所を見る", systemImage: "lightbulb.fill") }.buttonStyle(SoftButton()) }
        case .quiz: if run.chosen != nil { Button("次へ") { run.next() }.buttonStyle(PrimaryButton()) }
        case .finished:
            HStack(spacing: 10) {
                Button("一覧へ") { dismiss() }.buttonStyle(SoftButton())
                if let n = progress.nextLesson { Button("次のレッスンへ") { onNext(n) }.buttonStyle(PrimaryButton()) }
            }
        }
    }

    private func quiz(_ q: String) -> some View {
        VStack(spacing: 8) {
            Text(q).font(.headline).foregroundStyle(Theme.ink).frame(maxWidth: .infinity, alignment: .leading)
            ForEach(Array(run.quizOptions.enumerated()), id: \.offset) { i, o in
                Button { run.answer(i) } label: {
                    HStack {
                        Text(o).multilineTextAlignment(.leading); Spacer()
                        if run.chosen != nil, case let .quiz(_, _, a, _) = run.step {
                            if i == a { Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.good) }
                            else if i == run.chosen { Image(systemName: "xmark.circle.fill").foregroundStyle(Theme.accent) }
                        }
                    }
                    .padding(.horizontal, 14)
                }
                .buttonStyle(SoftButton()).disabled(run.chosen != nil)
            }
            if !run.text.isEmpty { TeacherBubble(mood: run.mood, text: run.text) }
        }
    }

    private var finished: some View {
        HStack(spacing: 16) {
            HatoTeacher(mood: .happy).frame(width: 74)
            VStack(alignment: .leading, spacing: 5) {
                Text("修了!").font(Theme.title(26)).foregroundStyle(Theme.ink)
                Text("「\(lesson.title)」を覚えました").font(.subheadline).foregroundStyle(Theme.sub)
                if let gained { Text("+\(gained)点  現在 \(progress.rank)").font(.headline).foregroundStyle(Theme.good) }
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity).card()
    }
}

import SwiftUI
import ShogiCore

struct HomeView: View {
    @Binding var tab: Int
    @Environment(ProgressStore.self) private var progress
    @State private var lesson: Lesson?
    @State private var tsume: Tsume?
    @State private var settings = false
    @State private var graduation = false
    @Environment(\.horizontalSizeClass) private var sizeClass

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 22) {
                    hero
                    VStack(spacing: 22) {
                        if progress.standing.graduated {
                            Button { graduation = true } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: "graduationcap.fill").font(.title2).foregroundStyle(Theme.accent)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text("卒業おめでとうございます").font(.headline).foregroundStyle(Theme.ink)
                                        Text("はと先生からの、次の一歩のおすすめ").font(.footnote).foregroundStyle(Theme.sub)
                                    }
                                    Spacer(minLength: 0); Image(systemName: "chevron.right").foregroundStyle(Theme.sub)
                                }.card(14)
                            }.buttonStyle(.plain)
                        }
                        daily
                        ForEach(Curriculum.chapters) { ChapterCard(chapter: $0) { lesson = $0 } }
                    }
                    .padding(.horizontal, 16)
                    .frame(maxWidth: 1040)
                }
                .padding(.bottom, 28)
            }
            .background(Theme.ground)
            .ignoresSafeArea(edges: .top)
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(item: $lesson) { LessonView(lesson: $0) { lesson = $0 }.id($0.id) }
            .navigationDestination(item: $tsume) { TsumeView(first: $0) }
            .sheet(isPresented: $settings) { SettingsView() }
            .sheet(isPresented: $graduation) { GraduationView() }
        }
    }

    private var nextStep: String {
        let s = progress.standing
        guard let n = s.next else { return "これより上はありません。お見事です!" }
        let win = "\(n.level.emoji)\(n.level.name)に" + (n.wins == 1 ? "勝つと" : "あと\(s.winsLeft)勝で") + n.title
        guard let p = s.pointsLeft else { return win }
        return "次の級まで あと\(p)点\n\(win)"
    }

    private var hero: some View {
        ZStack {
            Theme.indigo
            Seigaiha()
            HStack(spacing: 18) {
                HatoTeacher(mood: progress.didToday("lesson") ? .happy : .normal).frame(width: 92)
                VStack(alignment: .leading, spacing: 8) {
                    Text("はと先生の将棋教室").font(.footnote.bold()).foregroundStyle(.white.opacity(0.85))
                    Text(progress.rank).font(Theme.title(38, relativeTo: .largeTitle))
                    GeometryReader { g in
                        ZStack(alignment: .leading) {
                            Capsule().fill(.white.opacity(0.22))
                            Capsule().fill(Theme.gold).frame(width: max(8, g.size.width * progress.standing.progress))
                        }
                    }
                    .frame(height: 8).accessibilityHidden(true)
                    Text(nextStep).fixedSize(horizontal: false, vertical: true)
                        .font(.footnote).foregroundStyle(.white.opacity(0.85))
                    if progress.streak > 0 {
                        Label("\(progress.streak)日連続で稽古中", systemImage: "flame.fill").font(.footnote.bold()).foregroundStyle(Theme.gold)
                    }
                }
            }
            .foregroundStyle(.white)
            .frame(maxWidth: 640)
            .padding(.horizontal, 22).padding(.top, sizeClass == .regular ? 108 : 74).padding(.bottom, 26)
        }
        .overlay(alignment: .topTrailing) {
            Button { settings = true } label: { Image(systemName: "gearshape.fill").font(.title3).foregroundStyle(.white.opacity(0.9)).frame(width: 44, height: 44) }
                .accessibilityLabel("設定").padding(.top, 54).padding(.trailing, 10)
        }
    }

    private var daily: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("今日の稽古").font(Theme.title(22)).foregroundStyle(Theme.ink)
            if let next = progress.nextLesson {
                Button { lesson = next } label: {
                    HStack(spacing: 14) {
                        KomaView(text: next.glyph).frame(height: 58)
                        VStack(alignment: .leading, spacing: 3) {
                            Text("次のレッスン").font(.caption.bold()).foregroundStyle(.white.opacity(0.85))
                            Text(next.title).font(Theme.title(21)).foregroundStyle(.white)
                            Text(next.subtitle).font(.footnote).foregroundStyle(.white.opacity(0.9))
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "play.fill").foregroundStyle(.white).font(.title3)
                    }
                    .padding(16).background(Color(light: 0xBF3B23, dark: 0xB5432C), in: RoundedRectangle(cornerRadius: 18))
                }
                .buttonStyle(.plain).accessibilityIdentifier("nextLesson")
            } else {
                Text("全レッスン修了、おめでとうございます! 対局と詰将棋で腕を磨きましょう。").foregroundStyle(Theme.ink).card()
            }
            HStack(spacing: 12) {
                task("今日の一題", "\(progress.dailyTsume.plies)手詰", "puzzlepiece.fill", done: progress.didToday("tsume")) { tsume = progress.dailyTsume }
                task("腕だめし", "一局指す", "square.grid.3x3.fill", done: progress.didToday("game")) { tab = 2 }
            }
        }
    }
    private func task(_ t: String, _ s: String, _ icon: String, done: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: done ? "checkmark.seal.fill" : icon).font(.title2).foregroundStyle(done ? Theme.good : Theme.accent)
                VStack(alignment: .leading, spacing: 2) {
                    Text(t).font(.subheadline.bold()).foregroundStyle(Theme.ink)
                    Text(done ? "達成!" : s).font(.caption).foregroundStyle(Theme.sub)
                }
                Spacer(minLength: 0)
            }
            .card(14)
        }
        .buttonStyle(.plain)
    }
}

struct ChapterCard: View {
    let chapter: Chapter
    let open: (Lesson) -> Void
    @Environment(ProgressStore.self) private var progress

    var body: some View {
        let done = chapter.lessons.filter { progress.data.lessons.contains($0.id) }.count
        let skipped = progress.data.skipped.contains(chapter.id)
        let tint = Theme.tint(chapter: chapter.id)
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(chapter.title).font(Theme.title(22)).foregroundStyle(Theme.ink)
                    Text(chapter.lead).font(.footnote).foregroundStyle(Theme.sub)
                }
                Spacer()
                Text(skipped ? "とばし中" : "\(done)/\(chapter.lessons.count)").font(.subheadline.bold().monospacedDigit()).foregroundStyle(tint)
                Menu {
                    Button(skipped ? "この章を学ぶ" : "もう知っているので、とばす") { progress.toggleSkip(chapter) }
                } label: { Image(systemName: "ellipsis").frame(width: 34, height: 34).foregroundStyle(Theme.sub) }
                    .accessibilityLabel("\(chapter.title)のメニュー")
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 158), spacing: 10)], spacing: 10) {
                ForEach(chapter.lessons) { l in
                    let ok = progress.data.lessons.contains(l.id)
                    Button { open(l) } label: {
                        HStack(spacing: 10) {
                            Text(l.glyph).font(Theme.title(20)).foregroundStyle(ok ? .white : tint)
                                .frame(width: 40, height: 40)
                                .background(ok ? tint : tint.opacity(0.14), in: RoundedRectangle(cornerRadius: 11))
                            VStack(alignment: .leading, spacing: 2) {
                                Text(l.title).font(.subheadline.bold()).foregroundStyle(Theme.ink).lineLimit(2).minimumScaleFactor(0.85)
                                if ok { Text("修了").font(.caption2.bold()).foregroundStyle(tint) }
                            }
                            Spacer(minLength: 0)
                        }
                        .multilineTextAlignment(.leading)
                        .padding(10).frame(maxWidth: .infinity, minHeight: 62)
                        .background(Theme.card, in: RoundedRectangle(cornerRadius: 14))
                    }
                    .buttonStyle(.plain)
                }
            }
            .opacity(skipped ? 0.5 : 1)
        }
    }
}

extension Lesson: @retroactive Hashable {
    public static func == (a: Lesson, b: Lesson) -> Bool { a.id == b.id }
    public func hash(into h: inout Hasher) { h.combine(id) }
}
extension Tsume: @retroactive Hashable {
    public static func == (a: Tsume, b: Tsume) -> Bool { a.id == b.id }
    public func hash(into h: inout Hasher) { h.combine(id) }
}

struct SettingsView: View {
    @AppStorage("sound") private var sound = true
    @AppStorage("haptic") private var haptic = true
    @Environment(ProgressStore.self) private var progress
    @Environment(\.dismiss) private var dismiss
    @State private var confirm = false
    var body: some View {
        NavigationStack {
            Form {
                Section("対局と稽古") { Toggle("駒音", isOn: $sound); Toggle("振動", isOn: $haptic) }
                Section {
                    Button("学習記録をすべて消す", role: .destructive) { confirm = true }
                } footer: { Text("段級位はアプリ内の目安で、日本将棋連盟などの公式な段級位ではありません。記録はこの端末の中だけに保存されます。") }
            }
            .navigationTitle("設定").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("閉じる") { dismiss() } } }
            .confirmationDialog("修了したレッスンや段級位が消えます。元には戻せません。", isPresented: $confirm, titleVisibility: .visible) {
                Button("消す", role: .destructive) { progress.reset() }
            }
        }
    }
}

struct GlossaryView: View {
    @State private var query = ""
    private var items: [GlossaryItem] {
        query.isEmpty ? Curriculum.glossary : Curriculum.glossary.filter { $0.term.contains(query) || $0.reading.contains(query) || $0.text.contains(query) }
    }
    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 300), spacing: 12, alignment: .top)], spacing: 12) {
                    ForEach(items) { i in
                        VStack(alignment: .leading, spacing: 6) {
                            Text(i.reading).font(.caption).foregroundStyle(Theme.sub)
                            Text(i.term).font(Theme.title(20)).foregroundStyle(Theme.ink)
                            Text(i.text).font(.callout).foregroundStyle(Theme.ink)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading).card()
                    }
                }
                .padding(16).frame(maxWidth: 1040)
                if items.isEmpty { ContentUnavailableView.search(text: query) }
            }
            .frame(maxWidth: .infinity).background(Theme.ground)
            .navigationTitle("将棋の用語").searchable(text: $query, prompt: "用語や読みで探す")
        }
    }
}

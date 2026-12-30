import Foundation
import Observation
import ShogiCore

@MainActor @Observable
final class ProgressStore {
    struct Data: Codable {
        var xp = 0
        var lessons: Set<String> = []
        var skipped: Set<String> = []
        var tsume: Set<String> = []
        var wins: [Int: Int] = [:]
        var games = 0
        var streak = 0
        var lastDay = ""
        var today: Set<String> = []     // その日に済ませた稽古
        // あとから足した項目。前の版の記録も読めるように省略可能にしておく
        var solo: [Int: Int]?           // 平手で、ヒントも待ったも使わずに勝った数
    }
    private(set) var data: Data {
        didSet { if let d = try? JSONEncoder().encode(data) { UserDefaults.standard.set(d, forKey: "progress") } }
    }
    init() {
        data = UserDefaults.standard.data(forKey: "progress").flatMap { try? JSONDecoder().decode(Data.self, from: $0) } ?? Data()
    }

    private static func key(_ d: Date) -> String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: d)
        return "\(c.year!)-\(c.month!)-\(c.day!)"
    }
    private var todayKey: String { Self.key(.now) }
    private var yesterdayKey: String { Self.key(Calendar.current.date(byAdding: .day, value: -1, to: .now)!) }

    var streak: Int { data.lastDay == todayKey || data.lastDay == yesterdayKey ? data.streak : 0 }
    func didToday(_ kind: String) -> Bool { data.lastDay == todayKey && data.today.contains(kind) }

    private func practiced(_ kind: String, xp: Int) {
        var d = data
        if d.lastDay != todayKey {
            d.streak = d.lastDay == yesterdayKey ? d.streak + 1 : 1
            d.lastDay = todayKey; d.today = []
        }
        d.today.insert(kind); d.xp += xp
        data = d
    }

    @discardableResult func finish(lesson: Lesson) -> Int {
        let gain = data.lessons.contains(lesson.id) ? 5 : 30
        data.lessons.insert(lesson.id)
        practiced("lesson", xp: gain); return gain
    }
    @discardableResult func finish(tsume: Tsume) -> Int {
        let gain = data.tsume.contains(tsume.id) ? 2 : (tsume.plies == 1 ? 10 : 20)
        data.tsume.insert(tsume.id)
        practiced("tsume", xp: gain); return gain
    }
    @discardableResult func finishGame(won: Bool, level: Level, solo: Bool) -> Int {
        let gain = won ? 30 + level.order * 10 : 15
        data.games += 1
        if won { data.wins[level.rawValue, default: 0] += 1 }
        if won && solo { data.solo = (data.solo ?? [:]).merging([level.rawValue: 1], uniquingKeysWith: +) }
        practiced("game", xp: gain); return gain
    }
    func toggleSkip(_ c: Chapter) {
        if data.skipped.contains(c.id) { data.skipped.remove(c.id) } else { data.skipped.insert(c.id) }
    }
    func reset() { data = Data() }

    var nextLesson: Lesson? {
        Curriculum.chapters.filter { !data.skipped.contains($0.id) }.flatMap(\.lessons).first { !data.lessons.contains($0.id) }
    }
    var dailyTsume: Tsume {
        let day = Int(Date.now.timeIntervalSince1970 / 86_400)
        let pool = TsumeBook.all.filter { !data.tsume.contains($0.id) }
        // 今日もう解いていれば、解いた問題が入れ替わらないよう全体から選ぶ
        let from = didToday("tsume") || pool.isEmpty ? TsumeBook.all : pool.filter { $0.plies == pool[0].plies }
        return from[day % from.count]
    }

    // MARK: 段級位(アプリ内の目安)
    var standing: Standing {
        Standing(points: data.xp, wins: Dictionary(uniqueKeysWithValues: (data.solo ?? [:]).compactMap { k, v in Level(rawValue: k).map { ($0, v) } }))
    }
    var rank: String { standing.title }
    func soloWins(_ l: Level) -> Int { data.solo?[l.rawValue] ?? 0 }
}

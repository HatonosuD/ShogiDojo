import Foundation

/// アプリ内の段級位。稽古の点数で少しずつ上がり、節目は対戦相手への「自力の勝ち」で決まる。
/// 自力の勝ち = 平手で、ヒントも待ったも使わずに勝った対局。上の相手への勝ちは、下の相手への勝ちも兼ねる。
public struct Standing: Sendable {
    public static let titles = ["十五級", "十四級", "十三級", "十二級", "十一級", "十級", "九級", "八級", "七級", "六級", "五級", "四級", "三級", "二級", "一級", "初段", "二段", "免許皆伝"]
    public static let step = 90

    /// ある相手に決まった回数勝つと、その級・段になる
    public struct Milestone: Sendable {
        public let level: Level, wins: Int, rank: Int
        public var title: String { Standing.titles[rank] }
    }
    public static let milestones = [
        Milestone(level: .first, wins: 1, rank: 5), Milestone(level: .rabbit, wins: 1, rank: 8), Milestone(level: .easy, wins: 1, rank: 12),
        Milestone(level: .normal, wins: 3, rank: 15), Milestone(level: .hard, wins: 3, rank: 16), Milestone(level: .master, wins: 3, rank: 17),
    ]
    public static func milestone(for l: Level) -> Milestone { milestones.first { $0.level == l }! }

    public let rank: Int
    /// 次に越える節目と、残りの勝ち数
    public let next: Milestone?
    public let winsLeft: Int
    /// 点数だけで上がれる次の級までの点数。節目の手前で止まっているときは nil
    public let pointsLeft: Int?
    public let progress: Double

    public var title: String { Self.titles[rank] }
    /// きつねに3勝(初段)で卒業
    public var graduated: Bool { rank >= 15 }

    public init(points: Int, wins: [Level: Int]) {
        func count(_ l: Level) -> Int { wins.reduce(0) { $0 + ($1.key.order >= l.order ? $1.value : 0) } }
        let passed = Self.milestones.last { count($0.level) >= $0.wins }
        let next = Self.milestones.first { $0.rank > passed?.rank ?? -1 }
        let floor = passed?.rank ?? 0, cap = (next?.rank ?? floor + 1) - 1
        rank = max(floor, min(points / Self.step, cap))
        self.next = next
        let left = next.map { max(0, $0.wins - count($0.level)) } ?? 0
        winsLeft = left
        if rank < cap {
            let goal = (rank + 1) * Self.step
            pointsLeft = goal - points
            // 勝って飛び級した直後は、点数が級の下限に届いていないことがある
            progress = points >= rank * Self.step ? Double(points % Self.step) / Double(Self.step) : 0
        } else {
            pointsLeft = nil
            progress = next.map { Double($0.wins - left) / Double($0.wins) } ?? 1
        }
    }
}

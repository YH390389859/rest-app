import Foundation

/// 休息提示语的候选池。
///
/// 与 Windows 版 `windows/src/Rest.Core/BreakPrompts.cs` **一字不差**，
/// 两个平台说的是同一套话。改这里的时候，另一边也要改，否则同一款应用在
/// 两台机器上会给不同的建议。
///
/// 选材的三条硬约束：不离开工位、不要器械也不要地面、一条只写一个动作。
enum BreakPrompts {
    /// 小憩：二十秒上下，坐着就能做，重点在眼睛和肩颈。
    static let micro: [String] = [
        "抬头看向远处 20 秒，眨眨眼睛，松开肩膀",
        "把视线挪到窗外，让睫状肌松一松",
        "闭眼数二十下，顺便把肩膀沉下去",
        "看看六米外的东西，直到它慢慢变清楚",
        "眨眼，慢一点，再慢一点",
        "坐直，收回下巴，深呼吸三次",
        "手掌搓热盖住眼睛，等它凉下来",
        "视线离开屏幕，跟着窗外的云走一会儿",
        "收回下巴十次，每次停一秒再回正",
        "头慢慢倒向一边，拉住十秒，再换另一边",
        "肩膀向前画五圈，再向后画五圈",
        "双手抱头，含胸弓背，撑住十秒",
        "吸气把胸口撑开，呼气收拢，来十次",
        "坐着踮脚尖二十次，让小腿把血泵上去",
    ]

    /// 长休息：几分钟，值得站起来，重点在起身、走动、离开屏幕。
    static let long: [String] = [
        "起来走两步，活动肩颈，让眼睛看看远处",
        "去接杯水，路上别掏手机",
        "站起来，双手向上伸，停五秒再放下",
        "走到窗边，看最远的那栋楼",
        "转转脖子，左右各三次，慢一点",
        "靠墙站一会儿，让腰歇下来",
        "去趟洗手间，顺便洗把脸",
        "原地踏步一分钟，把血流带起来",
        "找面墙做靠墙天使，手肘贴墙慢慢上滑，十次",
        "双手扶住门框，身体前倾拉开胸口，每侧三十秒",
        "双臂摆成 Y、T、W、L，每个姿势停两秒",
        "腹式呼吸两分钟：吸气鼓肚子，呼气收回去",
        "弓步压一压髋，每侧三十秒，别塌腰",
        "站直做提踵十次，每次在最高点停两秒",
    ]

    static func pool(for kind: BreakKind) -> [String] {
        kind == .long ? long : micro
    }
}

/// 从候选池里挑一条，并回避同类型上一次用过的那条。
///
/// 只回避「同一类型的上一条」：小憩和长休息各自记账，否则长休息换过一次之后，
/// 下一次小憩又会退回到同一句。
///
/// 只在主线程用（协调器在 handleBreakStart 里取），所以不加锁。
final class PromptRotator {
    private var lastMicro: String?
    private var lastLong: String?

    func next(for kind: BreakKind) -> String {
        let pool = BreakPrompts.pool(for: kind)
        guard let first = pool.first else { return kind.caption }
        guard pool.count > 1 else { return first }

        let previous = kind == .long ? lastLong : lastMicro

        // 直接在「除上一条之外」的集合里挑，省掉可能反复抽到同一条的循环
        let candidates = pool.filter { $0 != previous }
        let picked = candidates.randomElement() ?? first

        if kind == .long { lastLong = picked } else { lastMicro = picked }
        return picked
    }
}

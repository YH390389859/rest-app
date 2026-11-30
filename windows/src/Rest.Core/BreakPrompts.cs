namespace Rest.Core;

/// <summary>
/// 休息提示语的候选池。
///
/// <see cref="BreakKindText.Caption"/> 里的那两句是「第一条」，留着当默认值；
/// 这里在每个类型后面各挂一组同义提示，每次休息随机取一条，免得每天看到同一句话。
/// 文案都是动作指令而不是鼓励话术：休息时用户不会细读，能照做才有意义。
///
/// 选材的三条硬约束：
/// 一是**不离开工位**——小憩只有二十秒，起身就来不及，所以只收坐姿能完成的颈、肩、背、呼吸、踝泵；
/// 二是**不要器械、不要地面**——办公室场景里，需要垫子、泡沫轴或者躺下的动作（臀桥、死虫子、
///   婴儿式、仰卧抱膝）一律不收，收进来等于给用户一个做不到的指令；
/// 三是**一条只写一个动作**，因为这里是每次随机取一句的池子，不是一套动作清单。
/// </summary>
public static class BreakPrompts
{
    /// <summary>小憩：二十秒上下，坐着就能做，重点在眼睛和肩颈。</summary>
    public static readonly IReadOnlyList<string> Micro = new[]
    {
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
    };

    /// <summary>长休息：几分钟，值得站起来，重点在起身、走动、离开屏幕。</summary>
    public static readonly IReadOnlyList<string> Long = new[]
    {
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
    };

    public static IReadOnlyList<string> For(BreakKind kind)
        => kind == BreakKind.Long ? Long : Micro;
}

/// <summary>
/// 从候选池里挑一条，并回避上一次用过的那条。
///
/// 只回避「同一类型的上一条」：小憩和长休息各自记账，否则长休息换过一次之后，
/// 下一次小憩又会退回到同一句。
/// </summary>
public sealed class PromptRotator
{
    private readonly Random _random;
    private readonly Dictionary<BreakKind, string> _last = new();

    public PromptRotator(Random? random = null) => _random = random ?? new Random();

    public string Next(BreakKind kind)
    {
        var pool = BreakPrompts.For(kind);
        if (pool.Count == 0) return kind.Caption();
        if (pool.Count == 1) return pool[0];

        _last.TryGetValue(kind, out var previous);

        // 池子大于 1 时必然能在有限次内抽到不同的那条
        string picked;
        do
        {
            picked = pool[_random.Next(pool.Count)];
        }
        while (picked == previous);

        _last[kind] = picked;
        return picked;
    }
}

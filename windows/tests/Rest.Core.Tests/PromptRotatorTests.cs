using Rest.Core;
using Xunit;

namespace Rest.Core.Tests;

/// <summary>
/// 提示语轮换的契约：同一类型不连续出现同一句，两个类型各记各的账。
/// </summary>
public sealed class PromptRotatorTests
{
    [Fact]
    public void 连续两次不会给出同一句()
    {
        var rotator = new PromptRotator(new Random(20261130));

        var previous = rotator.Next(BreakKind.Micro);
        for (var i = 0; i < 200; i++)
        {
            var next = rotator.Next(BreakKind.Micro);
            Assert.NotEqual(previous, next);
            previous = next;
        }
    }

    [Fact]
    public void 两种类型的账目互不干扰()
    {
        var rotator = new PromptRotator(new Random(7));

        var micro = rotator.Next(BreakKind.Micro);
        var longBreak = rotator.Next(BreakKind.Long);

        // 长休息插在中间，不应该吃掉小憩的「上一条」
        Assert.Contains(micro, BreakPrompts.Micro);
        Assert.Contains(longBreak, BreakPrompts.Long);
        Assert.NotEqual(micro, rotator.Next(BreakKind.Micro));
    }

    [Fact]
    public void 取出来的都是本类型的文案()
    {
        var rotator = new PromptRotator(new Random(42));

        for (var i = 0; i < 100; i++)
        {
            Assert.Contains(rotator.Next(BreakKind.Micro), BreakPrompts.Micro);
            Assert.Contains(rotator.Next(BreakKind.Long), BreakPrompts.Long);
        }
    }

    [Fact]
    public void 池子里第一条就是原来的固定文案()
    {
        // 默认那句必须留在池子里：换回旧行为、以及离屏渲染都依赖它
        Assert.Equal(BreakKind.Micro.Caption(), BreakPrompts.Micro[0]);
        Assert.Equal(BreakKind.Long.Caption(), BreakPrompts.Long[0]);
    }

    [Fact]
    public void 文案不为空且不重复()
    {
        foreach (var (kind, pool) in new[]
                 {
                     (BreakKind.Micro, BreakPrompts.Micro),
                     (BreakKind.Long, BreakPrompts.Long),
                 })
        {
            Assert.True(pool.Count >= 5, $"{kind} 的候选太少，轮换会很快重复");
            Assert.Equal(pool.Count, pool.Distinct().Count());
            Assert.All(pool, text => Assert.False(string.IsNullOrWhiteSpace(text)));
        }
    }

    [Fact]
    public void 每条都是一句话放得下两行()
    {
        // 遮罩上的文案区 MaxWidth 460、字号 15，四十个字以内才不会溢成三行以上。
        // 这条守的是「别把整套动作清单塞进一句提示」。
        foreach (var (kind, pool) in new[]
                 {
                     (BreakKind.Micro, BreakPrompts.Micro),
                     (BreakKind.Long, BreakPrompts.Long),
                 })
        {
            foreach (var text in pool)
            {
                Assert.True(text.Length <= 40, $"{kind} 的这条太长（{text.Length} 字）：{text}");
            }
        }
    }
}

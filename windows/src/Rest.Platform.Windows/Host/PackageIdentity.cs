using Windows.ApplicationModel;

namespace Rest.Platform.Windows.Host;

/// <summary>
/// 当前进程是否运行在 MSIX 包身份里。很多能力（开机自启、写入路径、
/// 卸载方式）在「打包」和「未打包」两种情况下走完全不同的机制，
/// 判断错一次就是静默失效，所以集中在这里做一次。
/// </summary>
public static class PackageIdentity
{
    // Package.Current 在未打包进程里会抛异常（元素未找到），
    // 所以用 Lazy 求值一次就够了，避免每个调用点都写 try/catch。
    private static readonly Lazy<bool> Packaged = new(() =>
    {
        try
        {
            return !string.IsNullOrEmpty(Package.Current.Id.Name);
        }
        catch
        {
            return false;
        }
    });

    public static bool IsPackaged => Packaged.Value;

    /// <summary>包族的显示名，只用于日志排查。</summary>
    public static string Describe()
    {
        if (!IsPackaged) return "unpackaged";
        try
        {
            return $"{Package.Current.Id.Name} {Package.Current.Id.Version}";
        }
        catch
        {
            return "packaged";
        }
    }
}

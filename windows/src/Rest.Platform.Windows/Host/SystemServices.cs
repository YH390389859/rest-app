using System.Diagnostics;
using System.Runtime.InteropServices;
using Microsoft.Win32;
using Windows.ApplicationModel;

namespace Rest.Platform.Windows.Host;

/// <summary>
/// 距离最后一次键盘 / 鼠标输入的时长。
/// 对应 macOS 的 <c>CGEventSource.secondsSinceLastEventType</c>，同样是公开 API、不需要权限。
/// </summary>
public static class IdleMonitor
{
    [StructLayout(LayoutKind.Sequential)]
    private struct LASTINPUTINFO
    {
        public uint cbSize;
        public uint dwTime;
    }

    [DllImport("user32.dll")]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static extern bool GetLastInputInfo(ref LASTINPUTINFO plii);

    public static TimeSpan SinceLastInput()
    {
        var info = new LASTINPUTINFO { cbSize = (uint)Marshal.SizeOf<LASTINPUTINFO>() };
        if (!GetLastInputInfo(ref info)) return TimeSpan.Zero;

        // dwTime 是系统启动以来的毫秒数（32 位，约 49 天回绕），
        // 用 Environment.TickCount 的差值才不会被回绕坑到
        var elapsed = Environment.TickCount - (int)info.dwTime;
        if (elapsed < 0) elapsed = 0;
        return TimeSpan.FromMilliseconds(elapsed);
    }
}

/// <summary>
/// 开机自启。两种身份两套机制，判断错一次就是静默失效：
///   * 未打包（GitHub 便携包 / Inno 安装）→ HKCU\...\Run，不需要管理员权限
///   * 打包（MSIX / 应用商店）→ <c>StartupTask</c> 声明式启动任务。
///     打包进程写 Run 键会被重定向进包容器，重启后不会执行，所以不能沿用注册表。
/// </summary>
public static class AutostartService
{
    private const string RunKey = @"Software\Microsoft\Windows\CurrentVersion\Run";
    private const string ValueName = "Rest";

    /// <summary>必须与 AppxManifest.xml 里 uap5:StartupTask 的 TaskId 一致。</summary>
    public const string StartupTaskId = "RestStartup";

    public static async Task<bool> IsEnabledAsync()
    {
        if (!PackageIdentity.IsPackaged) return RegistryIsEnabled();

        try
        {
            var task = await StartupTask.GetAsync(StartupTaskId);
            return IsOn(task.State);
        }
        catch (Exception ex)
        {
            Debug.WriteLine($"Rest: 读取启动任务失败 {ex.Message}");
            return false;
        }
    }

    /// <summary>返回值表示最终是否生效（注册表可能被组策略拦掉，任务可能被用户禁掉）。</summary>
    public static async Task<bool> SetEnabledAsync(bool enabled)
    {
        if (!PackageIdentity.IsPackaged) return RegistrySetEnabled(enabled);

        try
        {
            var task = await StartupTask.GetAsync(StartupTaskId);

            if (!enabled)
            {
                task.Disable();
                return true;
            }

            if (IsOn(task.State)) return true;

            // 用户曾在「任务管理器 → 启动」里手动禁用过，系统不允许程序自己改回来，
            // RequestEnableAsync 会原样返回 DisabledByUser，只能让用户去设置里开。
            var result = await task.RequestEnableAsync();
            if (!IsOn(result))
            {
                Debug.WriteLine($"Rest: 启动任务未能启用，状态 {result}");
            }
            return IsOn(result);
        }
        catch (Exception ex)
        {
            Debug.WriteLine($"Rest: 设置开机自启失败 {ex.Message}");
            return false;
        }
    }

    private static bool IsOn(StartupTaskState state)
        => state is StartupTaskState.Enabled or StartupTaskState.EnabledByPolicy;

    private static bool RegistryIsEnabled()
    {
        try
        {
            using var key = Registry.CurrentUser.OpenSubKey(RunKey, writable: false);
            return key?.GetValue(ValueName) is string value && value.Length > 0;
        }
        catch
        {
            return false;
        }
    }

    private static bool RegistrySetEnabled(bool enabled)
    {
        try
        {
            using var key = Registry.CurrentUser.CreateSubKey(RunKey, writable: true);
            if (key is null) return false;

            if (enabled)
            {
                var exe = Environment.ProcessPath;
                if (string.IsNullOrEmpty(exe)) return false;
                key.SetValue(ValueName, $"\"{exe}\"");
            }
            else
            {
                key.DeleteValue(ValueName, throwOnMissingValue: false);
            }
            return true;
        }
        catch (Exception ex)
        {
            Debug.WriteLine($"Rest: 设置开机自启失败 {ex.Message}");
            return false;
        }
    }
}

/// <summary>提示音。macOS 用 NSSound 的系统音，这边直接播 Windows 自带的 wav。</summary>
public static class SoundFx
{
    private const uint SndAsync = 0x0001;
    private const uint SndFilename = 0x00020000;
    private const uint SndNoDefault = 0x0002;

    [DllImport("winmm.dll", CharSet = CharSet.Unicode)]
    private static extern bool PlaySound(string? sound, IntPtr module, uint flags);

    private static string MediaPath(string file)
        => Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.Windows), "Media", file);

    public static void PlayBreakStart() => Play("Windows Notify Calendar.wav", "Windows Ding.wav");

    public static void PlayBreakEnd() => Play("Windows Notify Messaging.wav", "Windows Ding.wav");

    private static void Play(string preferred, string fallback)
    {
        var path = MediaPath(preferred);
        if (!File.Exists(path)) path = MediaPath(fallback);
        if (!File.Exists(path)) return;

        // 异步播放，避免卡住 UI 线程
        PlaySound(path, IntPtr.Zero, SndAsync | SndFilename | SndNoDefault);
    }
}

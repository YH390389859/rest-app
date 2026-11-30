using System.Runtime.InteropServices;
using System.Windows;
using System.Windows.Input;
using System.Windows.Interop;
using System.Windows.Media;
using System.Windows.Threading;

namespace Rest.App.Views;

/// <summary>
/// 一块屏幕上的遮罩窗口。
///
/// 和 macOS 版的差异：那边窗口必须能成为 key window 才能拿到键盘事件，所以用了
/// <c>canBecomeKey</c> + 全局 NSEvent 监听两个通道；Windows 这边窗口本身就是普通的
/// 顶层窗口，键盘事件天然能收到，只需要保证它盖在最上层、不进 Alt+Tab、不被当作普通窗口。
/// </summary>
public sealed class OverlayWindow : Window
{
    private const int GwlExStyle = -20;
    private const int WsExToolWindow = 0x00000080;
    private const int WsExNoActivate = 0x08000000;

    private const uint SwpNoActivate = 0x0010;
    private const uint SwpShowWindow = 0x0040;

    private const int WmDpiChanged = 0x02E0;

    private static readonly IntPtr HwndTopmost = new(-1);

    [DllImport("user32.dll", SetLastError = true)]
    private static extern int GetWindowLong(IntPtr hWnd, int nIndex);

    [DllImport("user32.dll", SetLastError = true)]
    private static extern int SetWindowLong(IntPtr hWnd, int nIndex, int dwNewLong);

    [DllImport("user32.dll", SetLastError = true)]
    private static extern bool SetWindowPos(IntPtr hWnd, IntPtr hWndInsertAfter,
        int x, int y, int cx, int cy, uint flags);

    public BreakView View { get; }

    public OverlayWindow(BreakViewModel viewModel)
    {
        View = new BreakView { DataContext = viewModel };

        WindowStyle = WindowStyle.None;
        ResizeMode = ResizeMode.NoResize;
        ShowInTaskbar = false;
        Topmost = true;
        AllowsTransparency = false;      // 遮罩本来就是不透明的，走普通窗口性能好得多
        Background = System.Windows.Media.Brushes.Black;
        WindowStartupLocation = WindowStartupLocation.Manual;
        Content = View;
        Cursor = Cursors.Arrow;
        Focusable = true;

        KeyDown += (_, e) =>
        {
            View.HandleKey(e.Key);
            e.Handled = true;
        };

        // 遮罩期间禁止最小化 / 关闭（不拦的话 Alt+F4 能把它干掉）
        Closing += (_, e) =>
        {
            if (!_allowClose) e.Cancel = true;
        };
        StateChanged += (_, _) =>
        {
            if (WindowState == WindowState.Minimized) WindowState = WindowState.Normal;
        };
    }

    private bool _allowClose;

    /// <summary>这块窗口该盖住的物理像素矩形。DPI 变化后要按它盖回去。</summary>
    private System.Drawing.Rectangle _targetBounds;

    private HwndSource? _source;

    /// <summary>按屏幕的物理像素铺满。用 SetWindowPos 而不是 Left/Top/Width/Height，
    /// 免去多屏不同缩放下的 DIP 换算。</summary>
    public void CoverScreen(System.Drawing.Rectangle bounds, bool activate)
    {
        _targetBounds = bounds;

        var handle = new WindowInteropHelper(this).Handle;
        if (handle == IntPtr.Zero)
        {
            // 还没建句柄，先显示再挪
            Show();
            handle = new WindowInteropHelper(this).Handle;
        }

        var exStyle = GetWindowLong(handle, GwlExStyle);
        exStyle |= WsExToolWindow;
        if (!activate) exStyle |= WsExNoActivate;
        SetWindowLong(handle, GwlExStyle, exStyle);

        HookDpiChanges(handle);
        ApplyBounds(handle, show: true);

        // 摆好之后再把 DIP 尺寸记账成真实值：Show 之前随手给的占位尺寸如果留在
        // Width/Height 里，之后任何一次重新布局都会把窗口缩回去。放到 Loaded 优先级，
        // 是为了等 SetWindowPos 引发的 DPI 切换先落定，否则读到的是上一块屏的缩放。
        Dispatcher.BeginInvoke(DispatcherPriority.Loaded, new Action(SyncDipSize));
    }

    /// <summary>
    /// 盯住 DPI 变化。
    ///
    /// 只调用一次 SetWindowPos 是不够的：窗口落到缩放比例不同的屏上时，系统会发
    /// WM_DPICHANGED，WPF 收到后按它自己的 DIP 账本重新摆放窗口，把这里按物理像素
    /// 设好的尺寸盖掉。结果是那块屏上窗口比屏幕小一圈，四周露出底下的桌面。
    ///
    /// 同一件事走两个通道，因为 WPF 内部很可能把 WM_DPICHANGED 标记成 already handled，
    /// 自建的 hook 就收不到；<c>HwndSource.DpiChanged</c> 是公开事件，一定会触发。
    /// 重复调用 ApplyBounds 是幂等的，不会互相干扰。
    /// </summary>
    private void HookDpiChanges(IntPtr handle)
    {
        if (_source is not null || handle == IntPtr.Zero) return;

        _source = HwndSource.FromHwnd(handle);
        if (_source is null) return;

        _source.AddHook(WndProc);
        _source.DpiChanged += OnSourceDpiChanged;
    }

    private void OnSourceDpiChanged(object sender, HwndDpiChangedEventArgs e) => ReapplyAfterDpiChange();

    private IntPtr WndProc(IntPtr hwnd, int msg, IntPtr wParam, IntPtr lParam, ref bool handled)
    {
        if (msg == WmDpiChanged) ReapplyAfterDpiChange();
        return IntPtr.Zero;
    }

    private void ReapplyAfterDpiChange()
    {
        if (_allowClose) return;

        // Send 是最高优先级：排在当前这条消息处理完之后立即执行，不会拖到下一帧。
        // 必须晚于 WPF 自己的调整，否则盖回去之后又被它改回来。
        Dispatcher.BeginInvoke(DispatcherPriority.Send, new Action(() =>
        {
            if (_allowClose) return;

            var handle = new WindowInteropHelper(this).Handle;
            ApplyBounds(handle, show: IsVisible);
            SyncDipSize();
        }));
    }

    private void ApplyBounds(IntPtr handle, bool show)
    {
        if (handle == IntPtr.Zero) return;
        if (_targetBounds.Width <= 0 || _targetBounds.Height <= 0) return;

        var flags = SwpNoActivate | (show ? SwpShowWindow : 0u);
        SetWindowPos(handle, HwndTopmost, _targetBounds.X, _targetBounds.Y,
            _targetBounds.Width, _targetBounds.Height, flags);
    }

    /// <summary>
    /// 把 WPF 的 DIP 尺寸对齐到实际物理矩形。
    ///
    /// WPF 下次再遇到 DPI 变化时，是按 Width/Height（DIP）重新算物理尺寸的。如果账本里
    /// 还是构造时随手设的占位值，算出来的窗口就又不对了。每块屏的 DPI 稳定后同步一次，
    /// 后续变化就自带正确结果，这个纠正逻辑只需要兜底。
    /// </summary>
    private void SyncDipSize()
    {
        var dpi = VisualTreeHelper.GetDpi(this);
        if (dpi.DpiScaleX <= 0 || dpi.DpiScaleY <= 0) return;

        var width = _targetBounds.Width / dpi.DpiScaleX;
        var height = _targetBounds.Height / dpi.DpiScaleY;

        if (Math.Abs(Width - width) > 0.5) Width = width;
        if (Math.Abs(Height - height) > 0.5) Height = height;
    }

    protected override void OnClosed(EventArgs e)
    {
        if (_source is not null)
        {
            _source.RemoveHook(WndProc);
            _source.DpiChanged -= OnSourceDpiChanged;
            _source = null;
        }

        base.OnClosed(e);
    }

    public void CloseForcibly()
    {
        _allowClose = true;
        try { Close(); } catch { /* 已经关了 */ }
    }
}

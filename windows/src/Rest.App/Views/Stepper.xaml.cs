using System.Text;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;

namespace Rest.App.Views;

/// <summary>
/// 数值步进器。macOS 版用 SwiftUI 的 <c>Stepper</c>，WPF 没有对应控件，
/// 这里用「− 数值 +」三个元素拼一个，同时把数值和文案分开（文案支持后缀单位）。
///
/// 数值框可以直接输入：只靠加减按钮时，把 20 秒改成 300 秒要按 56 次。
/// 输入规则和常见的数值输入框一致 —— 回车 / 失焦提交，Esc 还原，上下箭头按步长加减。
/// </summary>
public partial class Stepper : UserControl
{
    public static readonly DependencyProperty ValueProperty = DependencyProperty.Register(
        nameof(Value), typeof(double), typeof(Stepper),
        new FrameworkPropertyMetadata(0.0,
            FrameworkPropertyMetadataOptions.BindsTwoWayByDefault, OnValueChanged));

    public static readonly DependencyProperty MinimumProperty = DependencyProperty.Register(
        nameof(Minimum), typeof(double), typeof(Stepper), new PropertyMetadata(0.0, OnValueChanged));

    public static readonly DependencyProperty MaximumProperty = DependencyProperty.Register(
        nameof(Maximum), typeof(double), typeof(Stepper), new PropertyMetadata(100.0, OnValueChanged));

    public static readonly DependencyProperty StepProperty = DependencyProperty.Register(
        nameof(Step), typeof(double), typeof(Stepper), new PropertyMetadata(1.0));

    public static readonly DependencyProperty SuffixProperty = DependencyProperty.Register(
        nameof(Suffix), typeof(string), typeof(Stepper), new PropertyMetadata(string.Empty, OnValueChanged));

    /// <summary>回写文本期间置位，避免失焦再次触发提交把自己绕进去。</summary>
    private bool _syncing;

    public Stepper()
    {
        InitializeComponent();
        UpdateDisplay();
    }

    public double Value
    {
        get => (double)GetValue(ValueProperty);
        set => SetValue(ValueProperty, value);
    }

    public double Minimum
    {
        get => (double)GetValue(MinimumProperty);
        set => SetValue(MinimumProperty, value);
    }

    public double Maximum
    {
        get => (double)GetValue(MaximumProperty);
        set => SetValue(MaximumProperty, value);
    }

    public double Step
    {
        get => (double)GetValue(StepProperty);
        set => SetValue(StepProperty, value);
    }

    public string Suffix
    {
        get => (string)GetValue(SuffixProperty);
        set => SetValue(SuffixProperty, value);
    }

    private static void OnValueChanged(DependencyObject d, DependencyPropertyChangedEventArgs e)
        => ((Stepper)d).UpdateDisplay();

    private void UpdateDisplay()
    {
        if (ValueBox is null) return;

        _syncing = true;
        try
        {
            ValueBox.Text = FormatNumber(Value);

            if (SuffixText is not null)
            {
                SuffixText.Text = Suffix ?? string.Empty;
                SuffixText.Visibility = string.IsNullOrEmpty(Suffix)
                    ? Visibility.Collapsed
                    : Visibility.Visible;
            }
        }
        finally
        {
            _syncing = false;
        }
    }

    private static string FormatNumber(double value)
    {
        var rounded = Rest.Core.RestSettings.Round(value);
        return Math.Abs(rounded - Math.Round(rounded)) < 0.001
            ? ((int)Math.Round(rounded)).ToString()
            : rounded.ToString("0.#");
    }

    private void OnMinusClick(object sender, RoutedEventArgs e) => Apply(-Step);

    private void OnPlusClick(object sender, RoutedEventArgs e) => Apply(Step);

    private void Apply(double delta)
    {
        var next = Math.Clamp(Value + delta, Minimum, Maximum);
        if (Math.Abs(next - Value) < 0.0001) return;
        Value = next;
    }

    // MARK: 直接输入

    private void OnValueGotFocus(object sender, KeyboardFocusChangedEventArgs e)
    {
        // 点进来就全选，省得先按几次退格
        ValueBox.SelectAll();
    }

    private void OnValueKeyDown(object sender, KeyEventArgs e)
    {
        switch (e.Key)
        {
            case Key.Enter:
                CommitInput();
                ValueBox.SelectAll();
                e.Handled = true;
                break;

            case Key.Escape:
                UpdateDisplay();
                e.Handled = true;
                break;

            case Key.Up:
                Apply(Step);
                ValueBox.SelectAll();
                e.Handled = true;
                break;

            case Key.Down:
                Apply(-Step);
                ValueBox.SelectAll();
                e.Handled = true;
                break;
        }
    }

    private void OnValueLostFocus(object sender, RoutedEventArgs e) => CommitInput();

    /// <summary>解析输入并写回。解析不出来就原样还原，不留一个空框或者半截数字。</summary>
    private void CommitInput()
    {
        if (_syncing || ValueBox is null) return;

        if (ParseNumber(ValueBox.Text) is { } number)
        {
            var clamped = Math.Clamp(Rest.Core.RestSettings.Round(number), Minimum, Maximum);
            if (Math.Abs(clamped - Value) > 0.0001) Value = clamped;
        }

        UpdateDisplay();
    }

    /// <summary>
    /// 从输入里抠出数字。容忍「10」「10 分钟」「10分钟」这几种写法，也容忍中文输入法
    /// 打出的全角数字 —— 用户想输 300 结果打成了「３００」时不该被判成非法输入。
    /// </summary>
    private static double? ParseNumber(string? text)
    {
        if (string.IsNullOrWhiteSpace(text)) return null;

        var builder = new StringBuilder();
        foreach (var ch in text)
        {
            if (char.IsDigit(ch))
            {
                var digit = (int)char.GetNumericValue(ch);
                if (digit is >= 0 and <= 9) builder.Append((char)('0' + digit));
            }
            else if (ch is '.' or '．')
            {
                builder.Append('.');
            }
            else if (ch == '-' && builder.Length == 0)
            {
                builder.Append('-');
            }
        }

        return builder.Length > 0 && double.TryParse(builder.ToString(), out var value)
            ? value
            : null;
    }
}

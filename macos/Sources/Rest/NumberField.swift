import AppKit
import SwiftUI

/// 数值输入：可以直接打字，也可以点右边的步进箭头。
///
/// macOS 原生 `Stepper` 只能点 +/−，把「小憩 20 秒」改成 300 秒得按 56 下。
/// 这里保留系统那套上下箭头（外观和别处一致），把它的标签换成一个 `TextField`：
/// 输入规则和 Windows 版的数值框逐条对齐 —— 回车 / 失焦提交、Esc 还原、
/// ↑↓ 按步长加减，越界夹紧，并且容忍「10 分钟」「１０」这类写法。
struct NumberField: View {
    @Binding var value: Double
    let range: ClosedRange<Double>
    var step: Double = 1
    var unit: String = ""
    /// 数值后面跟的说明，例如「（约每 30 分钟）」
    var note: String?

    /// 输入框里的草稿。没在编辑时永远等于 `value` 的格式化结果。
    @State private var text: String
    @FocusState private var focused: Bool

    init(value: Binding<Double>, range: ClosedRange<Double>,
         step: Double = 1, unit: String = "", note: String? = nil) {
        self._value = value
        self.range = range
        self.step = step
        self.unit = unit
        self.note = note
        // 首帧就带上数值，避免先闪一下空框再被 onAppear 填上
        self._text = State(initialValue: Self.format(value.wrappedValue))
    }

    var body: some View {
        HStack(spacing: 6) {
            TextField("", text: $text)
                .focused($focused)
                .textFieldStyle(.roundedBorder)
                .multilineTextAlignment(.trailing)
                .frame(width: 58)
                .onSubmit { commit() }
                .onExitCommand { restore() }
                // 上下箭头在单行输入框里没什么用，拿来做步进
                .onKeyPress(keys: [.upArrow, .downArrow]) { press in
                    apply(press.key == .upArrow ? step : -step)
                    return .handled
                }
                .onChange(of: focused) { _, isFocused in
                    if isFocused {
                        // 点进来就全选，省得先按几次退格（和 Windows 版一致）。
                        // 焦点刚落过去时 first responder 可能还没切完，推迟一拍再发。
                        DispatchQueue.main.async {
                            MainActor.assumeIsolated {
                                // sendAction 返回 Bool，这里只是发个动作，返回值丢掉
                                _ = NSApp.sendAction(#selector(NSText.selectAll(_:)), to: nil, from: nil)
                            }
                        }
                    } else {
                        commit()
                    }
                }

            if !unit.isEmpty {
                Text(unit).foregroundStyle(.secondary)
            }

            // 箭头仍是系统控件，和设置里其它步进器观感一致
            Stepper("", onIncrement: { apply(step) }, onDecrement: { apply(-step) })
                .labelsHidden()

            if let note {
                Text(note)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .onAppear { restore() }
        // 数值被别处改动（例如恢复默认）时同步草稿；正在编辑时不覆盖用户输入
        .onChange(of: value) { _, _ in
            if !focused { restore() }
        }
    }

    // MARK: 提交 / 步进

    private func apply(_ delta: Double) {
        let next = min(max(value + delta, range.lowerBound), range.upperBound)
        guard abs(next - value) > 0.0001 else { return }
        value = next
        restore()
    }

    /// 解析输入并写回。解析不出来就原样还原，不留一个空框或者半截数字。
    private func commit() {
        if let parsed = Self.parse(text) {
            let clamped = min(max(parsed.rounded(), range.lowerBound), range.upperBound)
            if abs(clamped - value) > 0.0001 { value = clamped }
        }
        restore()
    }

    private func restore() {
        text = Self.format(value)
    }

    // MARK: 数字格式

    private static func format(_ value: Double) -> String {
        let rounded = value.rounded()
        if abs(rounded - value) < 0.001 { return String(Int(rounded)) }
        return String(format: "0.#", value)
    }

    /// 从输入里抠出数字。容忍「10」「10 分钟」「10分钟」，也容忍中文输入法打出的
    /// 全角数字 —— 用户想输 300 结果打成了「３００」时不该被判成非法输入。
    private static func parse(_ text: String) -> Double? {
        var kept = ""
        for character in text {
            if let digit = character.wholeNumberValue, (0...9).contains(digit) {
                kept.append(String(digit))
            } else if character == "." || character == "．" {
                kept.append(".")
            } else if character == "-", kept.isEmpty {
                kept.append("-")
            }
        }
        guard !kept.isEmpty, let value = Double(kept) else { return nil }
        return value
    }
}

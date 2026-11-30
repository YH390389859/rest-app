import AppKit

@MainActor
final class StatusBarController: NSObject, NSMenuDelegate {
    struct Actions {
        var toggle: () -> Void
        var breakNow: () -> Void
        var skipBreak: () -> Void
        var previewBreak: () -> Void
        var reset: () -> Void
        var settings: () -> Void
        var quit: () -> Void
    }

    private let item: NSStatusItem
    private let scheduler: Scheduler
    private let settings: AppSettings
    private let actions: Actions

    init(scheduler: Scheduler, settings: AppSettings, actions: Actions) {
        self.scheduler = scheduler
        self.settings = settings
        self.actions = actions
        self.item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        super.init()

        if let button = item.button {
            button.image = NSImage(systemSymbolName: "cup.and.saucer", accessibilityDescription: "Rest")
            button.image?.isTemplate = true
            button.imagePosition = .imageLeading
            button.font = .monospacedDigitSystemFont(ofSize: 12, weight: .regular)
        }

        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        refresh()
    }

    func refresh() {
        item.button?.title = " " + scheduler.statusText
    }

    // MARK: 菜单

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()

        menu.addItem(infoItem(headerText()))
        if case .working = scheduler.state {
            menu.addItem(infoItem("下次\(scheduler.upcomingKind.title) 大约 \(etaText) 后"))
            if scheduler.upcomingKind == .micro, let n = scheduler.microsBeforeNextLong, n > 0 {
                menu.addItem(infoItem("下次休息 \(n) 次小憩后"))
            }
        }
        menu.addItem(.separator())

        switch scheduler.state {
        case .stopped:
            menu.addItem(makeItem("开始计时", #selector(toggleTimer)))
        case .working(let paused):
            menu.addItem(makeItem(paused ? "继续计时" : "暂停计时", #selector(toggleTimer)))
        case .breaking, .breakFinished:
            let kind = scheduler.currentKind ?? .micro
            let allowed = settings.allowsSkip(kind)
            let skip = makeItem(allowed ? "跳过当前休息" : "严格模式：不能跳过", #selector(skipBreakKey))
            skip.isEnabled = allowed
            menu.addItem(skip)
        }

        menu.addItem(makeItem("立即休息", #selector(breakNow)))
        menu.addItem(makeItem("预览休息界面", #selector(previewBreak)))
        menu.addItem(makeItem("重新计时", #selector(resetCycle)))
        menu.addItem(.separator())
        menu.addItem(makeItem("设置…", #selector(openSettings), ","))
        menu.addItem(makeItem("退出 Rest", #selector(quit), "q"))
    }

    private func makeItem(_ title: String, _ selector: Selector, _ key: String = "") -> NSMenuItem {
        let item = NSMenuItem(title: title, action: selector, keyEquivalent: key)
        item.target = self
        return item
    }

    private func infoItem(_ title: String) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.isEnabled = false
        return item
    }

    private var etaText: String {
        let seconds = scheduler.remaining
        if seconds < 60 { return "\(Int(seconds.rounded())) 秒" }
        return "\(Int((seconds / 60).rounded())) 分钟"
    }

    private func headerText() -> String {
        switch scheduler.state {
        case .stopped:
            return "未开始"
        case .working(let paused):
            if paused { return "已暂停 · 剩余 \(formatClock(scheduler.remaining))" }
            return "工作中 · 剩余 \(formatClock(scheduler.remaining))"
        case .breaking(let kind):
            return "\(kind.title)中 · 剩余 \(formatClock(scheduler.remaining))"
        case .breakFinished:
            return "休息已结束，等待继续"
        }
    }

    @objc private func toggleTimer() { actions.toggle() }
    @objc private func breakNow() { actions.breakNow() }
    @objc private func skipBreakKey() { actions.skipBreak() }
    @objc private func previewBreak() { actions.previewBreak() }
    @objc private func resetCycle() { actions.reset() }
    @objc private func openSettings() { actions.settings() }
    @objc private func quit() { actions.quit() }
}

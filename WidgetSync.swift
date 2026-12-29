import Foundation
import WidgetKit

// MARK: - v2.3.2 App → Widget snapshot bridge (main app target only)
// v2.3.4：快照写入与 WidgetKit 刷新挪到后台串行队列并做 0.5s 尾去抖，
// 不再让每次点按钮都同步写文件 + reloadAllTimelines 卡住主线程。

@MainActor
extension Store {
    /// 把当前账本快照写进 App Group 容器并通知 WidgetKit 刷新时间线。
    /// 没有 App Group（例如重签证书时没勾选）时 save 会安静地返回 false，App 不崩溃，
    /// 小组件那边读不到数据，会显示「打开 App 同步数据」的占位文案。
    /// - Parameter immediate: true 时不等去抖，立即在后台队列写入并刷新（进后台前用）。
    func syncWidgetSnapshot(immediate: Bool = false) {
        let theme = UserDefaults.standard.string(forKey: "saving-ledger-theme") ?? "system"
        let snap = makeWidgetSnapshot(themeMode: theme)
        var signature = snap
        signature.updatedAt = 0
        // 内容没变就不写不 reload：进后台 inactive+background 双触发、
        // 下拉控制中心等中断都会走到这里，重复 reload 会烧光 WidgetKit 刷新预算
        if signature == lastSyncedWidgetSnapshot {
            widgetReloadTask?.cancel()
            widgetReloadTask = nil
            return
        }
        widgetReloadTask?.cancel()
        if immediate {
            widgetReloadTask = nil
            // 进后台前同步写完并排空队列，避免挂起后异步任务被杀、小组件停留在旧账
            var savedOK = false
            Store.ioQueue.sync {
                if WidgetSharedStore.save(snap) {
                    savedOK = true
                    WidgetCenter.shared.reloadAllTimelines()
                }
            }
            if savedOK { lastSyncedWidgetSnapshot = signature }
            return
        }
        lastSyncedWidgetSnapshot = signature
        widgetReloadTask = Task {
            try? await Task.sleep(nanoseconds: 500_000_000)
            guard !Task.isCancelled else { return }
            Store.ioQueue.async {
                if WidgetSharedStore.save(snap) {
                    WidgetCenter.shared.reloadAllTimelines()
                }
            }
        }
    }

    func makeWidgetSnapshot(themeMode: String) -> WidgetSnapshot {
        var goalInfo: WidgetSnapshot.GoalInfo?
        if let g = currentGoal {
            let savedAmount = saved(for: g)
            let target = max(0, g.target)
            let pct = target > 0 ? max(0, min(1, savedAmount / target)) : 0
            let status = rhythmStatus(for: g)
            goalInfo = WidgetSnapshot.GoalInfo(
                name: g.name,
                emoji: g.emoji,
                accent: GoalMeta.normalizeAccent(g.accent),
                saved: Money.round2(savedAmount),
                target: Money.round2(target),
                percent: pct,
                statusText: status.text,
                statusKind: status.kind
            )
        }
        let budget = state.monthlyExpenseBudget
        let cleanMode: String
        switch themeMode {
        case "light", "dark": cleanMode = themeMode
        default: cleanMode = "system"
        }
        return WidgetSnapshot(
            goal: goalInfo,
            totalSaved: totalActiveSaved,
            activeGoalCount: activeGoals.count,
            monthSpent: monthExpenseNow,
            monthBudget: (budget ?? 0) > 0 ? budget : nil,
            streakDays: streakDays,
            themeMode: cleanMode,
            updatedAt: Date().timeIntervalSince1970,
            hasAnyGoal: !state.goals.isEmpty
        )
    }
}

import Foundation
import WidgetKit

// MARK: - v2.3.2 App → Widget snapshot bridge (main app target only)

@MainActor
extension Store {
    /// 把当前账本快照写进 App Group 容器并通知 WidgetKit 刷新时间线。
    /// 没有 App Group（例如重签证书时没勾选）时 save 会安静地返回 false，App 不崩溃，
    /// 小组件那边读不到数据，会显示「打开 App 同步数据」的占位文案。
    func syncWidgetSnapshot() {
        let theme = UserDefaults.standard.string(forKey: "saving-ledger-theme") ?? "system"
        let snap = makeWidgetSnapshot(themeMode: theme)
        if WidgetSharedStore.save(snap) {
            WidgetCenter.shared.reloadAllTimelines()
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

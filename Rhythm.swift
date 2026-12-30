import SwiftUI
import UIKit

// MARK: - v2.3 Goal meta (rhythm / accent / status)

struct AccentDef {
    let key: String
    let name: String
    let r: Double
    let g: Double
    let b: Double
    let hiR: Double
    let hiG: Double
    let hiB: Double

    private var pair: (light: UInt32, dark: UInt32) {
        switch key {
        case "mint": return (0x0E7C5A, 0x34D399)
        case "sky": return (0x2F5D8C, 0x7FB0DE)
        case "amber": return (0x9A6516, 0xE8B364)
        case "violet": return (0x5B4B8A, 0xA99BD4)
        default: return (0xC2571C, 0xEE8A52)
        }
    }

    private var hiPair: (light: UInt32, dark: UInt32) {
        switch key {
        case "mint": return (0x0F3D31, 0x6EE7B7)
        case "sky": return (0x24486B, 0xA8CBEB)
        case "amber": return (0x6F4810, 0xF3D391)
        case "violet": return (0x3E3363, 0xC9BFE8)
        default: return (0x8F3D12, 0xF4B182)
        }
    }

    var color: Color { Color(lightHex: pair.light, darkHex: pair.dark) }
    var hi: Color { Color(lightHex: hiPair.light, darkHex: hiPair.dark) }
    func tint(_ alpha: Double) -> Color { Color(lightHex: pair.light, darkHex: pair.dark, opacity: alpha) }
}

enum GoalMeta {
    static let rhythmKeys = ["weekly", "payday", "flexible"]
    static let statusKeys = ["active", "paused", "completed"]
    static let accentKeys = ["mint", "sky", "amber", "violet", "coral"]
    static let weekAnswers = ["easy", "hard", "missed", "skipped"]

    static let rhythmLabels: [String: String] = ["weekly": "按周", "payday": "发薪日", "flexible": "随缘灵活"]

    static let accents: [AccentDef] = [
        AccentDef(key: "mint", name: "松绿", r: 14, g: 124, b: 90, hiR: 15, hiG: 61, hiB: 49),
        AccentDef(key: "sky", name: "雾蓝", r: 47, g: 93, b: 140, hiR: 36, hiG: 72, hiB: 107),
        AccentDef(key: "amber", name: "琥珀", r: 154, g: 101, b: 22, hiR: 111, hiG: 72, hiB: 16),
        AccentDef(key: "violet", name: "紫罗兰", r: 91, g: 75, b: 138, hiR: 62, hiG: 51, hiB: 99),
        AccentDef(key: "coral", name: "暖橘", r: 194, g: 87, b: 28, hiR: 143, hiG: 61, hiB: 18)
    ]

    static func normalizeRhythm(_ s: String?) -> String {
        if let s = s, rhythmKeys.contains(s) { return s }
        return "flexible"
    }

    static func normalizeStatus(_ s: String?) -> String {
        if let s = s, statusKeys.contains(s) { return s }
        return "active"
    }

    static func normalizeAccent(_ s: String?) -> String {
        if let s = s, accentKeys.contains(s) { return s }
        return "mint"
    }

    static func accent(_ key: String?) -> AccentDef {
        let k = normalizeAccent(key)
        return accents.first { $0.key == k } ?? accents[0]
    }

    static func rhythmLabel(_ key: String) -> String {
        rhythmLabels[normalizeRhythm(key)] ?? "随缘灵活"
    }
}

@MainActor
enum Haptics {
    // v2.3.4：复用同一批反馈发生器，不再每次点击都 new 一个新的再销毁
    private static let impactLight = UIImpactFeedbackGenerator(style: .light)
    private static let impactMedium = UIImpactFeedbackGenerator(style: .medium)
    private static let impactHeavy = UIImpactFeedbackGenerator(style: .heavy)
    private static let impactSoft = UIImpactFeedbackGenerator(style: .soft)
    private static let impactRigid = UIImpactFeedbackGenerator(style: .rigid)
    private static let notificationGen = UINotificationFeedbackGenerator()
    private static let selectionGen = UISelectionFeedbackGenerator()

    static func impact(_ style: UIImpactFeedbackGenerator.FeedbackStyle = .light) {
        switch style {
        case .medium: impactMedium.impactOccurred()
        case .heavy: impactHeavy.impactOccurred()
        case .soft: impactSoft.impactOccurred()
        case .rigid: impactRigid.impactOccurred()
        default: impactLight.impactOccurred()
        }
    }
    static func notify(_ type: UINotificationFeedbackGenerator.FeedbackType) {
        notificationGen.notificationOccurred(type)
    }
    static func selection() {
        selectionGen.selectionChanged()
    }
}

// MARK: - v2.3 pure logic (mirrors saving-ledger-web v2.3)

struct RecoveryInfo {
    let show: Bool
    let days: Int
    let overdue: Bool
    let last: String
}

struct WeekDigest {
    let count: Int
    let inAmt: Double
    let expCount: Int
    let expAmt: Double
    let hasAny: Bool
}

struct AdjustResult {
    let value: Double
    let base: Double
    let eta: String
    let weekDelta: Double
    let diff: Double
}

enum RhythmEngine {
    static let thresholds: [String: Int] = ["weekly": 10, "payday": 35, "flexible": 14]

    static func isPausedNow(_ g: Goal) -> Bool {
        if g.status == "completed" { return false }
        let today = DayDate.todayStr()
        if g.status == "paused" {
            if let pu = g.pausedUntil, pu < today { return false }
            return true
        }
        if let pu = g.pausedUntil, pu >= today { return true }
        return false
    }

    static func isSnoozedNow(_ g: Goal) -> Bool {
        if let su = g.snoozeUntil, su >= DayDate.todayStr() { return true }
        return false
    }

    static func lastDepositDate(_ g: Goal, records: [LedgerRecord]) -> String {
        var last = ""
        let today = DayDate.todayStr()
        for r in records where r.goalId == g.id && !r.isOut && r.date <= today {
            if r.date > last { last = r.date }
        }
        if !last.isEmpty { return last }
        let d = Date(timeIntervalSince1970: g.createdAt / 1000)
        return DayDate.string(from: d)
    }

    static func hasDepositHistory(_ g: Goal, records: [LedgerRecord]) -> Bool {
        if g.initial > 0 { return true }
        return records.contains { $0.goalId == g.id && !$0.isOut }
    }

    static func threshold(_ g: Goal) -> Int {
        thresholds[GoalMeta.normalizeRhythm(g.rhythm)] ?? 14
    }

    static func hasOverduePlan(_ g: Goal, plans: [RecurringPlan]) -> Bool {
        plans.contains { $0.goalId == g.id && $0.enabled && PlanPeriod.isDue($0) }
    }

    static func recoveryInfo(for g: Goal, state: LedgerStateV2) -> RecoveryInfo {
        if g.archived { return RecoveryInfo(show: false, days: 0, overdue: false, last: "") }
        if g.status != "active" || isPausedNow(g) || isSnoozedNow(g) {
            return RecoveryInfo(show: false, days: 0, overdue: false, last: "")
        }
        if g.target > 0 && LedgerStateV2.saved(of: g, in: state.records) >= g.target {
            return RecoveryInfo(show: false, days: 0, overdue: false, last: "")
        }
        let last = lastDepositDate(g, records: state.records)
        let days = max(0, DayDate.daysBetween(last, DayDate.todayStr()) ?? 0)
        let overdue = hasOverduePlan(g, plans: state.recurringPlans)
        let gap = hasDepositHistory(g, records: state.records) && days > threshold(g)
        return RecoveryInfo(show: gap || overdue, days: days, overdue: overdue, last: last)
    }

    static func recoveryGoal(state: LedgerStateV2, current: Goal?) -> (goal: Goal, info: RecoveryInfo)? {
        if let cur = current, !cur.archived {
            let info = recoveryInfo(for: cur, state: state)
            if info.show { return (cur, info) }
        }
        for g in state.goals where !g.archived {
            if let cur = current, g.id == cur.id { continue }
            let info = recoveryInfo(for: g, state: state)
            if info.show { return (g, info) }
        }
        return nil
    }

    static func rhythmStatus(for g: Goal, state: LedgerStateV2) -> (text: String, kind: String) {
        if g.role == "emergency" && g.status == "active" && !isPausedNow(g) {
            return ("🛟 备用金守护中", "ok")
        }
        if g.status == "completed" { return ("已完成 · 已收起压力", "rest") }
        if isPausedNow(g) {
            if let pu = g.pausedUntil {
                return ("轻松休息中 · 到 " + DayDate.mdLabel(pu), "rest")
            }
            return ("轻松休息中", "rest")
        }
        if g.status == "paused" { return ("轻松休息中", "rest") }
        let info = recoveryInfo(for: g, state: state)
        if info.show { return ("随时能接上", "soft") }
        return ("节奏刚好", "ok")
    }

    /// Estimated finish date (YYYY/MM/DD) given remaining amount and per-day pace.
    static func etaFromPace(rem: Double, perDay: Double) -> String {
        if rem <= 0 { return "已达成" }
        if perDay <= 0.01 { return "—" }
        let daysRaw = ceil(rem / perDay)
        if !daysRaw.isFinite || daysRaw > 3650 { return "—" }
        let days = Int(daysRaw)
        let d = DayDate.addDays(days, from: Date())
        return DayDate.slashString(from: d)
    }

    static func pacePerDay(_ g: Goal, records: [LedgerRecord], rhythmAmount: Double?) -> Double {
        let amt = rhythmAmount ?? g.rhythmAmount ?? 0
        if amt > 0 {
            let rhythm = GoalMeta.normalizeRhythm(g.rhythm)
            if rhythm == "weekly" { return amt / 7.0 }
            if rhythm == "payday" { return amt / 30.44 }
            return amt / 14.0
        }
        // recent pace over up to 30 days (same as web goalPacePerDay)
        let target = g.target
        let savedAmount = LedgerStateV2.saved(of: g, in: records)
        if target <= 0 || savedAmount >= target { return 0 }
        let today = DayDate.todayStr()
        let dates = records.filter { $0.goalId == g.id && !$0.date.isEmpty && $0.date <= today }.map { $0.date }.sorted()
        var windowDays = 30
        if let first = dates.first, let elapsed = DayDate.daysBetween(first, today) {
            windowDays = min(30, max(1, elapsed + 1))
        }
        let cutoff = DayDate.addDays(-(windowDays - 1), from: Date())
        let cutoffStr = DayDate.string(from: cutoff)
        var net = 0.0
        for r in records where r.goalId == g.id && r.date >= cutoffStr && r.date <= today {
            net += r.isOut ? -r.amount : r.amount
        }
        return net / Double(windowDays)
    }

    static func adjustRange(goal: Goal, mode: String) -> (base: Double, min: Double, max: Double) {
        if mode == "target" {
            let base = goal.target > 0 ? goal.target : 1000
            return (base, 50, 150)
        }
        var base = goal.rhythmAmount ?? 0
        if base <= 0 {
            base = max(10, Money.round2(max(1, goal.target > 0 ? goal.target : 1000) / 24.0))
        }
        return (base, 20, 150)
    }

    static func adjustCompute(goal: Goal, records: [LedgerRecord], mode: String, pct: Double) -> AdjustResult {
        let range = adjustRange(goal: goal, mode: mode)
        let val = Money.round2(range.base * pct / 100.0)
        let target = mode == "target" ? val : goal.target
        let savedAmount = LedgerStateV2.saved(of: goal, in: records)
        let rem = max(0, target - savedAmount)
        let perDay: Double
        if mode == "rhythm" {
            perDay = pacePerDay(goal, records: records, rhythmAmount: val)
        } else {
            perDay = pacePerDay(goal, records: records, rhythmAmount: nil)
        }
        let eta = etaFromPace(rem: rem, perDay: perDay)
        var weekDelta = 0.0
        if mode == "target" {
            var weeks = 24.0
            if !goal.deadline.isEmpty, let left = DayDate.daysBetween(DayDate.todayStr(), goal.deadline), left > 0 {
                weeks = Double(left) / 7.0
            }
            weekDelta = Money.round2(abs(range.base - val) / weeks)
        } else {
            let rhythm = GoalMeta.normalizeRhythm(goal.rhythm)
            let baseWeek: Double
            let newWeek: Double
            if rhythm == "payday" {
                baseWeek = range.base * 7.0 / 30.44
                newWeek = val * 7.0 / 30.44
            } else if rhythm == "flexible" {
                baseWeek = range.base / 2.0
                newWeek = val / 2.0
            } else {
                baseWeek = range.base
                newWeek = val
            }
            weekDelta = Money.round2(abs(baseWeek - newWeek))
        }
        return AdjustResult(value: val, base: range.base, eta: eta, weekDelta: weekDelta, diff: Money.round2(val - range.base))
    }

    static func weekDigest(state: LedgerStateV2) -> WeekDigest {
        let start = DayDate.weekStartStr()
        let startDate = DayDate.date(from: start)
        let endDate = DayDate.addDays(6, from: startDate)
        let end = min(DayDate.string(from: endDate), DayDate.todayStr())
        let ins = state.records.filter { !$0.isOut && $0.date >= start && $0.date <= end }
        let outs = state.records.filter { $0.isOut && $0.date >= start && $0.date <= end }
        let exps = state.expenses.filter { $0.date >= start && $0.date <= end }
        let inAmt = Money.round2(ins.reduce(0) { $0 + $1.amount })
        let expAmt = Money.round2(exps.reduce(0) { $0 + $1.amount })
        return WeekDigest(count: ins.count, inAmt: inAmt, expCount: exps.count, expAmt: expAmt, hasAny: !ins.isEmpty || !outs.isEmpty || !exps.isEmpty)
    }
}

// MARK: - Store v2.3 actions

struct CompleteSheetTarget: Identifiable, Equatable {
    let id: String
}

struct GoalCarryRequest: Identifiable, Equatable {
    let id = UUID()
    let carry: Double
    var sourceGoalId: String = ""
}

@MainActor
extension Store {
    var currentWeekKey: String { PlanPeriod.isoWeekKey(Date()) }

    var weeklyDigest: WeekDigest { RhythmEngine.weekDigest(state: state) }

    var recoveryPair: (goal: Goal, info: RecoveryInfo)? {
        RhythmEngine.recoveryGoal(state: state, current: currentGoal)
    }

    func rhythmStatus(for g: Goal) -> (text: String, kind: String) {
        RhythmEngine.rhythmStatus(for: g, state: state)
    }

    var weeklyCardVisible: Bool {
        let wr = state.weeklyReview
        let due = wr.lastWeek != currentWeekKey
        if !due && !weeklyAdviceOpen { return false }
        if due && !weeklyAdviceOpen && !weeklyDigest.hasAny { return false }
        return true
    }

    var weeklyAnswered: Bool {
        let wr = state.weeklyReview
        return wr.lastWeek == currentWeekKey && ["easy", "hard", "missed"].contains(wr.lastAnswer)
    }

    // Weekly review
    func answerWeekly(_ ans: String) {
        guard ["easy", "hard", "missed"].contains(ans) else { return }
        var s = state
        s.weeklyReview = WeeklyReview(lastWeek: currentWeekKey, lastAnswer: ans, answeredAt: ISODate.nowString())
        state = s
        weeklyAdviceOpen = true
        Haptics.selection()
    }

    func skipWeekly() {
        var s = state
        s.weeklyReview = WeeklyReview(lastWeek: currentWeekKey, lastAnswer: "skipped", answeredAt: ISODate.nowString())
        state = s
        weeklyAdviceOpen = false
        showToast("这周先跳过，下周见 👋")
    }

    func dismissWeeklyAdvice() {
        weeklyAdviceOpen = false
    }

    func weeklyKeep() {
        weeklyAdviceOpen = false
        Haptics.impact(.light)
        showToast("就按这个节奏来 🌿")
    }

    func weeklyCut(_ pct: Int) {
        guard let idx = state.goals.firstIndex(where: { $0.id == state.activeGoalId && !$0.archived }) ?? state.goals.firstIndex(where: { !$0.archived }) else { return }
        guard state.goals[idx].status != "completed" else {
            weeklyAdviceOpen = false
            showToast("这个目标已经完成啦，不用再调节奏")
            return
        }
        var s = state
        var g = s.goals[idx]
        let factor = 1.0 - Double(pct) / 100.0
        if let ra = g.rhythmAmount, ra > 0 {
            g.rhythmAmount = max(0.01, Money.round2(ra * factor))
            s.goals[idx] = g
            state = s
            showToast("节奏已调低 \(pct)% · " + GoalMeta.rhythmLabel(g.rhythm) + " " + Money.s(g.rhythmAmount ?? 0))
        } else if g.target > 0 {
            g.target = max(0.01, Money.round2(g.target * factor))
            s.goals[idx] = g
            state = s
            showToast("目标已调低 \(pct)% · " + Money.s(g.target))
        }
        weeklyAdviceOpen = false
        Haptics.impact(.medium)
    }

    func weeklyNextWeek() {
        guard let idx = state.goals.firstIndex(where: { $0.id == state.activeGoalId && !$0.archived }) ?? state.goals.firstIndex(where: { !$0.archived }) else { return }
        guard state.goals[idx].status != "completed" else {
            weeklyAdviceOpen = false
            showToast("这个目标已经完成啦")
            return
        }
        var s = state
        let target = DayDate.addDays(7, from: Date())
        let until = DayDate.string(from: target)
        s.goals[idx].pausedUntil = until
        s.goals[idx].snoozeUntil = until
        state = s
        weeklyAdviceOpen = false
        showToast("好，下周再慢慢开始 🌱")
    }

    func weeklyPause() {
        guard let idx = state.goals.firstIndex(where: { $0.id == state.activeGoalId && !$0.archived }) ?? state.goals.firstIndex(where: { !$0.archived }) else { return }
        guard state.goals[idx].status != "completed" else {
            weeklyAdviceOpen = false
            showToast("这个目标已经完成啦")
            return
        }
        var s = state
        let until = DayDate.string(from: DayDate.addDays(7, from: Date()))
        s.goals[idx].status = "paused"
        s.goals[idx].pausedUntil = until
        s.goals[idx].snoozeUntil = until
        state = s
        weeklyAdviceOpen = false
        showToast("先暂停一周，随时可以回来")
    }

    // Recovery
    func recoverySkip(_ id: String) {
        guard let idx = state.goals.firstIndex(where: { $0.id == id }) else { return }
        var s = state
        s.goals[idx].snoozeUntil = DayDate.string(from: DayDate.addDays(7, from: Date()))
        state = s
        showToast("好，这周先不催，7 天后见")
    }

    func recoveryNextWeek(_ id: String) {
        guard let idx = state.goals.firstIndex(where: { $0.id == id }) else { return }
        guard state.goals[idx].status != "completed" else { return }
        var s = state
        let until = DayDate.string(from: DayDate.addDays(7, from: Date()))
        s.goals[idx].pausedUntil = until
        s.goals[idx].snoozeUntil = until
        state = s
        showToast("已顺延到下周，慢慢来 🌱")
    }

    func pauseGoal(_ id: String) {
        guard let idx = state.goals.firstIndex(where: { $0.id == id }) else { return }
        var s = state
        s.goals[idx].status = "paused"
        s.goals[idx].pausedUntil = DayDate.string(from: DayDate.addDays(7, from: Date()))
        state = s
        Haptics.impact(.light)
        showToast("先歇一周，暂停催存和恢复提醒")
    }

    func resumeGoal(_ id: String) {
        guard let idx = state.goals.firstIndex(where: { $0.id == id }) else { return }
        var s = state
        s.goals[idx].status = "active"
        s.goals[idx].pausedUntil = nil
        s.goals[idx].snoozeUntil = nil
        state = s
        Haptics.impact(.medium)
        showToast("已恢复节奏")
    }

    // Adjust plan
    func applyAdjust(goalId: String, mode: String, pct: Double) {
        guard let idx = state.goals.firstIndex(where: { $0.id == goalId }) else { return }
        var s = state
        var g = s.goals[idx]
        let res = RhythmEngine.adjustCompute(goal: g, records: s.records, mode: mode, pct: pct)
        guard res.value >= 0.01 else {
            showToast("调得太小了，至少 ¥0.01")
            return
        }
        if mode == "target" {
            g.target = Money.round2(res.value)
            s.goals[idx] = g
            state = s
            showToast("目标已调为 " + Money.s(g.target))
        } else {
            g.rhythmAmount = Money.round2(res.value)
            s.goals[idx] = g
            state = s
            showToast("节奏已调为 " + GoalMeta.rhythmLabel(g.rhythm) + " " + Money.s(g.rhythmAmount ?? 0))
        }
        weeklyAdviceOpen = false
        Haptics.notify(.success)
    }

    // Complete exits
    func completeEmergency(_ id: String) {
        guard let idx = state.goals.firstIndex(where: { $0.id == id }) else { return }
        var s = state
        s.goals[idx].role = "emergency"
        s.goals[idx].status = "active"
        s.goals[idx].pausedUntil = nil
        s.goals[idx].snoozeUntil = nil
        state = s
        completingGoal = nil
        Haptics.notify(.success)
        showToast("已留作备用金 🛟")
    }

    func completeRest(_ id: String) {
        guard let idx = state.goals.firstIndex(where: { $0.id == id }) else { return }
        var s = state
        s.goals[idx].status = "completed"
        s.goals[idx].pausedUntil = nil
        s.goals[idx].snoozeUntil = nil
        state = s
        completingGoal = nil
        Haptics.notify(.success)
        showToast("辛苦啦，先歇会儿 😌")
    }

    /// Marks the old goal completed and returns the overflow to carry into the next goal.
    func completeNextCarry(_ id: String) -> Double {
        guard let idx = state.goals.firstIndex(where: { $0.id == id }) else { return 0 }
        let savedAmount = saved(for: state.goals[idx])
        let overflow = Money.round2(max(0, savedAmount - state.goals[idx].target))
        var s = state
        s.goals[idx].status = "completed"
        s.goals[idx].pausedUntil = nil
        s.goals[idx].snoozeUntil = nil
        state = s
        completingGoal = nil
        return overflow
    }
}

// MARK: - Ring hero (Apple Fitness style)

enum RingViewMode: Equatable {
    case saved, left, eta
}

struct GoalRingView: View {
    let goal: Goal
    let saved: Double
    let etaText: String
    @Binding var mode: RingViewMode
    @State private var pulse = false

    // v2.4.9 表盘刻度圆环：外圈 60 根刻度（每 5 根加长主刻度）+ 中间圆环进度弧 + 发光圆角端点 + 居中大号百分比
    private static let size: CGFloat = 138
    private static let ringInset: CGFloat = 16
    private static let ringWidth: CGFloat = 9
    private static let tickCount = 60

    private var accent: AccentDef { GoalMeta.accent(goal.accent) }
    private var pct: Double { goal.target > 0 ? max(0, min(1, saved / goal.target)) : 0 }
    private var pctInt: Int { Int((pct * 100).rounded()) }

    var body: some View {
        Button {
            Haptics.selection()
            withAnimation(.spring(response: 0.34, dampingFraction: 0.86)) {
                if mode == .saved { mode = .left }
                else if mode == .left { mode = .eta }
                else { mode = .saved }
            }
        } label: {
            ZStack {
                ringBackdrop
                centerText
            }
            .frame(width: Self.size, height: Self.size)
            .scaleEffect(pulse ? 1.03 : 1.0)
            .animation(.spring(response: 0.4, dampingFraction: 0.6), value: pulse)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("点击切换圆环显示：已存、还差、预计达成。当前：" + accessibilityCurrentText)
        .accessibilityHint("双击切换圆环显示")
        .onChange(of: saved) { _ in
            pulse = true
            Haptics.impact(.light)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.22) { pulse = false }
        }
    }

    private var accessibilityCurrentText: String {
        switch mode {
        case .saved:
            var text = "已存 " + Money.s(saved)
            if goal.target > 0 {
                text += "，目标 " + Money.s(goal.target) + "，完成 \(pctInt)%"
            }
            return text
        case .left:
            return "还差 " + Money.s(max(0, goal.target - saved))
        case .eta:
            return "预计达成 " + etaText
        }
    }

    private var ringBackdrop: some View {
        let s = Self.size
        let r = s / 2 - Self.ringInset
        let c = s / 2
        return ZStack {
            dialTicks(size: s, center: c)
            Circle()
                .stroke(Theme.ringTrack, lineWidth: Self.ringWidth)
                .padding(Self.ringInset)
            Circle()
                .trim(from: 0, to: CGFloat(max(pct, 0.0006)))
                .stroke(
                    AngularGradient(
                        gradient: Gradient(colors: [accent.hi, accent.color, accent.color]),
                        center: .center,
                        startAngle: .degrees(-90),
                        endAngle: .degrees(270)
                    ),
                    style: StrokeStyle(lineWidth: Self.ringWidth, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
                .padding(Self.ringInset)
            if pct > 0.004 {
                haloDot(r: r, cx: c, cy: c)
                glowDot(r: r, cx: c, cy: c)
            }
        }
        .frame(width: s, height: s)
        .drawingGroup(opaque: false)
        .animation(.ledgerRingSpring, value: pct)
    }

    /// 外圈表盘刻度：60 根细刻度（每 5 根一根加长主刻度），已走过部分随进度染成目标强调色。
    private func dialTicks(size: CGFloat, center: CGFloat) -> some View {
        let progress = pct
        let outer = size / 2 - 3.0
        return Canvas { context, _ in
            for i in 0..<Self.tickCount {
                let angle = (Double(i) * 360.0 / Double(Self.tickCount) - 90.0) * Double.pi / 180.0
                let major = i % 5 == 0
                let len: CGFloat = major ? 6.0 : 3.2
                let inner = outer - len
                let dx = CGFloat(cos(angle))
                let dy = CGFloat(sin(angle))
                var path = Path()
                path.move(to: CGPoint(x: center + inner * dx, y: center + inner * dy))
                path.addLine(to: CGPoint(x: center + outer * dx, y: center + outer * dy))
                let frac = Double(i) / Double(Self.tickCount)
                let color: Color
                if progress > 0.004 && frac <= progress + 0.0001 {
                    color = accent.color.opacity(major ? 0.95 : 0.72)
                } else {
                    color = Theme.ringTick.opacity(major ? 1.0 : 0.78)
                }
                context.stroke(
                    path,
                    with: .color(color),
                    style: StrokeStyle(lineWidth: major ? 1.6 : 1.0, lineCap: .round)
                )
            }
        }
        .frame(width: size, height: size)
        .allowsHitTesting(false)
    }

    private func haloDot(r: CGFloat, cx: CGFloat, cy: CGFloat) -> some View {
        let angle = (pct * 360.0 - 90.0) * Double.pi / 180.0
        let x = cx + r * CGFloat(cos(angle))
        let y = cy + r * CGFloat(sin(angle))
        return Circle()
            .fill(accent.color.opacity(0.20))
            .frame(width: 24, height: 24)
            .position(x: x, y: y)
            .animation(.ledgerRingSpring, value: pct)
    }

    private func glowDot(r: CGFloat, cx: CGFloat, cy: CGFloat) -> some View {
        let angle = (pct * 360.0 - 90.0) * Double.pi / 180.0
        let x = cx + r * CGFloat(cos(angle))
        let y = cy + r * CGFloat(sin(angle))
        return Circle()
            .fill(accent.hi)
            .frame(width: 11, height: 11)
            .overlay(Circle().stroke(Color.white, lineWidth: 1.8))
            .position(x: x, y: y)
            .animation(.ledgerRingSpring, value: pct)
    }

    @ViewBuilder
    private var centerText: some View {
        VStack(spacing: 1) {
            if mode == .saved {
                if goal.target > 0 {
                    // v2.4.9：居中大号等宽粗体百分比 + 目标读数（表盘感）
                    Text("\(pctInt)%")
                        .font(.system(size: 27, weight: .heavy, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(Theme.text)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .rollingNumber(pct * 100)
                    Text("已存 " + Money.s(saved))
                        .font(.system(size: 10.5, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(Theme.subtext)
                        .lineLimit(1)
                        .minimumScaleFactor(0.62)
                        .rollingNumber(saved)
                    Text("/ " + Money.s(goal.target))
                        .font(.system(size: 9.5))
                        .monospacedDigit()
                        .foregroundStyle(Theme.subtext.opacity(0.88))
                        .lineLimit(1)
                        .minimumScaleFactor(0.62)
                } else {
                    rollingText(Money.s(saved), size: 22, color: Theme.text)
                    Text("还没设目标")
                        .font(.system(size: 10))
                        .foregroundStyle(Theme.subtext)
                }
            } else if mode == .left {
                rollingText(Money.s(max(0, goal.target - saved)), size: 22, color: Theme.text)
                Text("还差")
                    .font(.system(size: 10))
                    .foregroundStyle(Theme.subtext)
                Text("目标 " + Money.s(goal.target))
                    .font(.system(size: 10))
                    .monospacedDigit()
                    .foregroundStyle(Theme.subtext)
                    .lineLimit(1)
                    .minimumScaleFactor(0.65)
            } else {
                Text((goal.target > 0 && saved >= goal.target) ? "已达成" : etaText)
                    .font(.system(size: 15, weight: .heavy, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(accent.hi)
                    .lineLimit(1)
                    .minimumScaleFactor(0.65)
                Text("预计达成")
                    .font(.system(size: 10))
                    .foregroundStyle(Theme.subtext)
                Text("按当前节奏")
                    .font(.system(size: 10))
                    .foregroundStyle(Theme.subtext)
            }
        }
        .padding(.horizontal, 20)
        .frame(width: Self.size, height: Self.size, alignment: .center)
    }

    @ViewBuilder
    private func rollingText(_ text: String, size: CGFloat, color: Color) -> some View {
        if #available(iOS 17.0, *) {
            Text(text)
                .font(.system(size: size, weight: .heavy, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(color)
                .lineLimit(1)
                .minimumScaleFactor(0.65)
                .contentTransition(.numericText())
                .animation(.ledgerSpring, value: saved)
        } else {
            Text(text)
                .font(.system(size: size, weight: .heavy, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(color)
                .lineLimit(1)
                .minimumScaleFactor(0.65)
                .animation(.easeOut(duration: 0.3), value: saved)
        }
    }
}

// MARK: - Rhythm pill (Gentler Streak style)

struct RhythmPillView: View {
    let text: String
    let kind: String
    let accent: AccentDef

    private var fg: Color {
        if kind == "ok" { return accent.color }
        if kind == "rest" { return Theme.restPillText }
        return Theme.goldText
    }

    private var bg: Color {
        if kind == "ok" { return accent.tint(0.12) }
        if kind == "rest" { return Theme.restPillFill }
        return Theme.gold.opacity(0.09)
    }

    private var pillStroke: Color {
        if kind == "rest" { return Theme.restPillStroke }
        return fg.opacity(0.35)
    }

    var body: some View {
        Text(text)
            .font(.caption2.weight(.semibold))
            .lineLimit(1)
            .minimumScaleFactor(0.75)
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(bg, in: Capsule())
            .overlay(Capsule().stroke(pillStroke, lineWidth: 1))
            .foregroundStyle(fg)
    }
}

// MARK: - Recovery card (gentle)

struct RecoveryCardView: View {
    @EnvironmentObject var store: Store
    let goal: Goal
    let info: RecoveryInfo
    @State private var showAdjust = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("🌤 接上节奏")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Theme.needText)
                Spacer()
                Button {
                    Haptics.impact(.light)
                    store.recoverySkip(goal.id)
                } label: {
                    Text("✕")
                        .font(.caption2.weight(.bold))
                        .frame(width: 32, height: 32)
                        .foregroundStyle(Theme.subtext)
                        .ledgerGlassChip(shape: .capsule)
                        .contentShape(Capsule())
                }
                .buttonStyle(GlassChipButtonStyle(scale: 0.94))
                .accessibilityLabel("这次先跳过")
            }
            Text("最近忙也没关系，随时能接上。")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.text)
            Text(recoveryMessage)
                .font(.caption)
                .foregroundStyle(Theme.subtext)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
                Button {
                    Haptics.impact(.light)
                    showAdjust = true
                } label: {
                    Text("调整计划")
                        .font(.caption.weight(.bold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(Theme.need.opacity(0.18), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .foregroundStyle(Theme.needText)
                }
                .buttonStyle(.plain)
                Button {
                    Haptics.impact(.light)
                    store.recoveryNextWeek(goal.id)
                } label: {
                    Text("下周再开始")
                        .font(.caption.weight(.bold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(Theme.controlFill, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .foregroundStyle(Theme.text)
                }
                .buttonStyle(.plain)
                Button {
                    store.recoverySkip(goal.id)
                } label: {
                    Text("这次先跳过")
                        .font(.caption.weight(.bold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(Theme.controlFill, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .foregroundStyle(Theme.text)
                }
                .buttonStyle(.plain)
            }
        }
        .tintedCard(tint: Theme.need, padding: 18, strength: 0.22)
        .sheet(isPresented: $showAdjust) {
            AdjustPlanSheet(goalId: goal.id, initialMode: "rhythm")
                .environmentObject(store)
        }
    }

    private var recoveryMessage: String {
        if info.overdue {
            return "「\(goal.name)」有一个定投计划还等着确认，点一下就好。"
        }
        return "「\(goal.name)」距离上次存入已经 \(info.days) 天了。"
    }
}

// MARK: - Weekly review card

struct WeeklyReviewCardView: View {
    @EnvironmentObject var store: Store
    var inModal: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("🗓 本周回顾")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Theme.violetText)
                Spacer()
                if !inModal && !store.weeklyAnswered {
                    Button {
                        Haptics.impact(.light)
                        store.skipWeekly()
                    } label: {
                        Text("✕")
                            .font(.caption2.weight(.bold))
                            .frame(width: 32, height: 32)
                            .foregroundStyle(Theme.subtext)
                            .ledgerGlassChip(shape: .capsule)
                            .contentShape(Capsule())
                    }
                    .buttonStyle(GlassChipButtonStyle(scale: 0.94))
                    .accessibilityLabel("这周先跳过")
                }
            }
            numbersRow
            if store.weeklyAnswered {
                answeredView
            } else {
                questionView
            }
        }
        .tintedCard(tint: Theme.violet, padding: 18, strength: 0.24)
    }

    private var numbersRow: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text("\(store.weeklyDigest.count) 笔 · " + Money.s(store.weeklyDigest.inAmt))
                    .font(.subheadline.weight(.bold))
                    .monospacedDigit()
                    .foregroundStyle(Theme.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Text("本周存入")
                    .font(.caption2)
                    .foregroundStyle(Theme.subtext)
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.insetFill, in: RoundedRectangle(cornerRadius: 13, style: .continuous))

            VStack(alignment: .leading, spacing: 2) {
                Text(Money.s(store.weeklyDigest.expAmt))
                    .font(.subheadline.weight(.bold))
                    .monospacedDigit()
                    .foregroundStyle(Theme.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Text("本周花出 · \(store.weeklyDigest.expCount) 笔")
                    .font(.caption2)
                    .foregroundStyle(Theme.subtext)
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.insetFill, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
        }
    }

    private var questionView: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("这周存钱感觉怎么样？")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.text)
            GlassGroup(spacing: 4) {
                HStack(spacing: 8) {
                    weeklyOption("😌 很轻松", "easy")
                    weeklyOption("😮‍💨 有点吃力", "hard")
                    weeklyOption("🫠 没顾上", "missed")
                }
            }
        }
    }

    private func weeklyOption(_ title: String, _ key: String) -> some View {
        Button {
            store.answerWeekly(key)
        } label: {
            Text(title)
                .font(.caption.weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.65)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 11)
                .foregroundStyle(Theme.text)
                .ledgerGlassChip(tint: Theme.violet, shape: .capsule)
                .contentShape(Capsule())
        }
        .buttonStyle(GlassChipButtonStyle(scale: 0.96))
    }

    @ViewBuilder
    private var answeredView: some View {
        let ans = store.state.weeklyReview.lastAnswer
        if ans == "skipped" {
            Text("这周已经选过「先跳过」，下周再问你。")
                .font(.caption)
                .foregroundStyle(Theme.subtext)
        } else {
            WeeklyAdviceView(answer: ans)
        }
    }
}

struct WeeklyAdviceView: View {
    @EnvironmentObject var store: Store
    let answer: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(adviceTitle + "：" + adviceText)
                .font(.footnote)
                .foregroundStyle(Theme.text)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
                if answer == "easy" {
                    actionButton("保持现状", primary: true) { store.weeklyKeep() }
                    actionButton("微调一下", primary: false) { store.dismissWeeklyAdvice(); store.presentAdjust = AdjustRequest(goalId: store.currentGoal?.id ?? "", mode: "rhythm") }
                } else if answer == "hard" {
                    actionButton("调低 15%", primary: true) { store.weeklyCut(15) }
                    actionButton("调低 20%", primary: false) { store.weeklyCut(20) }
                    actionButton("用滑块微调", primary: false) { store.dismissWeeklyAdvice(); store.presentAdjust = AdjustRequest(goalId: store.currentGoal?.id ?? "", mode: "rhythm") }
                } else {
                    actionButton("下周再开始", primary: true) { store.weeklyNextWeek() }
                    actionButton("暂停一周", primary: false) { store.weeklyPause() }
                }
            }
        }
        .padding(11)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.mint.opacity(0.08), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Theme.mint.opacity(0.25), lineWidth: 1))
    }

    private var adviceTitle: String {
        if answer == "easy" { return "很轻松" }
        if answer == "hard" { return "有点吃力" }
        return "没顾上"
    }

    private var adviceText: String {
        if answer == "easy" { return "就按现在的节奏走，保持就好。想再进一点也可以微调。" }
        if answer == "hard" { return "把节奏调低一点，走得久比走得快重要。" }
        return "没顾上也很正常，下周再接上就好。"
    }

    private func actionButton(_ title: String, primary: Bool, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.impact(.light)
            action()
        } label: {
            Text(title)
                .font(.caption.weight(.bold))
                .lineLimit(1)
                .minimumScaleFactor(0.65)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 9)
                .foregroundStyle(primary ? Theme.onPine : Theme.text)
                .ledgerGlassChip(tint: Theme.mint, isSelected: primary, shape: .capsule)
                .contentShape(Capsule())
        }
        .buttonStyle(GlassChipButtonStyle(scale: 0.96))
    }
}

struct WeeklyReviewSheet: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    WeeklyReviewCardView(inModal: true)
                    if store.state.weeklyReview.lastWeek == store.currentWeekKey && store.state.weeklyReview.lastAnswer == "skipped" {
                        Text("这周已经选过「先跳过」，下周再问你。")
                            .font(.caption)
                            .foregroundStyle(Theme.subtext)
                    }
                }
                .padding(16)
            }
            .background(BackgroundView())
            .navigationTitle("本周回顾")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("关闭") { dismiss() }
                }
            }
        }
        .appTheme()
    }
}

// MARK: - Adjust plan sheet (smooth slider with live feedback)

struct AdjustRequest: Identifiable, Equatable {
    let id = UUID()
    let goalId: String
    let mode: String
}

struct AdjustPlanSheet: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    let goalId: String
    @State private var mode: String
    @State private var pct: Double = 100
    @State private var lastHapticStep: Int = 100

    init(goalId: String, initialMode: String = "rhythm") {
        self.goalId = goalId
        _mode = State(initialValue: initialMode == "target" ? "target" : "rhythm")
    }

    private var goal: Goal? { store.goal(goalId) ?? store.currentGoal }

    private var minPct: Double { mode == "target" ? 50 : 20 }
    private var maxPct: Double { 150 }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if let g = goal {
                        Text("拖动滑块，慢慢来，找到现在最舒服的节奏。")
                            .font(.footnote)
                            .foregroundStyle(Theme.subtext)
                        modeSegment
                        valueLabel(g)
                        Slider(value: $pct, in: minPct...maxPct, step: 1)
                            .tint(Theme.mint)
                            .padding(.vertical, 6)
                            .onChange(of: pct) { newVal in
                                let step = Int(newVal.rounded()) / 5
                                if step != lastHapticStep / 5 {
                                    lastHapticStep = Int(newVal.rounded())
                                    Haptics.selection()
                                }
                            }
                        feedbackBox(g)
                        Text(mode == "target" ? "目标金额变了，预计达成日会一起更新。" : "节奏金额会用在「按计划」快捷按钮里，随时可以再改。")
                            .font(.caption2)
                            .foregroundStyle(Theme.subtext)
                    } else {
                        Text("还没有目标")
                            .font(.footnote)
                            .foregroundStyle(Theme.subtext)
                    }
                }
                .padding(16)
            }
            .background(BackgroundView())
            .navigationTitle("调整计划")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存新计划") {
                        store.applyAdjust(goalId: goalId, mode: mode, pct: pct)
                        dismiss()
                    }
                }
            }
        }
        .appTheme()
    }

    private var modeSegment: some View {
        HStack(spacing: 0) {
            segmentButton("调目标金额", key: "target")
            segmentButton("调节奏金额", key: "rhythm")
        }
        .padding(3)
        .background(Theme.insetFill, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func segmentButton(_ title: String, key: String) -> some View {
        let on = mode == key
        return Button {
            Haptics.selection()
            mode = key
            pct = 100
            lastHapticStep = 100
        } label: {
            Text(title)
                .font(.footnote.weight(.semibold))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 9)
                .background(on ? Theme.mint.opacity(0.2) : Color.clear, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                .foregroundStyle(on ? Theme.mint : Theme.subtext)
        }
        .buttonStyle(.plain)
    }

    private func valueLabel(_ g: Goal) -> some View {
        let res = RhythmEngine.adjustCompute(goal: g, records: store.state.records, mode: mode, pct: pct)
        let rk = GoalMeta.normalizeRhythm(g.rhythm)
        let label: String
        if mode == "target" {
            label = "新目标金额"
        } else if rk == "weekly" {
            label = "每周计划存"
        } else if rk == "payday" {
            label = "发薪日计划存"
        } else {
            label = "每次计划存"
        }
        return HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(Money.s(res.value))
                .font(.system(size: 26, weight: .heavy, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(Theme.text)
            Text(label)
                .font(.caption)
                .foregroundStyle(Theme.subtext)
            Spacer()
        }
        .padding(.top, 4)
    }

    private func feedbackBox(_ g: Goal) -> some View {
        let res = RhythmEngine.adjustCompute(goal: g, records: store.state.records, mode: mode, pct: pct)
        let deltaText: String
        if res.diff < 0 {
            deltaText = "轻了 " + Money.s(abs(res.diff)) + "，折算每周轻松约 " + Money.s(res.weekDelta)
        } else if res.diff > 0 {
            deltaText = "多了 " + Money.s(res.diff) + "，折算每周多存约 " + Money.s(res.weekDelta)
        } else {
            deltaText = "和现在一样，按这个节奏走"
        }
        return VStack(alignment: .leading, spacing: 4) {
            Text("新预计达成：" + res.eta)
                .font(.footnote.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(Theme.text)
            Text(deltaText)
                .font(.caption)
                .foregroundStyle(Theme.subtext)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(11)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.insetFill, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).stroke(Theme.stroke, lineWidth: 1))
    }
}

// MARK: - Completion exits (3 options)

struct CompleteExitsSheet: View {
    @EnvironmentObject var store: Store
    let goalId: String

    private var goal: Goal? { store.goal(goalId) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    if let g = goal {
                        let savedAmount = store.saved(for: g)
                        let overflow = Money.round2(max(0, savedAmount - g.target))
                        VStack(spacing: 8) {
                            Text(g.emoji + " 「" + g.name + "」达成啦")
                                .font(.title3.weight(.bold))
                                .foregroundStyle(Theme.text)
                                .multilineTextAlignment(.center)
                            Text("存下 " + Money.s(savedAmount) + "，给这份坚持点个赞。接下来想怎么走？")
                                .font(.footnote)
                                .foregroundStyle(Theme.subtext)
                                .multilineTextAlignment(.center)
                        }
                        .padding(.top, 8)
                        exitButton(icon: "🛟", title: "留作备用金", subtitle: "转成守护态，不设进度压力，随时取用", tint: Theme.need) {
                            store.completeEmergency(g.id)
                        }
                        exitButton(icon: "🌱", title: "接力新目标", subtitle: overflow > 0 ? "多存的 " + Money.s(overflow) + " 直接结转进新目标" : "把这份劲头接到下一个目标", tint: Theme.mint) {
                            let carried = store.completeNextCarry(g.id)
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                                store.newGoalCarry = GoalCarryRequest(carry: carried, sourceGoalId: g.id)
                            }
                        }
                        exitButton(icon: "😌", title: "先歇会儿", subtitle: "标记完成，收起进度压力", tint: Theme.subtext) {
                            store.completeRest(g.id)
                        }
                    } else {
                        Text("这个目标已经不在了")
                            .font(.footnote)
                            .foregroundStyle(Theme.subtext)
                    }
                }
                .padding(16)
            }
            .background(BackgroundView())
            .navigationTitle("目标达成")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { store.completingGoal = nil }
                }
            }
        }
        .appTheme()
    }

    private func exitButton(icon: String, title: String, subtitle: String, tint: Color, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.impact(.medium)
            action()
        } label: {
            HStack(spacing: 11) {
                Text(icon).font(.title3)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(Theme.text)
                    Text(subtitle)
                        .font(.caption2)
                        .foregroundStyle(Theme.subtext)
                        .multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(tint.opacity(0.10), in: RoundedRectangle(cornerRadius: 15, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 15, style: .continuous).stroke(tint.opacity(0.3), lineWidth: 1))
        }
        .buttonStyle(.plain)
    }
}

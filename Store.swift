import Foundation
import SwiftUI

struct ToastMessage: Identifiable, Equatable {
    let id = UUID()
    var text: String
    var actionLabel: String? = nil
    var duration: Double = 1.8
}

enum ImportError: Error {
    case invalidJSON
    case badFormat
    case empty
    case unreadable
}

/// v2.3.5：记账表单的独立可观察状态。
/// 以前 draft / recordMode / expenseDraft 直接挂在 Store 的 @Published 上，
/// 敲一个金额数字或点一下分类就会让整棵 HomeView（Hero、圆环、流水）跟着重算。
/// 现在只有展示表单的 RecordFormCard 观察它，Store 只通过计算属性读写同一份数据，
/// 方法签名与外部调用完全不变。
@MainActor
final class RecordFormState: ObservableObject {
    @Published var recordMode: String = "in"   // "in" | "out" | "expense"
    @Published var draft: RecordDraft = RecordDraft()
    @Published var expenseDraft: ExpenseDraft = ExpenseDraft()
}

@MainActor
final class Store: ObservableObject {
    @Published var state: LedgerStateV2 {
        didSet { schedulePersist() }   // v2.3.4：去抖后异步落盘，不再每次修改都同步编码写盘
    }
    /// v2.3.5：表单状态独立发布，输入时不再触发 Store.objectWillChange
    let form = RecordFormState()
    var draft: RecordDraft {
        get { form.draft }
        set { form.draft = newValue }
    }
    var recordMode: String {
        get { form.recordMode }
        set { form.recordMode = newValue }
    }
    var expenseDraft: ExpenseDraft {
        get { form.expenseDraft }
        set { form.expenseDraft = newValue }
    }
    @Published var voicePreview: VoiceParseResult?
    @Published var toast: ToastMessage?
    @Published var celebrating: String?
    @Published var pendingImport: PendingImport?
    /// 启动时 v2 数据损坏/语义无效：原文已存 corruptKey，界面弹一次提示并给导出副本入口
    @Published var corruptDataDetected = false
    // v2.4.6：数据卡每帧同步读 UserDefaults 会卡切页，这里在启动 / 写快照 / 恢复 / 清空 / 导入时
    // 统一刷新成轻量 Bool，SettingsView 直接读缓存值（零同步磁盘读取）
    @Published private(set) var hasCorruptData = false
    @Published private(set) var hasPreimportSnapshot = false
    @Published private(set) var hasBeforeClearSnapshot = false
    // v2.3
    @Published var weeklyAdviceOpen: Bool = false
    @Published var completingGoal: CompleteSheetTarget?
    @Published var presentAdjust: AdjustRequest?
    @Published var newGoalCarry: GoalCarryRequest?

    private var toastAction: (() -> Void)?
    private var toastTask: Task<Void, Never>?
    private var celebrationTask: Task<Void, Never>?

    // v2.3.4：落盘 / 小组件快照调度（主线程只管改状态，编码与写盘挪到串行后台队列）
    static let ioQueue = DispatchQueue(label: "com.zhaohantao.savingledger.io", qos: .utility)
    private var persistTask: Task<Void, Never>?
    private var pendingState: LedgerStateV2?
    var widgetReloadTask: Task<Void, Never>?
    /// 上次成功同步的小组件快照（updatedAt 归零后比较），内容没变就不重复 reload 烧 WidgetKit 预算
    var lastSyncedWidgetSnapshot: WidgetSnapshot?

    // Storage keys. v1 key is kept untouched after migration as a safety net.
    static let v2Key = "saving-ledger-v2"
    static let v1Key = "saving-ledger-state-v1"
    static let corruptKey = "saving-ledger-v2-corrupt"
    static let preimportKey = "saving-ledger-v2-preimport"
    static let beforeClearKey = "saving-ledger-v2-last-before-clear"

    init() {
        let defaults = UserDefaults.standard
        var loaded: LedgerStateV2?
        var needsSave = false
        var v2Unreadable = false

        if let data = defaults.data(forKey: Store.v2Key) {
            // 严格校验：必须是带 goals/records 数组的 v2 对象。
            // 否则 normalize 会把语义无效的数据（如 {"foo":1}）当成空账本，
            // 随后落盘就把原数据静默覆盖了。
            if let any = try? JSONSerialization.jsonObject(with: data),
               let root = any as? [String: Any],
               root["goals"] is [Any], root["records"] is [Any],
               let normalized = LedgerStateV2.normalize(any) {
                loaded = normalized
            } else {
                // Keep a copy of the unreadable payload instead of silently discarding it.
                defaults.set(data, forKey: Store.corruptKey)
                v2Unreadable = true
            }
        }

        // v2 已损坏时不要再拿陈旧 v1 迁移结果覆盖 v2 主键；v1 原数据仍留在 v1Key 不动
        if loaded == nil, !v2Unreadable, let data = defaults.data(forKey: Store.v1Key) {
            if let v1 = try? JSONDecoder().decode(V1State.self, from: data) {
                loaded = LedgerStateV2.migrateIOSV1(v1)
                needsSave = true
            } else if let any = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                if any["goalName"] != nil || any["records"] != nil {
                    loaded = LedgerStateV2.migrateIOSV1JSON(any)
                    needsSave = true
                }
            }
        }

        let st = loaded ?? LedgerStateV2.defaultState()
        // v2 数据损坏时不要在启动当场用空状态覆盖它（副本已存 corruptKey），
        // 等用户真正修改数据时才落盘，给人工恢复留机会。
        if loaded == nil && !v2Unreadable { needsSave = true }
        state = st
        corruptDataDetected = v2Unreadable
        draft = RecordDraft(goalId: st.activeGoalId)
        if needsSave { Store.writeState(st) }
        endExpiredPauses()
        refreshSnapshotFlags()
    }

    /// v2.4.6：刷新损坏数据副本 / 导入前快照 / 清空前快照三个缓存标记。
    /// 只在数据真正变化时调用（启动、导入、清空、恢复快照），渲染路径不再碰 UserDefaults。
    private func refreshSnapshotFlags() {
        let defaults = UserDefaults.standard
        hasCorruptData = defaults.object(forKey: Store.corruptKey) != nil
        hasPreimportSnapshot = defaults.object(forKey: Store.preimportKey) != nil
        hasBeforeClearSnapshot = defaults.object(forKey: Store.beforeClearKey) != nil
    }

    // MARK: - Persistence

    /// v2.3.1: 暂停到期后自动回到 active；过期的免打扰截止日顺手清掉。
    /// 在加载、进入前台和渲染前调用，避免目标一直卡在「轻松休息中」。
    func endExpiredPauses() {
        let today = DayDate.todayStr()
        var s = state
        var changed = false
        for i in s.goals.indices {
            if s.goals[i].status == "paused", let until = s.goals[i].pausedUntil, until < today {
                s.goals[i].status = "active"
                s.goals[i].pausedUntil = nil
                changed = true
            }
            if let snooze = s.goals[i].snoozeUntil, snooze < today {
                s.goals[i].snoozeUntil = nil
                changed = true
            }
        }
        if changed { state = s }
    }

    // MARK: - Persistence (v2.3.4: debounced + async)

    /// 连续修改时（如连点挑战格、切目标、记多笔）合并 200ms 内的写盘。
    /// v2.3.5：去抖到点后也交给后台串行队列写盘，主线程不再在 200ms 后同步跑 JSONEncoder。
    private func schedulePersist() {
        pendingState = state
        persistTask?.cancel()
        persistTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 200_000_000)
            guard !Task.isCancelled, let self else { return }
            self.flushPendingSync(blocking: false)
        }
    }

    /// 把待写状态写回 UserDefaults。
    /// - Parameter blocking: true 时在当前线程同步写（仅进后台 / 即将被挂起时用，保证不丢数据）；
    ///   默认 false 时交给 Store.ioQueue，主线程不碰 JSONEncoder / UserDefaults。
    func flushPendingSync(blocking: Bool = false) {
        persistTask?.cancel()
        persistTask = nil
        let snapshot = pendingState
        pendingState = nil
        if blocking {
            // 必须走串行 ioQueue 同步执行：直接在主线程写会绕过队列里尚未执行的
            // 旧快照写入，旧账随后落盘覆盖新账；同时排空队列保证挂起前全部写完。
            var writeOK = true
            Store.ioQueue.sync {
                if let snapshot = snapshot {
                    writeOK = Store.writeState(snapshot)
                }
            }
            if !writeOK {
                showToast("数据保存失败，请先导出一份备份", duration: 4)
            }
        } else if let snapshot = snapshot {
            Store.ioQueue.async {
                Store.writeState(snapshot)
            }
        }
        // 即使没有待写账本（去抖已消费），进后台也要把小组件快照同步出去，
        // 否则 500ms 去抖任务在挂起后可能永远不执行，小组件停留在旧账。
        syncWidgetSnapshot(immediate: blocking)
    }

    @discardableResult
    nonisolated static func writeState(_ snapshot: LedgerStateV2) -> Bool {
        guard let data = try? JSONEncoder().encode(snapshot) else { return false }
        UserDefaults.standard.set(data, forKey: "saving-ledger-v2")
        return true
    }

    /// 后台串行队列写盘（不阻塞主线程）；仅在需要时使用。
    private func persist() {
        let snapshot = state
        Store.ioQueue.async {
            Store.writeState(snapshot)
        }
        syncWidgetSnapshot()
    }

    // MARK: - Goal lookups

    var activeGoals: [Goal] { state.goals.filter { !$0.archived } }
    var archivedGoals: [Goal] { state.goals.filter { $0.archived } }

    func goal(_ id: String) -> Goal? {
        state.goals.first { $0.id == id }
    }

    var currentGoal: Goal? {
        if let g = state.goals.first(where: { $0.id == state.activeGoalId && !$0.archived }) {
            return g
        }
        return activeGoals.first
    }

    func goalName(_ id: String) -> String {
        goal(id)?.name ?? "未关联目标"
    }

    private func currentGoal(in s: LedgerStateV2) -> Goal? {
        if let g = s.goals.first(where: { $0.id == s.activeGoalId && !$0.archived }) { return g }
        return s.goals.first(where: { !$0.archived })
    }

    func saved(for g: Goal) -> Double {
        LedgerStateV2.saved(of: g, in: state.records)
    }

    var totalActiveSaved: Double {
        Money.round2(activeGoals.reduce(0) { $0 + saved(for: $1) })
    }

    var totalTargetActive: Double {
        Money.round2(activeGoals.reduce(0) { $0 + max(0, $1.target) })
    }

    var totalNet: Double {
        Money.round2(state.records.reduce(0) { $0 + ($1.isOut ? -$1.amount : $1.amount) })
    }

    var monthNetNow: Double {
        let today = DayDate.todayStr()
        let key = String(today.prefix(7))
        var s = 0.0
        for r in state.records where String(r.date.prefix(7)) == key && r.date <= today {
            s += r.isOut ? -r.amount : r.amount
        }
        return Money.round2(s)
    }

    var weekDepositNow: Double {
        let start = DayDate.weekStartStr()
        let today = DayDate.todayStr()
        var s = 0.0
        for r in state.records where !r.isOut && r.date >= start && r.date <= today {
            s += r.amount
        }
        return Money.round2(s)
    }

    var weekExpenseNow: Double {
        let p = ExpenseAnalytics.period(scope: "week")
        return ExpenseAnalytics.sum(ExpenseAnalytics.inRange(state.expenses, start: p.start, end: p.end))
    }

    var monthExpenseNow: Double {
        let p = ExpenseAnalytics.period(scope: "month")
        return ExpenseAnalytics.sum(ExpenseAnalytics.inRange(state.expenses, start: p.start, end: p.end))
    }

    var streakDays: Int {
        var set = Set<String>()
        for r in state.records where !r.isOut {
            if !r.date.isEmpty { set.insert(r.date) }
        }
        var d = Date()
        let cal = DayDate.calendar
        if !set.contains(DayDate.string(from: d)) {
            d = cal.date(byAdding: .day, value: -1, to: d) ?? d
        }
        var n = 0
        while set.contains(DayDate.string(from: d)) && n < 3650 {
            n += 1
            d = cal.date(byAdding: .day, value: -1, to: d) ?? d
        }
        return n
    }

    var firstRecordDateText: String {
        // v2.4.6：取最小值即可，不再为一行文字整表排序
        guard let first = state.records.map({ $0.date }).filter({ !$0.isEmpty }).min() else { return "—" }
        return DayDate.mdLabel(first) + "开始"
    }

    /// Mirrors the web app's `etaFor`: estimated completion date from the recent savings pace.
    func etaText(for g: Goal?) -> String {
        guard let g = g else { return "—" }
        let target = g.target
        let savedAmount = saved(for: g)
        if target > 0 && savedAmount >= target { return "已达成" }
        if target <= 0 { return "—" }
        let rem = target - savedAmount
        let today = DayDate.todayStr()
        let gDates = state.records.filter { $0.goalId == g.id }
            .map { $0.date }.filter { !$0.isEmpty && $0 <= today }.sorted()
        var windowDays = 30
        if let first = gDates.first, let elapsed = DayDate.daysBetween(first, today) {
            windowDays = min(30, max(1, elapsed + 1))
        }
        let cal = DayDate.calendar
        let cutoffDate = cal.date(byAdding: .day, value: -(windowDays - 1), to: Date()) ?? Date()
        let cutoffStr = DayDate.string(from: cutoffDate)
        var net = 0.0
        for r in state.records where r.goalId == g.id && r.date >= cutoffStr && r.date <= today {
            net += r.isOut ? -r.amount : r.amount
        }
        let perDay = net / Double(windowDays)
        if perDay <= 0.01 { return "—" }
        let daysRaw = ceil(rem / perDay)
        if !daysRaw.isFinite || daysRaw > 3650 { return "—" }
        let days = Int(daysRaw)
        let etaDate = cal.date(byAdding: .day, value: days, to: Date()) ?? Date()
        return DayDate.slashString(from: etaDate)
    }

    // MARK: - Draft & records

    func setDraftType(_ t: String) {
        draft.type = t == "out" ? "out" : "in"
        let cats = LedgerCats.forType(draft.type)
        if !cats.contains(draft.category) {
            draft.category = cats.first ?? "其他"
        }
    }

    func resetDraft() {
        draft.amount = ""
        draft.note = ""
        draft.date = Date()
        draft.goalId = state.activeGoalId
        let cats = LedgerCats.forType(draft.type)
        if !cats.contains(draft.category) {
            draft.category = cats.first ?? "其他"
        }
        voicePreview = nil
    }

    // MARK: - v2.2 Record mode & expense draft

    func setRecordMode(_ mode: String) {
        let m = (mode == "out" || mode == "expense") ? mode : "in"
        recordMode = m
        voicePreview = nil
        if m == "expense" {
            if !LedgerExpenseCats.categories.contains(expenseDraft.category) {
                expenseDraft.category = "餐饮"
                expenseDraft.necessity = LedgerExpenseCats.defaultNecessity("餐饮")
            }
        } else {
            draft.type = m
            let cats = LedgerCats.forType(m)
            if !cats.contains(draft.category) {
                draft.category = cats.first ?? "其他"
            }
        }
    }

    func resetExpenseDraft(keepCategory: Bool = true) {
        expenseDraft.amount = ""
        expenseDraft.note = ""
        expenseDraft.date = Date()
        if !keepCategory {
            expenseDraft.category = "餐饮"
            expenseDraft.necessity = LedgerExpenseCats.defaultNecessity("餐饮")
        }
        voicePreview = nil
    }

    @discardableResult
    func addExpense(amount: Double, category: String, necessity: String, dateStr: String, note: String) -> Bool {
        guard amount.isFinite, abs(amount) <= Money.maxAmount else {
            showToast("金额太大了，检查一下")
            return false
        }
        let amt = Money.round2(amount)
        guard amt > 0 else {
            showToast("先填一个金额")
            return false
        }
        let cleanDate = DayDate.isValid(dateStr) ? dateStr : DayDate.todayStr()
        let cleanCat = category.isEmpty ? "其他" : category
        let cleanNec = LedgerExpenseCats.necessityKeys.contains(necessity) ? necessity : LedgerExpenseCats.defaultNecessity(cleanCat)
        let cleanNote = String(note.trimmingCharacters(in: .whitespacesAndNewlines).prefix(30))
        let item = Expense(id: UUID().uuidString, amount: amt, category: String(cleanCat.prefix(20)), necessity: cleanNec, date: cleanDate, note: cleanNote, createdAt: ISODate.nowString())
        var s = state
        s.expenses.append(item)
        state = s
        voicePreview = nil
        showToast("已记下支出 " + Money.s(amt))
        return true
    }

    @discardableResult
    func submitExpenseDraft() -> Bool {
        let amt = Double(expenseDraft.amount.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0
        let ok = addExpense(amount: amt, category: expenseDraft.category, necessity: expenseDraft.necessity, dateStr: DayDate.string(from: expenseDraft.date), note: expenseDraft.note)
        if ok { resetExpenseDraft() }
        return ok
    }

    @discardableResult
    func submitRecordForm() -> Bool {
        if recordMode == "expense" { return submitExpenseDraft() }
        let ok = submitDraft()
        if ok { voicePreview = nil }
        return ok
    }

    func updateExpense(_ e: Expense) {
        guard let idx = state.expenses.firstIndex(where: { $0.id == e.id }) else { return }
        var s = state
        var clean = e
        clean.amount = Money.round2(max(0, e.amount))
        guard clean.amount > 0 else {
            showToast("金额至少 ¥0.01")
            return
        }
        clean.note = String(e.note.trimmingCharacters(in: .whitespacesAndNewlines).prefix(30))
        if !DayDate.isValid(clean.date) { clean.date = DayDate.todayStr() }
        if !LedgerExpenseCats.necessityKeys.contains(clean.necessity) {
            clean.necessity = LedgerExpenseCats.defaultNecessity(clean.category)
        }
        s.expenses[idx] = clean
        state = s
        showToast("已保存")
    }

    func deleteExpense(_ id: String) {
        guard let idx = state.expenses.firstIndex(where: { $0.id == id }) else { return }
        var s = state
        let item = s.expenses.remove(at: idx)
        state = s
        showToast("已删除 1 笔支出", actionLabel: "撤回", duration: 5.0) { [weak self] in
            guard let self else { return }
            var cur = self.state
            let pos = min(max(0, idx), cur.expenses.count)
            cur.expenses.insert(item, at: pos)
            self.state = cur
            self.showToast("已恢复")
        }
    }

    func setMonthlyExpenseBudget(_ value: Double?) {
        if let v = value, !v.isFinite || v > Money.maxAmount || (v > 0 && v < 0.01) {
            showToast("预算要在 ¥0.01 到一万亿之间")
            return
        }
        var s = state
        if let v = value, v > 0 {
            s.monthlyExpenseBudget = Money.round2(v)
            state = s
            showToast("每月预算已设为 " + Money.s(v))
        } else {
            s.monthlyExpenseBudget = nil
            state = s
            showToast("已取消每月预算")
        }
    }

    func applyVoiceResult(_ res: VoiceParseResult) {
        guard res.ok else { return }
        voicePreview = res
        let parsedDate = DayDate.parse(res.date) ?? Date()
        if res.kind == "expense" {
            recordMode = "expense"
            expenseDraft = ExpenseDraft(amount: Money.plain(res.amount),
                                        category: res.category,
                                        necessity: res.necessity ?? LedgerExpenseCats.defaultNecessity(res.category),
                                        date: parsedDate,
                                        note: res.note)
        } else if res.kind == "deposit" {
            recordMode = "in"
            draft.type = "in"
            draft.amount = Money.plain(res.amount)
            draft.category = LedgerCats.income.contains(res.category) ? res.category : "其他"
            draft.date = parsedDate
            draft.note = res.note
            draft.goalId = state.activeGoalId
        } else {
            recordMode = "out"
            draft.type = "out"
            draft.amount = Money.plain(res.amount)
            draft.category = LedgerCats.expense.contains(res.category) ? res.category : "临时周转"
            draft.date = parsedDate
            draft.note = res.note
            draft.goalId = state.activeGoalId
        }
    }

    func dismissVoicePreview() {
        voicePreview = nil
    }

    func analysisCoolDown(expenseId: String, fallback: ExpenseTopItem?) {
        var chosen: Expense? = state.expenses.first { $0.id == expenseId }
        if chosen == nil, let f = fallback { chosen = state.expenses.first { $0.id == f.id } }
        guard let e = chosen else {
            showToast("这个周期没有可省项")
            return
        }
        let title = String((e.note.isEmpty ? e.category : e.note).prefix(20))
        _ = addCooldownItem(title: title, amount: e.amount, hours: 24, goalId: currentGoal?.id ?? "")
    }

    @discardableResult
    func transferSavings(_ amount: Double) -> Bool {
        let amt = Money.round2(amount)
        guard amt > 0 else { return false }
        guard let g = currentGoal else {
            showToast("先在「我的」里建一个目标")
            return false
        }
        return addRecord(type: "in", amount: amt, note: "砍掉可省项转存", category: "省下消费", goalId: g.id, dateStr: DayDate.todayStr())
    }

    func makeExpenseCSV() -> String {
        let rows = state.expenses.sorted { a, b in
            a.date != b.date ? a.date < b.date : a.createdAt < b.createdAt
        }
        var lines = ["日期,分类,属性,金额,备注"]
        for e in rows {
            let cells = [e.date, e.category, LedgerExpenseCats.necessityShort(e.necessity), Money.plain(e.amount), e.note]
            lines.append(cells.map(Store.csvCell).joined(separator: ","))
        }
        return "\u{FEFF}" + lines.joined(separator: "\r\n")
    }

    func switchActiveGoal(_ id: String) {
        guard let g = goal(id), !g.archived else { return }
        var s = state
        s.activeGoalId = id
        state = s
        draft.goalId = id
    }

    private static func atMs(for dateStr: String) -> Double {
        if dateStr == DayDate.todayStr() { return DayDate.nowMs() }
        return DayDate.noonMs(dateStr)
    }

    @discardableResult
    func addRecord(type: String, amount: Double, note: String, category: String, goalId: String, dateStr: String) -> Bool {
        guard amount.isFinite, abs(amount) <= Money.maxAmount else {
            showToast("金额太大了，检查一下")
            return false
        }
        let amt = Money.round2(abs(amount))
        guard amt > 0 else {
            showToast("先填一个金额")
            return false
        }
        guard let g = goal(goalId) ?? currentGoal else {
            showToast("先在「我的」里建一个目标")
            return false
        }
        guard !g.archived else {
            showToast("「\(g.name)」已归档，先恢复再记账")
            return false
        }
        let kind = type == "out" ? "out" : "in"
        let before = saved(for: g)
        if kind == "out" && amt > before + 0.005 {
            showToast("「\(g.name)」只存了 \(Money.s(before))，取不了这么多")
            return false
        }
        let cleanDate = DayDate.isValid(dateStr) ? dateStr : DayDate.todayStr()
        let cleanNote = String(note.trimmingCharacters(in: .whitespacesAndNewlines).prefix(30))
        let cleanCategory = category.isEmpty ? (kind == "out" ? "调整" : "其他") : category
        let rec = LedgerRecord(id: UUID().uuidString,
                               type: kind,
                               amount: amt,
                               note: cleanNote,
                               category: cleanCategory,
                               goalId: g.id,
                               date: cleanDate,
                               at: Store.atMs(for: cleanDate))
        var s = state
        s.records.append(rec)
        state = s
        showToast(kind == "out" ? "已取出 \(Money.s(amt))" : "已存入 \(Money.s(amt))")
        if kind == "in" {
            let after = before + amt
            Haptics.impact(.light)
            if g.target > 0 && before < g.target && after >= g.target {
                celebrate(g.name, goal: g)
            }
        }
        return true
    }

    @discardableResult
    func submitDraft() -> Bool {
        let amt = Double(draft.amount.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0
        let goalId = draft.goalId.isEmpty ? (currentGoal?.id ?? "") : draft.goalId
        let ok = addRecord(type: draft.type,
                           amount: amt,
                           note: draft.note,
                           category: draft.category,
                           goalId: goalId,
                           dateStr: DayDate.string(from: draft.date))
        if ok { resetDraft() }
        return ok
    }

    /// 返回 true 表示已保存；被拒绝时返回 false，调用方不要关掉编辑页。
    @discardableResult
    func updateRecord(_ rec: LedgerRecord) -> Bool {
        guard let idx = state.records.firstIndex(where: { $0.id == rec.id }) else { return false }
        var clean = rec
        clean.amount = Money.round2(abs(rec.amount))
        guard clean.amount > 0 else {
            showToast("金额至少 ¥0.01")
            return false
        }
        // 不许把记录移进已归档目标（与 addRecord 口径一致）；原本就在该目标的编辑不受影响
        if clean.goalId != state.records[idx].goalId, let g = goal(clean.goalId), g.archived {
            showToast("「\(g.name)」已归档，先恢复再移入")
            return false
        }
        var s = state
        s.records[idx] = clean
        // 与 addRecord 的取出限制同口径：改完后涉及的目标余额不能比改之前更负
        // （把存入改成取出、改大金额、换目标都可能让余额变成负数）
        let oldGoalId = state.records[idx].goalId
        var touched = [oldGoalId]
        if clean.goalId != oldGoalId { touched.append(clean.goalId) }
        for gid in touched {
            guard let g = goal(gid) else { continue }
            let before = LedgerStateV2.saved(of: g, in: state.records)
            let after = LedgerStateV2.saved(of: g, in: s.records)
            if after < -0.005 && after < before - 0.005 {
                showToast("改完后「\(g.name)」会变成负数，请先调整金额或类型")
                return false
            }
        }
        state = s
        showToast("已保存")
        return true
    }

    func deleteRecord(_ id: String) {
        guard let idx = state.records.firstIndex(where: { $0.id == id }) else { return }
        var s = state
        let rec = s.records.remove(at: idx)
        state = s
        showToast("已删除 1 条记录", actionLabel: "撤回", duration: 5.0) { [weak self] in
            guard let self else { return }
            var cur = self.state
            let pos = min(max(0, idx), cur.records.count)
            cur.records.insert(rec, at: pos)
            self.state = cur
            self.showToast("已恢复")
        }
    }

    // MARK: - Goals

    func createGoal(name: String, emoji: String, target: Double, deadline: String, initial: Double, rhythm: String = "flexible", rhythmAmount: Double? = nil, accent: String = "mint", paused: Bool = false, carryFromGoalId: String? = nil) {
        let cleanName = String((name.isEmpty ? "存钱目标" : name).prefix(20))
        var g = Goal(id: UUID().uuidString,
                     name: cleanName,
                     emoji: emoji.isEmpty ? "🌱" : emoji,
                     target: max(0, Money.round2(target)),
                     deadline: DayDate.isValid(deadline) ? deadline : "",
                     initial: max(0, Money.round2(initial)),
                     createdAt: DayDate.nowMs(),
                     archived: false)
        g.rhythm = GoalMeta.normalizeRhythm(rhythm)
        if let ra = rhythmAmount, ra.isFinite, ra > 0 { g.rhythmAmount = Money.round2(ra) }
        g.accent = GoalMeta.normalizeAccent(accent)
        g.status = paused ? "paused" : "active"
        if paused { g.pausedUntil = DayDate.string(from: DayDate.addDays(7, from: Date())) }
        var s = state
        s.goals.append(g)
        // 接力结转：在新目标真正创建的这一刻才从旧目标扣掉溢出部分（记一笔取出），
        // 避免旧目标已存与新目标初始金额重复计算；取消创建则不扣。
        // 扣减额以旧目标当前溢出为上限，重复结转不会重复扣。
        if let fromId = carryFromGoalId, initial > 0,
           let from = s.goals.first(where: { $0.id == fromId }) {
            let overflow = Money.round2(max(0, LedgerStateV2.saved(of: from, in: s.records) - from.target))
            let carry = min(Money.round2(initial), overflow)
            if carry > 0 {
                s.records.append(LedgerRecord(id: UUID().uuidString, type: "out", amount: carry,
                                              note: "溢出结转到新目标", category: "调整",
                                              goalId: fromId, date: DayDate.todayStr(), at: DayDate.nowMs()))
            }
        }
        s.activeGoalId = g.id
        state = s
        draft.goalId = g.id
        Haptics.notify(.success)
        showToast("目标已创建")
    }

    func updateGoal(_ g: Goal) {
        guard let idx = state.goals.firstIndex(where: { $0.id == g.id }) else { return }
        var clean = g
        clean.target = max(0, Money.round2(g.target))
        clean.initial = max(0, Money.round2(g.initial))
        if let ra = g.rhythmAmount {
            clean.rhythmAmount = ra.isFinite && ra > 0 ? Money.round2(ra) : nil
        }
        let before = saved(for: state.goals[idx])
        var s = state
        s.goals[idx] = clean
        state = s
        showToast("目标已更新")
        let after = saved(for: clean)
        if before < clean.target && after >= clean.target {
            celebrate(clean.name)
        }
    }

    func archiveGoal(_ id: String) {
        guard let idx = state.goals.firstIndex(where: { $0.id == id }) else { return }
        let name = state.goals[idx].name
        var s = state
        s.goals[idx].archived = true
        if s.activeGoalId == id {
            s.activeGoalId = s.goals.first(where: { !$0.archived })?.id ?? ""
        }
        state = s
        draft.goalId = s.activeGoalId
        showToast("已归档「\(name)」")
    }

    func unarchiveGoal(_ id: String) {
        guard let idx = state.goals.firstIndex(where: { $0.id == id }) else { return }
        let name = state.goals[idx].name
        var s = state
        s.goals[idx].archived = false
        if s.activeGoalId.isEmpty { s.activeGoalId = id }
        state = s
        if draft.goalId.isEmpty { draft.goalId = s.activeGoalId }
        showToast("已恢复「\(name)」")
    }

    /// 解除挑战打卡与已删除记录的关联（保留打卡标记本身）。
    private func pruneChallengeLinks(in s: inout LedgerStateV2) {
        let ids = Set(s.records.map { $0.id })
        for k in Array(s.challenges.w52.done.keys) {
            if let rid = s.challenges.w52.done[k], !rid.isEmpty, !ids.contains(rid) {
                s.challenges.w52.done[k] = ""
            }
        }
        for k in Array(s.challenges.d365.done.keys) {
            if let rid = s.challenges.d365.done[k], !rid.isEmpty, !ids.contains(rid) {
                s.challenges.d365.done[k] = ""
            }
        }
    }

    func deleteGoal(_ id: String) {
        guard let idx = state.goals.firstIndex(where: { $0.id == id }) else { return }
        let name = state.goals[idx].name
        var s = state
        s.goals.remove(at: idx)
        let before = s.records.count
        s.records.removeAll { $0.goalId == id }
        s.recurringPlans.removeAll { $0.goalId == id }
        for i in s.cooldownItems.indices where s.cooldownItems[i].goalId == id {
            s.cooldownItems[i].goalId = nil
        }
        let removed = before - s.records.count
        pruneChallengeLinks(in: &s)
        if s.activeGoalId == id {
            s.activeGoalId = s.goals.first(where: { !$0.archived })?.id ?? s.goals.first?.id ?? ""
        }
        state = s
        draft.goalId = s.activeGoalId
        showToast("已删除「\(name)」和 \(removed) 条记录")
    }

    func resetGoalProgress(_ id: String) {
        guard let idx = state.goals.firstIndex(where: { $0.id == id }) else { return }
        let name = state.goals[idx].name
        var s = state
        s.goals[idx].initial = 0
        s.records.removeAll { $0.goalId == id }
        pruneChallengeLinks(in: &s)
        state = s
        showToast("已重置「\(name)」")
    }

    func recordCount(forGoal id: String) -> Int {
        state.records.filter { $0.goalId == id }.count
    }

    // MARK: - Quick presets

    func saveQuickAmounts(_ values: [Double]) {
        let vals = values.map { Money.round2($0) }.filter { $0.isFinite && $0 > 0 }
        guard !vals.isEmpty else {
            showToast("至少填一个大于 0 的金额")
            return
        }
        var s = state
        s.settings.quick = Array(vals.prefix(6))
        state = s
        showToast("快捷金额已保存")
    }

    // MARK: - Challenges

    var weeksDone: [Int] {
        state.challenges.w52.done.keys.compactMap { Int($0) }.filter { (1...52).contains($0) }.sorted()
    }

    var w52Total: Double {
        Double(weeksDone.reduce(0) { $0 + $1 * 10 })
    }

    var daysDone: [Int] {
        state.challenges.d365.done.keys.compactMap { Int($0) }.filter { (1...365).contains($0) }.sorted()
    }

    var d365Total: Double {
        Double(daysDone.reduce(0, +))
    }

    var todayPick: Int? {
        state.challenges.d365.picks[DayDate.todayStr()]
    }

    func isDayDone(_ n: Int) -> Bool {
        state.challenges.d365.done[String(n)] != nil
    }

    func isWeekDone(_ w: Int) -> Bool {
        state.challenges.w52.done[String(w)] != nil
    }

    func setAutoRecordChallenge(_ on: Bool) {
        var s = state
        s.settings.autoRecordChallenge = on
        state = s
        showToast(on ? "打卡会自动记入账本" : "打卡不再自动记账")
    }

    func toggleWeek(_ w: Int) {
        guard (1...52).contains(w) else { return }
        let key = String(w)
        var s = state
        if let rid = s.challenges.w52.done[key] {
            if !rid.isEmpty { s.records.removeAll { $0.id == rid } }
            s.challenges.w52.done.removeValue(forKey: key)
            state = s
            showToast("已取消第 \(w) 周")
            return
        }
        var rid = ""
        if s.settings.autoRecordChallenge, let g = currentGoal(in: s) {
            let newId = UUID().uuidString
            rid = newId
            s.records.append(LedgerRecord(id: newId,
                                          type: "in",
                                          amount: Double(w * 10),
                                          note: "52周存钱 · 第\(w)周",
                                          category: "挑战打卡",
                                          goalId: g.id,
                                          date: DayDate.todayStr(),
                                          at: DayDate.nowMs()))
        }
        s.challenges.w52.done[key] = rid
        state = s
        showToast("第 \(w) 周 ¥\(w * 10) 已打卡" + (rid.isEmpty ? "" : "，已记入账本"))
    }

    func toggle365(_ n: Int) {
        guard (1...365).contains(n) else { return }
        let key = String(n)
        var s = state
        if let rid = s.challenges.d365.done[key] {
            if !rid.isEmpty { s.records.removeAll { $0.id == rid } }
            s.challenges.d365.done.removeValue(forKey: key)
            state = s
            showToast("已取消 #\(n)")
            return
        }
        var rid = ""
        if s.settings.autoRecordChallenge, let g = currentGoal(in: s) {
            let newId = UUID().uuidString
            rid = newId
            s.records.append(LedgerRecord(id: newId,
                                          type: "in",
                                          amount: Double(n),
                                          note: "365天存钱 · #\(n)",
                                          category: "挑战打卡",
                                          goalId: g.id,
                                          date: DayDate.todayStr(),
                                          at: DayDate.nowMs()))
        }
        s.challenges.d365.done[key] = rid
        let today = DayDate.todayStr()
        if s.challenges.d365.picks[today] == n {
            s.challenges.d365.picks.removeValue(forKey: today)
        }
        state = s
        showToast("#\(n) · ¥\(n) 已存下" + (rid.isEmpty ? "" : "，已记入账本"))
    }

    func pick365() {
        let range = state.challenges.d365.range
        let lo = range.first ?? 1
        let hi = range.last ?? 365
        var pool: [Int] = []
        if lo <= hi {
            for i in lo...hi where state.challenges.d365.done[String(i)] == nil {
                pool.append(i)
            }
        }
        guard let n = pool.randomElement() else {
            showToast("这个范围已经全部存完 🎉")
            return
        }
        var s = state
        s.challenges.d365.picks[DayDate.todayStr()] = n
        state = s
        showToast("今天抽到 ¥\(n)")
    }

    func apply365Range(lo rawLo: Int, hi rawHi: Int) {
        var lo = min(365, max(1, rawLo))
        var hi = min(365, max(1, rawHi))
        if lo > hi { swap(&lo, &hi) }
        var s = state
        s.challenges.d365.range = [lo, hi]
        state = s
        showToast("抽取范围已改为 \(lo)–\(hi)")
    }

    func resetChallenge52() {
        var s = state
        s.challenges.w52.done = [:]
        state = s
        showToast("已重置挑战")
    }

    func resetChallenge365() {
        var s = state
        s.challenges.d365.done = [:]
        s.challenges.d365.picks = [:]
        state = s
        showToast("已重置挑战")
    }

    // MARK: - v2.1 Recurring plans

    var duePlans: [RecurringPlan] {
        state.recurringPlans.filter { PlanPeriod.isDue($0) }
    }

    func planIsDue(_ p: RecurringPlan) -> Bool {
        PlanPeriod.isDue(p)
    }

    func plan(_ id: String) -> RecurringPlan? {
        state.recurringPlans.first { $0.id == id }
    }

    @discardableResult
    func upsertPlan(_ plan: RecurringPlan) -> Bool {
        let rawTitle = plan.title.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanTitle = String((rawTitle.isEmpty ? "定投计划" : rawTitle).prefix(20))
        guard plan.amount.isFinite, abs(plan.amount) <= Money.maxAmount else {
            showToast("金额太大了，检查一下")
            return false
        }
        let amt = Money.round2(plan.amount)
        guard amt > 0 else {
            showToast("金额要大于 0")
            return false
        }
        var p = plan
        p.title = cleanTitle
        p.amount = amt
        let freq = plan.frequency == "monthly" ? "monthly" : "weekly"
        p.frequency = freq
        if freq == "monthly" {
            p.dayOfMonth = min(28, max(1, plan.dayOfMonth ?? 1))
            p.dayOfWeek = nil
        } else {
            p.dayOfWeek = min(7, max(1, plan.dayOfWeek ?? 5))
            p.dayOfMonth = nil
        }
        let rawCat = (plan.category ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        p.category = String((rawCat.isEmpty ? "工资结余" : rawCat).prefix(20))
        if p.goalId.isEmpty || goal(p.goalId) == nil {
            p.goalId = currentGoal?.id ?? state.goals.first(where: { !$0.archived })?.id ?? state.goals.first?.id ?? ""
        }
        var s = state
        if let idx = s.recurringPlans.firstIndex(where: { $0.id == p.id }) {
            let old = s.recurringPlans[idx]
            // 改了周期且旧周期本期已确认/跳过：把新周期本期也标记为已处理，
            // 否则周期键一变计划立刻再次到期，同一期可重复确认记账。
            if PlanPeriod.frequency(old) != PlanPeriod.frequency(p),
               old.lastConfirmedPeriod == PlanPeriod.periodKey(for: old) {
                p.lastConfirmedPeriod = PlanPeriod.periodKey(for: p)
            }
            s.recurringPlans[idx] = p
        } else {
            s.recurringPlans.append(p)
        }
        state = s
        showToast("定投计划已保存")
        return true
    }

    func togglePlanEnabled(_ id: String) {
        guard let idx = state.recurringPlans.firstIndex(where: { $0.id == id }) else { return }
        var s = state
        s.recurringPlans[idx].enabled.toggle()
        let on = s.recurringPlans[idx].enabled
        let title = s.recurringPlans[idx].title
        state = s
        showToast((on ? "已启用「" : "已暂停「") + title + "」")
    }

    func deletePlan(_ id: String) {
        guard let idx = state.recurringPlans.firstIndex(where: { $0.id == id }) else { return }
        let title = state.recurringPlans[idx].title
        var s = state
        s.recurringPlans.remove(at: idx)
        state = s
        showToast("已删除定投计划「\(title)」")
    }

    func confirmPlan(_ id: String) {
        guard let idx = state.recurringPlans.firstIndex(where: { $0.id == id }) else { return }
        let p = state.recurringPlans[idx]
        guard PlanPeriod.isDue(p) else {
            showToast("这个计划本期不用确认")
            return
        }
        guard let g = goal(p.goalId) ?? currentGoal else {
            showToast("先在「我的」里建一个目标")
            return
        }
        guard !g.archived else {
            showToast("「\(g.name)」已归档，恢复目标或改计划的存入目标后再确认")
            return
        }
        let amt = Money.round2(p.amount)
        let before = saved(for: g)
        let rawCat = (p.category ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let cat = rawCat.isEmpty ? "工资结余" : rawCat
        let rec = LedgerRecord(id: UUID().uuidString,
                               type: "in",
                               amount: amt,
                               note: String(p.title.prefix(30)),
                               category: cat,
                               goalId: g.id,
                               date: DayDate.todayStr(),
                               at: DayDate.nowMs())
        var s = state
        s.records.append(rec)
        s.recurringPlans[idx].lastConfirmedPeriod = PlanPeriod.periodKey(for: p)
        state = s
        showToast("已存入 \(Money.s(amt)) · \(p.title)")
        let target = g.target
        let after = before + amt
        if target > 0 && before < target && after >= target {
            celebrate(g.name, goal: g)
        }
    }

    func skipPlan(_ id: String) {
        guard let idx = state.recurringPlans.firstIndex(where: { $0.id == id }) else { return }
        let p = state.recurringPlans[idx]
        var s = state
        s.recurringPlans[idx].lastConfirmedPeriod = PlanPeriod.periodKey(for: p)
        state = s
        showToast("已跳过本期「\(p.title)」")
    }

    // MARK: - v2.1 Cooldown pool

    var activeCooldownItems: [CooldownItem] {
        state.cooldownItems.filter { $0.status == "active" }.sorted { a, b in
            let da = ISODate.parse(a.expiresAt) ?? Date.distantFuture
            let db = ISODate.parse(b.expiresAt) ?? Date.distantFuture
            return da < db
        }
    }

    var resolvedCooldownItems: [CooldownItem] {
        state.cooldownItems.filter { $0.status != "active" }.sorted { a, b in
            let da = ISODate.parse(a.resolvedAt ?? a.createdAt) ?? Date.distantPast
            let db = ISODate.parse(b.resolvedAt ?? b.createdAt) ?? Date.distantPast
            return da > db
        }
    }

    var cooldownSavedTotal: Double {
        Money.round2(state.cooldownItems.filter { $0.status == "saved" }.reduce(0) { $0 + $1.amount })
    }

    var cooldownSavedCount: Int {
        state.cooldownItems.filter { $0.status == "saved" }.count
    }

    var cooldownBoughtCount: Int {
        state.cooldownItems.filter { $0.status == "bought" }.count
    }

    @discardableResult
    func addCooldownItem(title: String, amount: Double, hours: Int, goalId: String) -> Bool {
        let rawTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !rawTitle.isEmpty else {
            showToast("先写下想买什么")
            return false
        }
        let cleanTitle = String(rawTitle.prefix(20))
        guard amount.isFinite, abs(amount) <= Money.maxAmount else {
            showToast("价格太大了，检查一下")
            return false
        }
        let amt = Money.round2(abs(amount))
        guard amt > 0 else {
            showToast("先填一个大于 0 的价格")
            return false
        }
        let h = [12, 24, 72].contains(hours) ? hours : 24
        var gid: String? = nil
        if let g = goal(goalId), !g.archived {
            gid = goalId
        } else {
            gid = currentGoal?.id
        }
        let now = Date()
        let item = CooldownItem(id: UUID().uuidString,
                                title: cleanTitle,
                                amount: amt,
                                goalId: gid,
                                hours: h,
                                createdAt: ISODate.string(from: now),
                                expiresAt: ISODate.string(from: now.addingTimeInterval(Double(h) * 3600)),
                                status: "active",
                                resolvedAt: nil)
        var s = state
        s.cooldownItems.append(item)
        state = s
        showToast("已放进冷静池，\(h) 小时后再决定")
        return true
    }

    func saveCooldown(_ id: String) {
        guard let idx = state.cooldownItems.firstIndex(where: { $0.id == id }) else { return }
        let c = state.cooldownItems[idx]
        guard c.status == "active" else { return }
        var chosen: Goal? = nil
        if let gid = c.goalId, let found = goal(gid), !found.archived {
            chosen = found
        } else {
            // 原目标已归档时转存到当前目标，避免钱进活跃总额看不见的目标
            chosen = currentGoal
        }
        guard let g = chosen else {
            showToast("先在「我的」里建一个目标再转存")
            return
        }
        let amt = Money.round2(c.amount)
        let before = saved(for: g)
        let note = String(("冷静池省下：" + c.title).prefix(30))
        let rec = LedgerRecord(id: UUID().uuidString,
                               type: "in",
                               amount: amt,
                               note: note,
                               category: "省下消费",
                               goalId: g.id,
                               date: DayDate.todayStr(),
                               at: DayDate.nowMs())
        var s = state
        s.records.append(rec)
        s.cooldownItems[idx].status = "saved"
        s.cooldownItems[idx].resolvedAt = ISODate.nowString()
        state = s
        showToast("忍住了！已转存 \(Money.s(amt))")
        let target = g.target
        let after = before + amt
        if target > 0 && before < target && after >= target {
            celebrate(g.name, goal: g)
        }
    }

    func buyCooldown(_ id: String) {
        guard let idx = state.cooldownItems.firstIndex(where: { $0.id == id }) else { return }
        guard state.cooldownItems[idx].status == "active" else { return }
        var s = state
        s.cooldownItems[idx].status = "bought"
        s.cooldownItems[idx].resolvedAt = ISODate.nowString()
        state = s
        showToast("记下了 · 还是买了，下次再想想")
    }

    func deleteCooldown(_ id: String) {
        guard let idx = state.cooldownItems.firstIndex(where: { $0.id == id }) else { return }
        let title = state.cooldownItems[idx].title
        var s = state
        s.cooldownItems.remove(at: idx)
        state = s
        showToast("已删除「\(title)」")
    }

    // MARK: - Toast & celebration

    func showToast(_ text: String, actionLabel: String? = nil, duration: Double = 1.8, action: (() -> Void)? = nil) {
        toastTask?.cancel()
        toastAction = action
        let msg = ToastMessage(text: text, actionLabel: actionLabel, duration: duration)
        toast = msg
        let ns = UInt64(max(0.2, duration) * 1_000_000_000)
        toastTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: ns)
            guard !Task.isCancelled, let self else { return }
            if self.toast?.id == msg.id {
                self.toast = nil
                self.toastAction = nil
            }
        }
    }

    func performToastAction() {
        let action = toastAction
        toastTask?.cancel()
        toast = nil
        toastAction = nil
        action?()
    }

    func dismissToast() {
        toastTask?.cancel()
        toast = nil
        toastAction = nil
    }

    func celebrate(_ name: String, goal: Goal? = nil) {
        celebrationTask?.cancel()
        celebrating = name
        Haptics.notify(.success)
        showToast("🎉 「\(name)」达成啦")
        celebrationTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 2_600_000_000)
            guard !Task.isCancelled, let self else { return }
            self.celebrating = nil
        }
        if let g = goal, g.target > 0, saved(for: g) >= g.target, g.status != "completed" {
            Task { [weak self] in
                try? await Task.sleep(nanoseconds: 450_000_000)
                guard !Task.isCancelled, let self else { return }
                self.completingGoal = CompleteSheetTarget(id: g.id)
            }
        }
    }

    // MARK: - Export / Import / Clear

    func stateDictionary() -> [String: Any] {
        guard let data = try? JSONEncoder().encode(state),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return [:]
        }
        return obj
    }

    func makeExportJSON() -> Data? {
        let dict = stateDictionary()
        // 状态编码失败时宁可报错，也不要产出一份 data 为空的假备份
        guard !dict.isEmpty else { return nil }
        let payload: [String: Any] = [
            "app": "saving-ledger",
            "version": 2,
            "exportedAt": ISO8601DateFormatter().string(from: Date()),
            "data": dict
        ]
        return try? JSONSerialization.data(withJSONObject: payload, options: [.prettyPrinted, .sortedKeys])
    }

    func makeCSV() -> String {
        let rows = state.records.sorted { a, b in
            a.date != b.date ? a.date < b.date : a.at < b.at
        }
        var lines = ["日期,类型,金额,分类,目标,备注"]
        for r in rows {
            let typeText = r.isOut ? "取出" : "存入"
            let cells = [r.date, typeText, Money.plain(r.amount), r.category, goalName(r.goalId), r.note]
            lines.append(cells.map(Store.csvCell).joined(separator: ","))
        }
        return "\u{FEFF}" + lines.joined(separator: "\r\n")
    }

    static func csvCell(_ value: String) -> String {
        CSVSanitizer.cell(value)
    }

    func parseImport(data: Data) -> Result<LedgerStateV2, ImportError> {
        guard let any = try? JSONSerialization.jsonObject(with: data) else {
            return .failure(.invalidJSON)
        }
        let root = any as? [String: Any]
        let rawAny: Any
        if let wrapped = root?["data"], wrapped is [String: Any] {
            rawAny = wrapped
        } else {
            rawAny = any
        }
        guard let raw = rawAny as? [String: Any] else {
            return .failure(.badFormat)
        }
        let st: LedgerStateV2
        if !(raw["goals"] is [Any]), raw["goal"] is [String: Any], raw["records"] is [Any] {
            // Web v1 shape {goal: {...}, records: [...]}
            st = LedgerStateV2.migrateWebV1(raw)
        } else if !(raw["goals"] is [Any]), raw["goalName"] != nil, raw["records"] is [Any] {
            // Legacy iOS v1 JSON shape
            st = LedgerStateV2.migrateIOSV1JSON(raw)
        } else {
            guard raw["goals"] is [Any], raw["records"] is [Any] else {
                return .failure(.badFormat)
            }
            guard let normalized = LedgerStateV2.normalize(raw) else {
                return .failure(.badFormat)
            }
            st = normalized
        }
        if st.goals.isEmpty && st.records.isEmpty && st.expenses.isEmpty
            && st.recurringPlans.isEmpty && st.cooldownItems.isEmpty {
            return .failure(.empty)
        }
        return .success(st)
    }

    func confirmImport(_ st: LedgerStateV2) {
        guard let prev = try? JSONEncoder().encode(state) else {
            showToast("当前数据快照保存失败，已取消导入")
            return
        }
        UserDefaults.standard.set(prev, forKey: Store.preimportKey)
        refreshSnapshotFlags()
        state = st
        flushPendingSync(blocking: true)
        resetDraft()
        pendingImport = nil
        showToast("已导入 \(st.records.count) 笔记录")
    }

    func clearAllData() {
        guard let prev = try? JSONEncoder().encode(state) else {
            showToast("当前数据快照保存失败，已取消清空")
            return
        }
        UserDefaults.standard.set(prev, forKey: Store.beforeClearKey)
        refreshSnapshotFlags()
        state = LedgerStateV2.defaultState()
        flushPendingSync(blocking: true)
        resetDraft()
        pendingImport = nil
        showToast("已清空，重新开始")
    }

    /// 本机快照（导入前 / 清空前）是否存在，供「我的 → 数据」显示恢复入口。
    func hasSnapshot(key: String) -> Bool {
        UserDefaults.standard.object(forKey: key) != nil
    }

    /// 恢复本机快照。恢复前把当前数据写回同一快照位，恢复错了还能再点一次换回来。
    func restoreSnapshot(key: String) {
        guard let data = UserDefaults.standard.data(forKey: key),
              let any = try? JSONSerialization.jsonObject(with: data),
              let root = any as? [String: Any],
              root["goals"] is [Any], root["records"] is [Any],
              let st = LedgerStateV2.normalize(any) else {
            showToast("这份快照读不出来，没能恢复")
            return
        }
        guard let cur = try? JSONEncoder().encode(state) else {
            showToast("当前数据快照保存失败，已取消恢复")
            return
        }
        UserDefaults.standard.set(cur, forKey: key)
        refreshSnapshotFlags()
        state = st
        flushPendingSync(blocking: true)
        resetDraft()
        pendingImport = nil
        showToast("已恢复快照（\(st.records.count) 笔记录）")
    }

    var appVersionText: String {
        let short = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "2.4.9"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "20"
        return "v\(short) (\(build))"
    }
}

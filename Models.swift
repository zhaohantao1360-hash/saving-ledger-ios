import Foundation

// MARK: - v2 Data Model (aligned with saving-ledger-web v2 JSON schema)

struct Goal: Codable, Identifiable, Equatable {
    var id: String
    var name: String
    var emoji: String
    var target: Double
    var deadline: String   // "YYYY-MM-DD" or ""
    var initial: Double
    var createdAt: Double  // milliseconds since 1970
    var archived: Bool
    // v2.3 optional-with-default fields (JSON-compatible with saving-ledger-web v2.3)
    var rhythm: String = "flexible"      // "weekly" | "payday" | "flexible"
    var rhythmAmount: Double? = nil       // 每次按计划存多少
    var status: String = "active"         // "active" | "paused" | "completed"
    var pausedUntil: String? = nil        // "YYYY-MM-DD"
    var snoozeUntil: String? = nil        // "YYYY-MM-DD"
    var role: String = "goal"             // "goal" | "emergency"
    var accent: String = "mint"           // mint | sky | amber | violet | coral
}

extension Goal {
    enum CodingKeys: String, CodingKey {
        case id, name, emoji, target, deadline, initial, createdAt, archived
        case rhythm, rhythmAmount, status, pausedUntil, snoozeUntil, role, accent
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = ((try? c.decodeIfPresent(String.self, forKey: .id)) ?? nil) ?? UUID().uuidString
        name = ((try? c.decodeIfPresent(String.self, forKey: .name)) ?? nil) ?? "存钱目标"
        emoji = ((try? c.decodeIfPresent(String.self, forKey: .emoji)) ?? nil) ?? "🌱"
        target = ((try? c.decodeIfPresent(Double.self, forKey: .target)) ?? nil) ?? 0
        deadline = ((try? c.decodeIfPresent(String.self, forKey: .deadline)) ?? nil) ?? ""
        initial = ((try? c.decodeIfPresent(Double.self, forKey: .initial)) ?? nil) ?? 0
        createdAt = ((try? c.decodeIfPresent(Double.self, forKey: .createdAt)) ?? nil) ?? DayDate.nowMs()
        archived = ((try? c.decodeIfPresent(Bool.self, forKey: .archived)) ?? nil) ?? false
        rhythm = GoalMeta.normalizeRhythm((try? c.decodeIfPresent(String.self, forKey: .rhythm)) ?? nil)
        if let ra = (try? c.decodeIfPresent(Double.self, forKey: .rhythmAmount)) ?? nil, ra.isFinite, ra > 0 {
            rhythmAmount = Money.round2(ra)
        } else {
            rhythmAmount = nil
        }
        status = GoalMeta.normalizeStatus((try? c.decodeIfPresent(String.self, forKey: .status)) ?? nil)
        let pu = (try? c.decodeIfPresent(String.self, forKey: .pausedUntil)) ?? nil
        pausedUntil = (pu != nil && DayDate.isValid(pu!)) ? pu : nil
        let su = (try? c.decodeIfPresent(String.self, forKey: .snoozeUntil)) ?? nil
        snoozeUntil = (su != nil && DayDate.isValid(su!)) ? su : nil
        role = (((try? c.decodeIfPresent(String.self, forKey: .role)) ?? nil) == "emergency") ? "emergency" : "goal"
        accent = GoalMeta.normalizeAccent((try? c.decodeIfPresent(String.self, forKey: .accent)) ?? nil)
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(name, forKey: .name)
        try c.encode(emoji, forKey: .emoji)
        try c.encode(target, forKey: .target)
        try c.encode(deadline, forKey: .deadline)
        try c.encode(initial, forKey: .initial)
        try c.encode(createdAt, forKey: .createdAt)
        try c.encode(archived, forKey: .archived)
        try c.encode(rhythm, forKey: .rhythm)
        if let ra = rhythmAmount { try c.encode(ra, forKey: .rhythmAmount) }
        try c.encode(status, forKey: .status)
        if let pu = pausedUntil { try c.encode(pu, forKey: .pausedUntil) }
        if let su = snoozeUntil { try c.encode(su, forKey: .snoozeUntil) }
        try c.encode(role, forKey: .role)
        try c.encode(accent, forKey: .accent)
    }
}

// MARK: - v2.3 weekly review record

struct WeeklyReview: Codable, Equatable {
    var lastWeek: String      // ISO week key like "2026-W53"
    var lastAnswer: String    // "" | "easy" | "hard" | "missed" | "skipped"
    var answeredAt: String    // ISO8601 or ""
}

struct LedgerRecord: Codable, Identifiable, Equatable {
    var id: String
    var type: String       // "in" | "out"
    var amount: Double
    var note: String
    var category: String
    var goalId: String
    var date: String       // "YYYY-MM-DD"
    var at: Double         // milliseconds since 1970

    var isOut: Bool { type == "out" }
}

struct LedgerSettings: Codable, Equatable {
    var quick: [Double]
    var autoRecordChallenge: Bool
}

struct Challenge52: Codable, Equatable {
    var done: [String: String]  // week "1"..."52" -> linked record id or ""
}

struct Challenge365: Codable, Equatable {
    var done: [String: String]  // day number "1"..."365" -> linked record id or ""
    var picks: [String: Int]    // "YYYY-MM-DD" -> picked number
    var range: [Int]            // [lo, hi]
}

struct Challenges: Codable, Equatable {
    var w52: Challenge52
    var d365: Challenge365
}

struct LedgerMeta: Codable, Equatable {
    var createdAt: Double
    var migratedFromV1: Bool?
    var migratedAt: String?
}

// MARK: - v2.1 models (same JSON field names as saving-ledger-web v2.1)

struct RecurringPlan: Codable, Identifiable, Equatable {
    var id: String
    var goalId: String
    var title: String
    var amount: Double
    var frequency: String       // "weekly" | "monthly"
    var dayOfWeek: Int?         // 1 = 周一 … 7 = 周日（weekly 使用）
    var dayOfMonth: Int?        // 1…28（monthly 使用）
    var category: String?       // 缺省用「工资结余」
    var enabled: Bool
    var lastConfirmedPeriod: String? // 如 "2026-W53" 或 "2026-12"
    var createdAt: String        // ISO8601
}

struct CooldownItem: Codable, Identifiable, Equatable {
    var id: String
    var title: String
    var amount: Double
    var goalId: String?          // nil = 转存到当前选中目标
    var hours: Int               // 12 / 24 / 72
    var createdAt: String        // ISO8601
    var expiresAt: String        // ISO8601
    var status: String           // "active" | "saved" | "bought"
    var resolvedAt: String?      // ISO8601

    var isActive: Bool { status == "active" }
    var isSaved: Bool { status == "saved" }
    var isBought: Bool { status == "bought" }
}

struct LedgerStateV2: Codable, Equatable {
    var version: Int
    var goals: [Goal]
    var activeGoalId: String
    var records: [LedgerRecord]
    var settings: LedgerSettings
    var challenges: Challenges
    var meta: LedgerMeta
    var recurringPlans: [RecurringPlan]
    var cooldownItems: [CooldownItem]
    var expenses: [Expense]
    var monthlyExpenseBudget: Double?
    var weeklyReview: WeeklyReview

    enum CodingKeys: String, CodingKey {
        case version, goals, activeGoalId, records, settings, challenges, meta, recurringPlans, cooldownItems, expenses, monthlyExpenseBudget, weeklyReview
    }

    init(version: Int, goals: [Goal], activeGoalId: String, records: [LedgerRecord], settings: LedgerSettings, challenges: Challenges, meta: LedgerMeta, recurringPlans: [RecurringPlan] = [], cooldownItems: [CooldownItem] = [], expenses: [Expense] = [], monthlyExpenseBudget: Double? = nil, weeklyReview: WeeklyReview = WeeklyReview(lastWeek: "", lastAnswer: "", answeredAt: "")) {
        self.version = version
        self.goals = goals
        self.activeGoalId = activeGoalId
        self.records = records
        self.settings = settings
        self.challenges = challenges
        self.meta = meta
        self.recurringPlans = recurringPlans
        self.cooldownItems = cooldownItems
        self.expenses = expenses
        self.monthlyExpenseBudget = monthlyExpenseBudget
        self.weeklyReview = weeklyReview
    }

    /// v2.0 / v2.1 backups lack the v2.2 expense fields — decode them as empty / nil instead of failing.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        version = try c.decodeIfPresent(Int.self, forKey: .version) ?? 2
        goals = try c.decodeIfPresent([Goal].self, forKey: .goals) ?? []
        activeGoalId = try c.decodeIfPresent(String.self, forKey: .activeGoalId) ?? ""
        records = try c.decodeIfPresent([LedgerRecord].self, forKey: .records) ?? []
        settings = try c.decodeIfPresent(LedgerSettings.self, forKey: .settings) ?? LedgerSettings(quick: [10, 50, 100, 500], autoRecordChallenge: true)
        challenges = try c.decodeIfPresent(Challenges.self, forKey: .challenges) ?? Challenges(
            w52: Challenge52(done: [:]),
            d365: Challenge365(done: [:], picks: [:], range: [1, 365])
        )
        meta = try c.decodeIfPresent(LedgerMeta.self, forKey: .meta) ?? LedgerMeta(createdAt: Date().timeIntervalSince1970 * 1000, migratedFromV1: nil, migratedAt: nil)
        recurringPlans = try c.decodeIfPresent([RecurringPlan].self, forKey: .recurringPlans) ?? []
        cooldownItems = try c.decodeIfPresent([CooldownItem].self, forKey: .cooldownItems) ?? []
        expenses = try c.decodeIfPresent([Expense].self, forKey: .expenses) ?? []
        monthlyExpenseBudget = (try? c.decodeIfPresent(Double.self, forKey: .monthlyExpenseBudget)) ?? nil
        weeklyReview = (try? c.decodeIfPresent(WeeklyReview.self, forKey: .weeklyReview)) ?? nil ?? WeeklyReview(lastWeek: "", lastAnswer: "", answeredAt: "")
    }

    static func defaultState() -> LedgerStateV2 {
        let g = Goal(id: UUID().uuidString,
                     name: "我的存钱目标",
                     emoji: "🌱",
                     target: 10000,
                     deadline: DayDate.addMonths(6),
                     initial: 0,
                     createdAt: DayDate.nowMs(),
                     archived: false)
        return LedgerStateV2(
            version: 2,
            goals: [g],
            activeGoalId: g.id,
            records: [],
            settings: LedgerSettings(quick: [10, 50, 100, 500], autoRecordChallenge: true),
            challenges: Challenges(
                w52: Challenge52(done: [:]),
                d365: Challenge365(done: [:], picks: [:], range: [1, 365])
            ),
            meta: LedgerMeta(createdAt: DayDate.nowMs(), migratedFromV1: nil, migratedAt: nil)
        )
    }

    static func saved(of goal: Goal, in records: [LedgerRecord]) -> Double {
        var total = goal.initial
        for r in records where r.goalId == goal.id {
            total += r.isOut ? -r.amount : r.amount
        }
        return Money.round2(total)
    }

    func saved(of goal: Goal) -> Double {
        LedgerStateV2.saved(of: goal, in: records)
    }
}

// MARK: - Tolerant normalization / migration

extension LedgerStateV2 {

    static func doubleValue(_ any: Any?) -> Double {
        let v: Double
        if let d = any as? Double { v = d }
        else if let i = any as? Int { v = Double(i) }
        else if let n = any as? NSNumber { v = n.doubleValue }
        else if let s = any as? String { v = Double(s) ?? 0 }
        else { v = 0 }
        // "inf" / 1e999 之类的非有限值一律按 0 处理，避免污染整个状态导致无法落盘
        return v.isFinite ? v : 0
    }

    /// 时间戳（毫秒）夹到 1970–2100：导入/迁移的天文数字或 inf 不能污染状态导致无法落盘
    static func clampMs(_ v: Double) -> Double {
        v.isFinite ? min(max(v, 0), 4_102_444_800_000) : 0
    }

    static func boolValue(_ any: Any?) -> Bool {
        if let b = any as? Bool { return b }
        if let n = any as? NSNumber { return n.boolValue }
        if let s = any as? String { return s == "true" || s == "1" }
        return false
    }

    static func stringValue(_ any: Any?, fallback: String) -> String {
        if let s = any as? String, !s.isEmpty { return s }
        if let n = any as? NSNumber { return n.stringValue }
        return fallback
    }

    static func optionalStringValue(_ any: Any?) -> String? {
        if let s = any as? String {
            let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
            return t.isEmpty ? nil : t
        }
        if let n = any as? NSNumber { return n.stringValue }
        return nil
    }

    /// Keeps valid date strings (ISO8601 or YYYY-MM-DD) as-is; converts ms timestamps to ISO8601; falls back to now.
    static func tidyDateStr(_ any: Any?) -> String {
        if let s = any as? String {
            let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
            if !t.isEmpty, ISODate.parse(t) != nil { return t }
        }
        if let raw = any, !(raw is Bool), let n = raw as? NSNumber, n.doubleValue > 0 {
            return ISODate.string(from: Date(timeIntervalSince1970: n.doubleValue / 1000))
        }
        return ISODate.nowString()
    }

    static func normalizedInt(_ any: Any?, lo: Int, hi: Int, fallback: Int) -> Int {
        if any == nil || any is NSNull { return fallback }
        let raw = doubleValue(any)
        if !raw.isFinite { return fallback }
        let clamped = min(Double(hi), max(Double(lo), raw))
        return Int(clamped.rounded())
    }

    /// Normalize an arbitrary v2 JSON object (raw state or web export payload's `data`).
    /// Mirrors the web app's `normalizeState` so badly formed or partial backups load safely.
    static func normalize(_ input: Any) -> LedgerStateV2? {
        guard let root = input as? [String: Any] else { return nil }

        // Goals
        let goalsRaw = (root["goals"] as? [Any]) ?? []
        var goals: [Goal] = []
        for anyG in goalsRaw {
            guard let g = anyG as? [String: Any] else { continue }
            let rawName = (g["name"] as? String) ?? "存钱目标"
            let trimmed = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
            let name = String((trimmed.isEmpty ? "存钱目标" : trimmed).prefix(30))
            let rawEmoji = (g["emoji"] as? String) ?? "🌱"
            let emoji = String((rawEmoji.isEmpty ? "🌱" : rawEmoji).prefix(6))
            let target = Money.round2(max(0, doubleValue(g["target"])))
            let dlRaw = (g["deadline"] as? String) ?? ""
            let deadline = DayDate.isValid(dlRaw) ? dlRaw : ""
            let initial = max(0, Money.round2(doubleValue(g["initial"])))
            let createdRaw = doubleValue(g["createdAt"])
            let createdAt = createdRaw > 0 ? clampMs(createdRaw) : DayDate.nowMs()
            let archived = boolValue(g["archived"])
            let id = stringValue(g["id"], fallback: UUID().uuidString)
            var goal = Goal(id: id, name: name, emoji: emoji, target: target, deadline: deadline, initial: initial, createdAt: createdAt, archived: archived)
            goal.rhythm = GoalMeta.normalizeRhythm(g["rhythm"] as? String)
            if let rawRa = g["rhythmAmount"], !(rawRa is NSNull), !(rawRa is Bool) {
                let v = doubleValue(rawRa)
                if v.isFinite && v > 0 { goal.rhythmAmount = Money.round2(v) }
            }
            goal.status = GoalMeta.normalizeStatus(g["status"] as? String)
            goal.role = (g["role"] as? String) == "emergency" ? "emergency" : "goal"
            goal.accent = GoalMeta.normalizeAccent(g["accent"] as? String)
            if let pu = g["pausedUntil"] as? String, DayDate.isValid(pu) { goal.pausedUntil = pu }
            if let su = g["snoozeUntil"] as? String, DayDate.isValid(su) { goal.snoozeUntil = su }
            goals.append(goal)
        }
        // Make goal ids unique
        var seen = Set<String>()
        for i in goals.indices {
            while goals[i].id.isEmpty || seen.contains(goals[i].id) {
                goals[i].id = UUID().uuidString
            }
            seen.insert(goals[i].id)
        }
        // 备份里只有记录、没有目标时，建一个目标收养这些记录，避免变成无法认领的孤儿账
        let hasOrphanData = ["records", "expenses", "recurringPlans", "cooldownItems"].contains { key in
            (root[key] as? [Any])?.contains(where: { $0 is [String: Any] }) ?? false
        }
        if goals.isEmpty, hasOrphanData {
            goals.append(Goal(id: UUID().uuidString, name: "导入的目标", emoji: "🌱",
                              target: 0, deadline: "", initial: 0,
                              createdAt: DayDate.nowMs(), archived: false))
        }
        let goalIds = Set(goals.map { $0.id })
        let fallbackGoal = goals.first(where: { !$0.archived })?.id ?? goals.first?.id ?? ""

        // Records
        let recordsRaw = (root["records"] as? [Any]) ?? []
        var records: [LedgerRecord] = []
        var seenRec = Set<String>()
        for anyR in recordsRaw {
            guard let r = anyR as? [String: Any] else { continue }
            let type = (r["type"] as? String) == "out" ? "out" : "in"
            var amt = abs(doubleValue(r["amount"]))
            if !amt.isFinite { amt = 0 }
            amt = Money.round2(amt)
            guard amt > 0 else { continue }
            let note = String(((r["note"] as? String) ?? "").prefix(40))
            let defaultCat = type == "out" ? "调整" : "其他"
            let rawCat = (r["category"] as? String) ?? defaultCat
            let category = String((rawCat.isEmpty ? defaultCat : rawCat).prefix(20))
            let gidRaw = (r["goalId"] as? String) ?? ""
            let gid = goalIds.contains(gidRaw) ? gidRaw : fallbackGoal
            let dateRaw = (r["date"] as? String) ?? ""
            let atRaw = clampMs(doubleValue(r["at"]))
            let date: String
            if DayDate.isValid(dateRaw) {
                date = dateRaw
            } else if atRaw > 0 {
                date = DayDate.string(from: Date(timeIntervalSince1970: atRaw / 1000))
            } else {
                date = DayDate.todayStr()
            }
            let at = atRaw > 0 ? atRaw : DayDate.noonMs(date)
            var rid = stringValue(r["id"], fallback: UUID().uuidString)
            while rid.isEmpty || seenRec.contains(rid) { rid = UUID().uuidString }
            seenRec.insert(rid)
            records.append(LedgerRecord(id: rid, type: type, amount: amt, note: note, category: category, goalId: gid, date: date, at: at))
        }

        // Active goal
        var activeId = (root["activeGoalId"] as? String) ?? ""
        if !goals.contains(where: { $0.id == activeId && !$0.archived }) {
            activeId = goals.first(where: { !$0.archived })?.id ?? goals.first?.id ?? ""
        }

        // Settings
        let settingsObj = (root["settings"] as? [String: Any]) ?? [:]
        var quick: [Double] = []
        if let qArr = settingsObj["quick"] as? [Any] {
            for q in qArr {
                let n = Money.round2(doubleValue(q))
                if n.isFinite && n > 0 { quick.append(n) }
            }
        }
        quick = Array(quick.prefix(6))
        if quick.isEmpty { quick = [10, 50, 100, 500] }
        let autoRec: Bool
        if let rawAuto = settingsObj["autoRecordChallenge"] {
            autoRec = boolValue(rawAuto)
        } else {
            autoRec = true
        }

        // Challenges
        let chObj = (root["challenges"] as? [String: Any]) ?? [:]
        let w52Obj = (chObj["w52"] as? [String: Any]) ?? [:]
        var w52Done: [String: String] = [:]
        if let d = w52Obj["done"] as? [String: Any] {
            for (k, v) in d {
                if let n = Int(k), (1...52).contains(n) {
                    w52Done[String(n)] = (v as? String) ?? ""
                }
            }
        }
        let d365Obj = (chObj["d365"] as? [String: Any]) ?? [:]
        var d365Done: [String: String] = [:]
        if let d = d365Obj["done"] as? [String: Any] {
            for (k, v) in d {
                if let n = Int(k), (1...365).contains(n) {
                    d365Done[String(n)] = (v as? String) ?? ""
                }
            }
        }
        var picks: [String: Int] = [:]
        if let p = d365Obj["picks"] as? [String: Any] {
            for (k, v) in p {
                let n = normalizedInt(v, lo: 0, hi: 365, fallback: 0)
                if (1...365).contains(n) { picks[k] = n }
            }
        }
        var range = [1, 365]
        if let rArr = d365Obj["range"] as? [Any], rArr.count == 2 {
            var lo = normalizedInt(rArr[0], lo: 1, hi: 365, fallback: 1)
            var hi = normalizedInt(rArr[1], lo: 1, hi: 365, fallback: 365)
            if lo > hi { swap(&lo, &hi) }
            range = [lo, hi]
        }

        // 挑战打卡关联的记录若已不存在（删记录/删目标/导入去重改名），解除关联保留打卡标记，
        // 避免取消再打卡时对着一条不存在的记录重复记账
        for k in Array(w52Done.keys) {
            if let rid = w52Done[k], !rid.isEmpty, !seenRec.contains(rid) { w52Done[k] = "" }
        }
        for k in Array(d365Done.keys) {
            if let rid = d365Done[k], !rid.isEmpty, !seenRec.contains(rid) { d365Done[k] = "" }
        }

        // Meta
        let metaObj = (root["meta"] as? [String: Any]) ?? [:]
        let createdMetaRaw = doubleValue(metaObj["createdAt"])
        let meta = LedgerMeta(createdAt: createdMetaRaw > 0 ? clampMs(createdMetaRaw) : DayDate.nowMs(),
                              migratedFromV1: metaObj["migratedFromV1"] as? Bool,
                              migratedAt: metaObj["migratedAt"] as? String)

        // Recurring plans (v2.1; missing in v2.0 backups → empty)
        let plansRaw = (root["recurringPlans"] as? [Any]) ?? []
        var recurringPlans: [RecurringPlan] = []
        var seenPlan = Set<String>()
        for anyP in plansRaw {
            guard let p = anyP as? [String: Any] else { continue }
            var amount = Money.round2(abs(doubleValue(p["amount"])))
            if !amount.isFinite { amount = 0 }
            guard amount > 0 else { continue }
            let freq = (p["frequency"] as? String) == "monthly" ? "monthly" : "weekly"
            let rawTitle = ((p["title"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let title = String((rawTitle.isEmpty ? "定投计划" : rawTitle).prefix(20))
            let gidRaw = (p["goalId"] as? String) ?? ""
            let gid = goalIds.contains(gidRaw) ? gidRaw : fallbackGoal
            let rawCat = ((p["category"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let category = String((rawCat.isEmpty ? "工资结余" : rawCat).prefix(20))
            var enabled = true
            if let rawEnabled = p["enabled"], !(rawEnabled is NSNull) {
                enabled = boolValue(rawEnabled)
            }
            let lastPeriod = optionalStringValue(p["lastConfirmedPeriod"])
            let created = tidyDateStr(p["createdAt"])
            var pid = stringValue(p["id"], fallback: UUID().uuidString)
            while pid.isEmpty || seenPlan.contains(pid) { pid = UUID().uuidString }
            seenPlan.insert(pid)
            var dayOfWeek: Int? = nil
            var dayOfMonth: Int? = nil
            if freq == "monthly" {
                dayOfMonth = normalizedInt(p["dayOfMonth"], lo: 1, hi: 28, fallback: 1)
            } else {
                dayOfWeek = normalizedInt(p["dayOfWeek"], lo: 1, hi: 7, fallback: 5)
            }
            recurringPlans.append(RecurringPlan(id: pid, goalId: gid, title: title, amount: amount, frequency: freq,
                                                dayOfWeek: dayOfWeek, dayOfMonth: dayOfMonth, category: category,
                                                enabled: enabled, lastConfirmedPeriod: lastPeriod, createdAt: created))
        }

        // Cooldown items (v2.1; missing in v2.0 backups → empty)
        let coolRaw = (root["cooldownItems"] as? [Any]) ?? []
        var cooldownItems: [CooldownItem] = []
        var seenCool = Set<String>()
        for anyC in coolRaw {
            guard let c = anyC as? [String: Any] else { continue }
            var amount = Money.round2(abs(doubleValue(c["amount"])))
            if !amount.isFinite { amount = 0 }
            guard amount > 0 else { continue }
            let rawHours = doubleValue(c["hours"])
            var hours = 24
            if rawHours.isFinite && rawHours > 0 {
                let rounded = rawHours.rounded()
                if rounded >= 1 { hours = Int(min(720, rounded)) }
            }
            let statusRaw = (c["status"] as? String) ?? "active"
            let status = (statusRaw == "saved" || statusRaw == "bought") ? statusRaw : "active"
            let created = tidyDateStr(c["createdAt"])
            var expires = ""
            if let s = c["expiresAt"] as? String, ISODate.parse(s) != nil {
                expires = s.trimmingCharacters(in: .whitespacesAndNewlines)
            } else if let raw = c["expiresAt"], !(raw is Bool), let n = raw as? NSNumber, n.doubleValue > 0 {
                expires = ISODate.string(from: Date(timeIntervalSince1970: n.doubleValue / 1000))
            } else {
                let base = ISODate.parse(created) ?? Date()
                expires = ISODate.string(from: base.addingTimeInterval(Double(hours) * 3600))
            }
            let rawTitle = ((c["title"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let title = String((rawTitle.isEmpty ? "想买的东西" : rawTitle).prefix(20))
            let gidRaw = optionalStringValue(c["goalId"]) ?? ""
            let gid: String? = goalIds.contains(gidRaw) ? gidRaw : nil
            var resolved: String? = nil
            if status != "active" {
                if let s = c["resolvedAt"] as? String, ISODate.parse(s) != nil {
                    resolved = s.trimmingCharacters(in: .whitespacesAndNewlines)
                } else if let raw = c["resolvedAt"], !(raw is Bool), let n = raw as? NSNumber, n.doubleValue > 0 {
                    resolved = ISODate.string(from: Date(timeIntervalSince1970: n.doubleValue / 1000))
                } else {
                    resolved = ISODate.nowString()
                }
            }
            var cid = stringValue(c["id"], fallback: UUID().uuidString)
            while cid.isEmpty || seenCool.contains(cid) { cid = UUID().uuidString }
            seenCool.insert(cid)
            cooldownItems.append(CooldownItem(id: cid, title: title, amount: amount, goalId: gid, hours: hours,
                                              createdAt: created, expiresAt: expires, status: status, resolvedAt: resolved))
        }

        // Expenses (v2.2; missing in v2.0 / v2.1 backups → empty)
        let expRaw = (root["expenses"] as? [Any]) ?? []
        var expenses: [Expense] = []
        var seenExp = Set<String>()
        for anyE in expRaw {
            guard let e = anyE as? [String: Any] else { continue }
            let rawAmount = doubleValue(e["amount"])
            let amount = (rawAmount.isFinite && rawAmount > 0) ? Money.round2(rawAmount) : 0
            guard amount > 0 else { continue }
            let rawCat = ((e["category"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let category = String((rawCat.isEmpty ? "其他" : rawCat).prefix(20))
            let necRaw = (e["necessity"] as? String) ?? ""
            let necessity = LedgerExpenseCats.necessityKeys.contains(necRaw) ? necRaw : LedgerExpenseCats.defaultNecessity(category)
            let created = tidyDateStr(e["createdAt"])
            let dateRaw = (e["date"] as? String) ?? ""
            let date: String
            if DayDate.isValid(dateRaw) {
                date = dateRaw
            } else if let dt = ISODate.parse(created) {
                date = DayDate.string(from: dt)
            } else {
                date = DayDate.todayStr()
            }
            let note = String(((e["note"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines).prefix(30))
            var eid = stringValue(e["id"], fallback: UUID().uuidString)
            while eid.isEmpty || seenExp.contains(eid) { eid = UUID().uuidString }
            seenExp.insert(eid)
            expenses.append(Expense(id: eid, amount: amount, category: category, necessity: necessity, date: date, note: note, createdAt: created))
        }

        // Monthly expense budget (v2.2 optional; absent / invalid → nil)
        var budget: Double? = nil
        if let rawBudget = root["monthlyExpenseBudget"], !(rawBudget is NSNull), !(rawBudget is Bool) {
            let v = doubleValue(rawBudget)
            if v.isFinite && v > 0 { budget = Money.round2(v) }
        }

        // Weekly review record (v2.3; missing / dirty → empty)
        let wrObj = (root["weeklyReview"] as? [String: Any]) ?? [:]
        let wrWeek = (wrObj["lastWeek"] as? String) ?? ""
        let wrAnsRaw = (wrObj["lastAnswer"] as? String) ?? ""
        let wrAns = ["easy", "hard", "missed", "skipped"].contains(wrAnsRaw) ? wrAnsRaw : ""
        let wrAt = (wrObj["answeredAt"] as? String) ?? ""
        let weeklyReview = WeeklyReview(lastWeek: wrWeek, lastAnswer: wrAns, answeredAt: wrAt)

        return LedgerStateV2(
            version: 2,
            goals: goals,
            activeGoalId: activeId,
            records: records,
            settings: LedgerSettings(quick: quick, autoRecordChallenge: autoRec),
            challenges: Challenges(
                w52: Challenge52(done: w52Done),
                d365: Challenge365(done: d365Done, picks: picks, range: range)
            ),
            meta: meta,
            recurringPlans: recurringPlans,
            cooldownItems: cooldownItems,
            expenses: expenses,
            monthlyExpenseBudget: budget,
            weeklyReview: weeklyReview
        )
    }

    /// Migrate the legacy iOS v1 `AppState` ({goalName, target, deadline: Date, initial, records}) shape.
    static func migrateIOSV1(_ v1: V1State) -> LedgerStateV2 {
        let id = UUID().uuidString
        let trimmed = (v1.goalName ?? "我的存钱目标").trimmingCharacters(in: .whitespacesAndNewlines)
        let name = String((trimmed.isEmpty ? "我的存钱目标" : trimmed).prefix(30))
        let targetRaw = Money.round2(v1.target ?? 10000)
        let target = targetRaw > 0 ? targetRaw : 10000
        let deadline = v1.deadline.map { DayDate.string(from: $0) } ?? ""
        let initial = max(0, Money.round2(v1.initial ?? 0))
        let goal = Goal(id: id, name: name, emoji: "🌱", target: target, deadline: deadline, initial: initial, createdAt: DayDate.nowMs(), archived: false)
        let recs: [LedgerRecord] = (v1.records ?? []).map { d in
            let amt = Money.round2(abs(d.amount ?? 0))
            let dt = d.date ?? Date()
            return LedgerRecord(id: d.id?.uuidString ?? UUID().uuidString,
                                type: "in",
                                amount: amt,
                                note: String((d.note ?? "").prefix(40)),
                                category: "其他",
                                goalId: id,
                                date: DayDate.string(from: dt),
                                at: clampMs(dt.timeIntervalSince1970 * 1000))
        }
        return LedgerStateV2(
            version: 2,
            goals: [goal],
            activeGoalId: id,
            records: recs,
            settings: LedgerSettings(quick: [10, 50, 100, 500], autoRecordChallenge: true),
            challenges: Challenges(
                w52: Challenge52(done: [:]),
                d365: Challenge365(done: [:], picks: [:], range: [1, 365])
            ),
            meta: LedgerMeta(createdAt: DayDate.nowMs(), migratedFromV1: true, migratedAt: ISO8601DateFormatter().string(from: Date()))
        )
    }

    /// Migrate iOS v1 raw JSON object (used when importing an old iOS backup file).
    static func migrateIOSV1JSON(_ raw: [String: Any]) -> LedgerStateV2 {
        let id = UUID().uuidString
        let trimmed = ((raw["goalName"] as? String) ?? "我的存钱目标").trimmingCharacters(in: .whitespacesAndNewlines)
        let name = String((trimmed.isEmpty ? "我的存钱目标" : trimmed).prefix(30))
        let targetRaw = Money.round2(doubleValue(raw["target"]))
        let target = targetRaw > 0 ? targetRaw : 10000
        let dlRaw = doubleValue(raw["deadline"])
        let deadline = dlRaw > 0 ? DayDate.string(from: Date(timeIntervalSinceReferenceDate: dlRaw)) : ""
        let initial = max(0, Money.round2(doubleValue(raw["initial"])))
        let goal = Goal(id: id, name: name, emoji: "🌱", target: target, deadline: deadline, initial: initial, createdAt: DayDate.nowMs(), archived: false)
        var recs: [LedgerRecord] = []
        if let arr = raw["records"] as? [Any] {
            for anyR in arr {
                guard let r = anyR as? [String: Any] else { continue }
                let amt = Money.round2(abs(doubleValue(r["amount"])))
                let dateNum = doubleValue(r["date"])
                let dt = dateNum > 0 ? Date(timeIntervalSinceReferenceDate: dateNum) : Date()
                recs.append(LedgerRecord(id: stringValue(r["id"], fallback: UUID().uuidString),
                                         type: "in",
                                         amount: amt,
                                         note: String(((r["note"] as? String) ?? "").prefix(40)),
                                         category: "其他",
                                         goalId: id,
                                         date: DayDate.string(from: dt),
                                         at: clampMs(dt.timeIntervalSince1970 * 1000)))
            }
        }
        return LedgerStateV2(
            version: 2,
            goals: [goal],
            activeGoalId: id,
            records: recs,
            settings: LedgerSettings(quick: [10, 50, 100, 500], autoRecordChallenge: true),
            challenges: Challenges(
                w52: Challenge52(done: [:]),
                d365: Challenge365(done: [:], picks: [:], range: [1, 365])
            ),
            meta: LedgerMeta(createdAt: DayDate.nowMs(), migratedFromV1: true, migratedAt: ISO8601DateFormatter().string(from: Date()))
        )
    }

    /// Migrate the web app's v1 localStorage shape ({goal: {...}, records: [...]}), accepted on import.
    static func migrateWebV1(_ raw: [String: Any]) -> LedgerStateV2 {
        let g = (raw["goal"] as? [String: Any]) ?? [:]
        let id = UUID().uuidString
        let rawName = (g["name"] as? String) ?? "我的存钱目标"
        let trimmed = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
        let name = String((trimmed.isEmpty ? "我的存钱目标" : trimmed).prefix(30))
        let targetRaw = Money.round2(doubleValue(g["target"]))
        let target = targetRaw > 0 ? targetRaw : 10000
        let dl = (g["deadline"] as? String) ?? ""
        let deadline = DayDate.isValid(dl) ? dl : ""
        let initial = max(0, Money.round2(doubleValue(g["initial"])))
        let goal = Goal(id: id, name: name, emoji: "🌱", target: target, deadline: deadline, initial: initial, createdAt: DayDate.nowMs(), archived: false)
        var recs: [LedgerRecord] = []
        if let arr = raw["records"] as? [Any] {
            for anyR in arr {
                guard let r = anyR as? [String: Any] else { continue }
                let amt = Money.round2(abs(doubleValue(r["amount"])))
                let atRaw = clampMs(doubleValue(r["at"]))
                let dateRaw = (r["date"] as? String) ?? ""
                let date: String
                if DayDate.isValid(dateRaw) {
                    date = dateRaw
                } else if atRaw > 0 {
                    date = DayDate.string(from: Date(timeIntervalSince1970: atRaw / 1000))
                } else {
                    date = DayDate.todayStr()
                }
                recs.append(LedgerRecord(id: stringValue(r["id"], fallback: UUID().uuidString),
                                         type: "in",
                                         amount: amt,
                                         note: String(((r["note"] as? String) ?? "").prefix(40)),
                                         category: "其他",
                                         goalId: id,
                                         date: date,
                                         at: atRaw > 0 ? atRaw : DayDate.noonMs(date)))
            }
        }
        return LedgerStateV2(
            version: 2,
            goals: [goal],
            activeGoalId: id,
            records: recs,
            settings: LedgerSettings(quick: [10, 50, 100, 500], autoRecordChallenge: true),
            challenges: Challenges(
                w52: Challenge52(done: [:]),
                d365: Challenge365(done: [:], picks: [:], range: [1, 365])
            ),
            meta: LedgerMeta(createdAt: DayDate.nowMs(), migratedFromV1: true, migratedAt: ISO8601DateFormatter().string(from: Date()))
        )
    }
}

// MARK: - Legacy iOS v1 structs (decode-only)

struct V1Deposit: Decodable {
    var id: UUID?
    var amount: Double?
    var note: String?
    var date: Date?
}

struct V1State: Decodable {
    var goalName: String?
    var target: Double?
    var deadline: Date?
    var initial: Double?
    var records: [V1Deposit]?
}

// MARK: - Draft

struct RecordDraft: Equatable {
    var type: String = "in"          // "in" | "out"
    var amount: String = ""
    var category: String = "工资结余"
    var date: Date = Date()
    var note: String = ""
    var goalId: String = ""
}

struct PendingImport: Identifiable {
    let id = UUID()
    let state: LedgerStateV2
}

// MARK: - Money

enum Money {
    private static let formatter: NumberFormatter = {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.maximumFractionDigits = 2
        f.minimumFractionDigits = 0
        f.usesGroupingSeparator = true
        f.groupingSeparator = ","
        f.decimalSeparator = "."
        f.locale = Locale(identifier: "zh_CN")
        return f
    }()

    private static let plainFormatter: NumberFormatter = {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.maximumFractionDigits = 2
        f.minimumFractionDigits = 0
        f.usesGroupingSeparator = false
        f.decimalSeparator = "."
        f.locale = Locale(identifier: "en_US_POSIX")
        return f
    }()

    /// 金额上限（约一万亿）：超过的输入/导入值会被夹到这里，
    /// 避免 1e308 这类值乘 100 溢出成 inf 后让整个状态无法编码落盘。
    static let maxAmount = 999_999_999_999.99

    static func round2(_ n: Double) -> Double {
        guard n.isFinite else { return 0 }
        let clamped = min(maxAmount, max(-maxAmount, n))
        return (clamped * 100).rounded() / 100
    }

    static func s(_ n: Double) -> String {
        let v = round2(n)
        let neg = v < 0
        let a = abs(v)
        let str = formatter.string(from: NSNumber(value: a)) ?? "0"
        return (neg ? "−" : "") + "¥" + str
    }

    static func signed(_ n: Double) -> String {
        let v = round2(n)
        return (v > 0 ? "+" : "") + s(v)
    }

    static func plain(_ n: Double) -> String {
        let v = round2(n)
        return plainFormatter.string(from: NSNumber(value: v)) ?? "0"
    }

    static func shortNum(_ n: Double) -> String {
        let v = round2(n)
        if abs(v) >= 10000 {
            let w = v / 10000
            let rounded = abs(w) >= 10 ? w.rounded() : (w * 10).rounded() / 10
            return plain(rounded) + "万"
        }
        return String(Int(v.rounded()))
    }
}

// MARK: - Dates (all day strings are local-time "YYYY-MM-DD")

enum DayDate {
    // v2.3.4：开放给其他视图复用，避免每次渲染都新建 Calendar
    static let calendar: Calendar = {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = .autoupdatingCurrent
        return cal
    }()

    private static let dayFormatter: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = .autoupdatingCurrent
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    private static let slashFormatter: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = .autoupdatingCurrent
        f.dateFormat = "yyyy/MM/dd"
        return f
    }()

    static func nowMs() -> Double {
        Date().timeIntervalSince1970 * 1000
    }

    static func todayStr() -> String {
        string(from: Date())
    }

    static func string(from date: Date) -> String {
        dayFormatter.string(from: date)
    }

    static func slashString(from date: Date) -> String {
        slashFormatter.string(from: date)
    }

    static func isValid(_ s: String) -> Bool {
        parse(s) != nil
    }

    static func parse(_ s: String) -> Date? {
        let parts = s.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.count == 3, parts[0].count == 4, parts[1].count == 2, parts[2].count == 2,
              let y = Int(parts[0]), let m = Int(parts[1]), let d = Int(parts[2]),
              (1900...2200).contains(y), (1...12).contains(m), (1...31).contains(d) else {
            return nil
        }
        var comps = DateComponents()
        comps.year = y
        comps.month = m
        comps.day = d
        comps.hour = 12
        guard let dt = calendar.date(from: comps) else { return nil }
        let back = calendar.dateComponents([.year, .month, .day], from: dt)
        guard back.year == y, back.month == m, back.day == d else { return nil }
        return calendar.startOfDay(for: dt)
    }

    static func date(from dateStr: String) -> Date {
        parse(dateStr) ?? Date()
    }

    static func daysBetween(_ a: String, _ b: String) -> Int? {
        guard let da = parse(a), let db = parse(b) else { return nil }
        let start = calendar.startOfDay(for: da)
        let end = calendar.startOfDay(for: db)
        return calendar.dateComponents([.day], from: start, to: end).day
    }

    static func addMonths(_ months: Int) -> String {
        let d = calendar.date(byAdding: .month, value: months, to: Date()) ?? Date()
        return string(from: d)
    }

    static func addDays(_ days: Int, from date: Date) -> Date {
        calendar.date(byAdding: .day, value: days, to: date) ?? date
    }

    static func mdLabel(_ dateStr: String) -> String {
        guard let d = parse(dateStr) else { return "—" }
        let comps = calendar.dateComponents([.year, .month, .day], from: d)
        let currentYear = calendar.component(.year, from: Date())
        let m = comps.month ?? 0
        let day = comps.day ?? 0
        if comps.year == currentYear { return "\(m)月\(day)日" }
        return String(format: "%04d/%02d/%02d", comps.year ?? 0, m, day)
    }

    static func shortDate(_ dateStr: String) -> String {
        guard let d = parse(dateStr) else { return "—" }
        let comps = calendar.dateComponents([.month, .day], from: d)
        return "\(comps.month ?? 0)/\(comps.day ?? 0)"
    }

    static func monthKey(_ dateStr: String) -> String {
        String(dateStr.prefix(7))
    }

    static func monthLabel(_ key: String) -> String {
        let parts = key.split(separator: "-")
        if parts.count == 2, let y = Int(parts[0]), let m = Int(parts[1]) {
            return "\(y)年\(m)月"
        }
        return "未标日期"
    }

    static func monthLabelNow() -> String {
        let comps = calendar.dateComponents([.year, .month], from: Date())
        return "\(comps.year ?? 0)年\(comps.month ?? 0)月"
    }

    static func noonMs(_ dateStr: String) -> Double {
        guard let d = parse(dateStr) else { return nowMs() }
        let noon = calendar.date(bySettingHour: 12, minute: 0, second: 0, of: d) ?? d
        return noon.timeIntervalSince1970 * 1000
    }

    static func weekStartStr() -> String {
        let today = calendar.startOfDay(for: Date())
        let weekday = calendar.component(.weekday, from: today) // 1 = Sunday
        let offset = (weekday + 5) % 7 // Monday -> 0
        let monday = calendar.date(byAdding: .day, value: -offset, to: today) ?? today
        return string(from: monday)
    }
}

// MARK: - ISO8601 helpers (v2.1 plans & cooldown pool)

enum ISODate {
    private static let fracFormatter: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    private static let plainFormatter: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()

    /// Accepts fractional or plain ISO8601, plus YYYY-MM-DD day strings.
    static func parse(_ s: String) -> Date? {
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.isEmpty { return nil }
        if let d = fracFormatter.date(from: t) { return d }
        if let d = plainFormatter.date(from: t) { return d }
        if DayDate.isValid(t), let d = DayDate.parse(t) { return d }
        return nil
    }

    /// Always writes fractional-seconds UTC ISO8601, matching JS `Date.toISOString()`.
    static func string(from date: Date) -> String {
        fracFormatter.string(from: date)
    }

    static func nowString() -> String {
        fracFormatter.string(from: Date())
    }

    static func display(_ s: String) -> String {
        guard let d = parse(s) else { return "" }
        let cal = DayDate.calendar
        let comps = cal.dateComponents([.year, .month, .day, .hour, .minute], from: d)
        let nowYear = cal.component(.year, from: Date())
        let md = "\(comps.month ?? 0)月\(comps.day ?? 0)日 " + String(format: "%02d:%02d", comps.hour ?? 0, comps.minute ?? 0)
        if comps.year == nowYear { return md }
        return "\(comps.year ?? 0)/" + md
    }
}

// MARK: - Recurring plan periods (ISO week / month, same rules as web v2.1)

enum PlanPeriod {
    private static let cal: Calendar = {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = .autoupdatingCurrent
        return cal
    }()

    /// ISO-8601 week: Monday starts the week; the week containing Jan 4 is week 1.
    static func isoWeekParts(_ date: Date) -> (year: Int, week: Int) {
        let day = cal.startOfDay(for: date)
        let weekday = cal.component(.weekday, from: day) // 1 = Sunday ... 7 = Saturday
        let dowMon0 = (weekday + 5) % 7 // 0 = Monday ... 6 = Sunday
        guard let thursday = cal.date(byAdding: .day, value: 3 - dowMon0, to: day) else {
            return (cal.component(.year, from: day), 1)
        }
        let isoYear = cal.component(.year, from: thursday)
        var comps = DateComponents()
        comps.year = isoYear
        comps.month = 1
        comps.day = 4
        guard let jan4 = cal.date(from: comps) else { return (isoYear, 1) }
        let jan4Dow = (cal.component(.weekday, from: jan4) + 5) % 7
        guard let week1Monday = cal.date(byAdding: .day, value: -jan4Dow, to: jan4) else { return (isoYear, 1) }
        let days = cal.dateComponents([.day], from: week1Monday, to: thursday).day ?? 0
        return (isoYear, days / 7 + 1)
    }

    static func isoWeekKey(_ date: Date) -> String {
        let p = isoWeekParts(date)
        return String(format: "%04d-W%02d", p.year, p.week)
    }

    static func frequency(_ plan: RecurringPlan) -> String {
        plan.frequency == "monthly" ? "monthly" : "weekly"
    }

    /// Period key for this cycle: "YYYY-MM" for monthly, "YYYY-Www" for weekly.
    static func periodKey(for plan: RecurringPlan, on date: Date = Date()) -> String {
        if frequency(plan) == "monthly" {
            let comps = cal.dateComponents([.year, .month], from: date)
            return String(format: "%04d-%02d", comps.year ?? 0, comps.month ?? 0)
        }
        return isoWeekKey(date)
    }

    static func scheduleText(_ plan: RecurringPlan) -> String {
        if frequency(plan) == "monthly" {
            let dom = min(28, max(1, plan.dayOfMonth ?? 1))
            return "每月 \(dom) 日"
        }
        let dw = min(7, max(1, plan.dayOfWeek ?? 5))
        let names = ["", "周一", "周二", "周三", "周四", "周五", "周六", "周日"]
        return "每" + names[dw]
    }

    /// Scheduled day of the current cycle as "YYYY-MM-DD".
    static func scheduledDate(for plan: RecurringPlan, on date: Date = Date()) -> String {
        let today = cal.startOfDay(for: date)
        if frequency(plan) == "monthly" {
            let comps = cal.dateComponents([.year, .month], from: today)
            let y = comps.year ?? 2000
            let m = comps.month ?? 1
            let dom = min(28, max(1, plan.dayOfMonth ?? 1))
            return String(format: "%04d-%02d-%02d", y, m, dom)
        }
        let weekday = cal.component(.weekday, from: today) // 1 = Sunday
        let dowMon0 = (weekday + 5) % 7
        guard let monday = cal.date(byAdding: .day, value: -dowMon0, to: today) else { return DayDate.string(from: today) }
        let dw = min(7, max(1, plan.dayOfWeek ?? 5))
        let target = cal.date(byAdding: .day, value: dw - 1, to: monday) ?? monday
        return DayDate.string(from: target)
    }

    /// Due when the cycle's scheduled day has arrived and this period was not confirmed/skipped yet.
    static func isDue(_ plan: RecurringPlan, on date: Date = Date()) -> Bool {
        guard plan.enabled, plan.amount > 0 else { return false }
        let today = DayDate.string(from: date)
        if today < scheduledDate(for: plan, on: date) { return false }
        return plan.lastConfirmedPeriod != periodKey(for: plan, on: date)
    }
}

// MARK: - Categories, methods, tips (same content as saving-ledger-web v2)

enum LedgerCats {
    static let income = ["工资结余", "省下消费", "副业/奖金", "零钱凑整", "利息/理财", "挑战打卡", "其他"]
    static let expense = ["临时周转", "计划支出", "调整"]
    static let all = income + expense

    static func forType(_ t: String) -> [String] {
        t == "out" ? expense : income
    }

    static let emojis = ["🌱", "✈️", "🏠", "🚗", "🎓", "💍", "🎁", "📱", "🏖️", "🧸", "💰", "🛟"]

    /// v2.3.3：分类胶囊的彩色小图标
    static let icons: [String: String] = [
        "工资结余": "💼", "省下消费": "🍵", "副业/奖金": "✨", "零钱凑整": "🪙",
        "利息/理财": "📈", "挑战打卡": "🏆", "其他": "🏷️",
        "临时周转": "🔄", "计划支出": "📋", "调整": "⚖️"
    ]

    static func icon(_ cat: String) -> String { icons[cat] ?? "🏷️" }

    static let methods: [(title: String, text: String)] = [
        ("先存后花", "工资一到账，先把 10% 转进存钱账户，剩下的再花。先付给自己。"),
        ("50 / 30 / 20", "收入的 50% 给必需，30% 给想要，20% 存起来。"),
        ("24 小时冷静期", "想买超过 ¥300 的东西，先放购物车等一天，还想要再买。"),
        ("零头存起来", "每笔消费凑个整，把零头存进去：花了 ¥27，就存 ¥3。")
    ]

    static let tips: [String] = [
        "每天一杯奶茶 ¥20，一年就是 ¥7,300——够一趟旅行了。",
        "存钱不是省下剩下的，而是先存再花。",
        "每次想买什么，先问自己：这东西一周后我还会想要吗？",
        "工资到账那天，就是存钱最好的日子。",
        "把小钱存起来，时间会替你变多。",
        "目标写下来，比只在心里想，实现的机会大得多。",
        "一天存 ¥30，一个月就是 ¥900，一年就是 ¥10,950。",
        "记下来才知道钱去哪了，这是存钱的第一步。"
    ]

    static var dailyTip: String {
        let day = Int(Date().timeIntervalSince1970 / 86400)
        let count = tips.count
        guard count > 0 else { return "" }
        return tips[((day % count) + count) % count]
    }
}

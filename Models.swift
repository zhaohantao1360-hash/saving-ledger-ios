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

struct LedgerStateV2: Codable, Equatable {
    var version: Int
    var goals: [Goal]
    var activeGoalId: String
    var records: [LedgerRecord]
    var settings: LedgerSettings
    var challenges: Challenges
    var meta: LedgerMeta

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
        if let d = any as? Double { return d }
        if let i = any as? Int { return Double(i) }
        if let n = any as? NSNumber { return n.doubleValue }
        if let s = any as? String { return Double(s) ?? 0 }
        return 0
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
            let target = max(0, doubleValue(g["target"]))
            let dlRaw = (g["deadline"] as? String) ?? ""
            let deadline = DayDate.isValid(dlRaw) ? dlRaw : ""
            let initial = max(0, Money.round2(doubleValue(g["initial"])))
            let createdRaw = doubleValue(g["createdAt"])
            let createdAt = createdRaw > 0 ? createdRaw : DayDate.nowMs()
            let archived = boolValue(g["archived"])
            let id = stringValue(g["id"], fallback: UUID().uuidString)
            goals.append(Goal(id: id, name: name, emoji: emoji, target: target, deadline: deadline, initial: initial, createdAt: createdAt, archived: archived))
        }
        // Make goal ids unique
        var seen = Set<String>()
        for i in goals.indices {
            while goals[i].id.isEmpty || seen.contains(goals[i].id) {
                goals[i].id = UUID().uuidString
            }
            seen.insert(goals[i].id)
        }
        let goalIds = Set(goals.map { $0.id })
        let fallbackGoal = goals.first?.id ?? ""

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
            let note = String(((r["note"] as? String) ?? "").prefix(40))
            let defaultCat = type == "out" ? "调整" : "其他"
            let rawCat = (r["category"] as? String) ?? defaultCat
            let category = String((rawCat.isEmpty ? defaultCat : rawCat).prefix(20))
            let gidRaw = (r["goalId"] as? String) ?? ""
            let gid = goalIds.contains(gidRaw) ? gidRaw : fallbackGoal
            let dateRaw = (r["date"] as? String) ?? ""
            let atRaw = doubleValue(r["at"])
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
                let n = Int(doubleValue(v))
                if (1...365).contains(n) { picks[k] = n }
            }
        }
        var range = [1, 365]
        if let rArr = d365Obj["range"] as? [Any], rArr.count == 2 {
            var lo = Int(doubleValue(rArr[0])); if lo == 0 { lo = 1 }
            var hi = Int(doubleValue(rArr[1])); if hi == 0 { hi = 365 }
            lo = min(365, max(1, lo))
            hi = min(365, max(1, hi))
            if lo > hi { swap(&lo, &hi) }
            range = [lo, hi]
        }

        // Meta
        let metaObj = (root["meta"] as? [String: Any]) ?? [:]
        let createdMetaRaw = doubleValue(metaObj["createdAt"])
        let meta = LedgerMeta(createdAt: createdMetaRaw > 0 ? createdMetaRaw : DayDate.nowMs(),
                              migratedFromV1: metaObj["migratedFromV1"] as? Bool,
                              migratedAt: metaObj["migratedAt"] as? String)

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
            meta: meta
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
                                at: dt.timeIntervalSince1970 * 1000)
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
                                         at: dt.timeIntervalSince1970 * 1000))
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
                let atRaw = doubleValue(r["at"])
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

    static func round2(_ n: Double) -> Double {
        guard n.isFinite else { return 0 }
        return (n * 100).rounded() / 100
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
    private static let calendar = Calendar(identifier: .gregorian)

    private static let dayFormatter: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = .current
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    private static let slashFormatter: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = .current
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

// MARK: - Categories, methods, tips (same content as saving-ledger-web v2)

enum LedgerCats {
    static let income = ["工资结余", "省下消费", "副业/奖金", "零钱凑整", "利息/理财", "挑战打卡", "其他"]
    static let expense = ["临时周转", "计划支出", "调整"]
    static let all = income + expense

    static func forType(_ t: String) -> [String] {
        t == "out" ? expense : income
    }

    static let emojis = ["🌱", "✈️", "🏠", "🚗", "🎓", "💍", "🎁", "📱", "🏖️", "🧸", "💰", "🛟"]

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

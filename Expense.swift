import Foundation

// MARK: - v2.2 Expense model (JSON field names identical to saving-ledger-web v2.2)

struct Expense: Codable, Identifiable, Equatable {
    var id: String
    var amount: Double
    var category: String
    var necessity: String   // "need" | "flex" | "want"
    var date: String        // "YYYY-MM-DD"
    var note: String
    var createdAt: String   // ISO8601
}

struct ExpenseDraft: Equatable {
    var amount: String = ""
    var category: String = "餐饮"
    var necessity: String = "flex"
    var date: Date = Date()
    var note: String = ""
}

enum LedgerExpenseCats {
    static let categories = ["餐饮", "房租/房贷", "通勤/交通", "日常购物", "育儿/家庭", "订阅/娱乐", "医疗/健康", "社交/人情", "其他"]
    static let necessityKeys = ["need", "flex", "want"]
    static let necessityLabels: [String: String] = ["need": "必花 · 刚需", "flex": "弹性 · 可控", "want": "可省 · 想要"]
    static let necessityShortLabels: [String: String] = ["need": "必花", "flex": "弹性", "want": "可省"]
    static let catNecessity: [String: String] = [
        "房租/房贷": "need", "医疗/健康": "need", "育儿/家庭": "need",
        "餐饮": "flex", "通勤/交通": "flex", "日常购物": "flex", "社交/人情": "flex", "其他": "flex",
        "订阅/娱乐": "want"
    ]
    static let quick: [Double] = [20, 50, 100, 200]
    static let icons: [String: String] = [
        "餐饮": "🍜", "房租/房贷": "🏠", "通勤/交通": "🚌", "日常购物": "🛒", "育儿/家庭": "🧸",
        "订阅/娱乐": "🎬", "医疗/健康": "💊", "社交/人情": "🎁", "其他": "💸"
    ]

    static func defaultNecessity(_ category: String) -> String { catNecessity[category] ?? "flex" }
    static func necessityLabel(_ k: String) -> String { necessityLabels[k] ?? k }
    static func necessityShort(_ k: String) -> String { necessityShortLabels[k] ?? k }
    static func icon(_ category: String) -> String { icons[category] ?? "💸" }
}

// MARK: - Voice / natural-language bookkeeping parser (pure local rules, same behaviour as web)

struct VoiceParseResult: Equatable {
    var ok: Bool
    var kind: String = "expense"      // "expense" | "deposit" | "withdraw"
    var amount: Double = 0
    var category: String = "其他"
    var necessity: String? = nil
    var date: String = DayDate.todayStr()
    var note: String = ""
    var error: String? = nil
    var raw: String = ""

    init(ok: Bool, kind: String = "expense", amount: Double = 0, category: String = "其他", necessity: String? = nil, date: String = DayDate.todayStr(), note: String = "", error: String? = nil, raw: String = "") {
        self.ok = ok
        self.kind = kind
        self.amount = amount
        self.category = category
        self.necessity = necessity
        self.date = date
        self.note = note
        self.error = error
        self.raw = raw
    }

    var kindLabel: String {
        kind == "deposit" ? "存入" : (kind == "withdraw" ? "取出" : "支出")
    }

    var previewText: String {
        let cal = DayDate.calendar
        var dateText = date
        if date == DayDate.todayStr() { dateText = "今天" }
        else if let d = DayDate.parse(date) {
            let t = DayDate.parse(DayDate.todayStr()) ?? Date()
            let days = cal.dateComponents([.day], from: cal.startOfDay(for: d), to: cal.startOfDay(for: t)).day ?? 0
            if days == 1 { dateText = "昨天" }
            else if days == 2 { dateText = "前天" }
            else { dateText = DayDate.mdLabel(date) }
        }
        var parts = [kindLabel + " " + Money.s(amount)]
        parts.append(category)
        if kind == "expense", let n = necessity { parts.append(LedgerExpenseCats.necessityShort(n)) }
        parts.append(dateText)
        if !note.isEmpty { parts.append(note) }
        return parts.joined(separator: " · ")
    }
}

enum VoiceLedgerParser {
    private static let catRules: [(String, [String])] = [
        ("医疗/健康", ["医院", "看病", "买药", "挂号", "体检", "牙医", "药", "诊所"]),
        ("房租/房贷", ["房租", "房贷", "水电", "电费", "水费", "物业", "燃气", "煤气"]),
        ("育儿/家庭", ["娃", "孩子", "学费", "绘本", "奶粉", "玩具", "尿不湿", "幼儿园", "学校", "辅导班"]),
        ("订阅/娱乐", ["会员", "订阅", "视频", "电影", "游戏", "充值", "盲盒", "耳机", "键盘", "音乐", "追剧"]),
        ("通勤/交通", ["打车", "滴滴", "地铁", "公交", "高铁", "火车", "机票", "油费", "加油", "停车", "etc", "过路费"]),
        ("社交/人情", ["红包", "份子钱", "请客", "礼物", "随礼"]),
        ("日常购物", ["超市", "淘宝", "京东", "日用品", "纸巾", "洗发水", "拼多多", "衣服", "鞋子", "快递"]),
        ("餐饮", ["奶茶", "咖啡", "外卖", "早饭", "早餐", "午饭", "午餐", "晚饭", "晚餐", "饭", "烧烤", "火锅", "零食", "水果", "买菜", "菜", "吃", "喝", "星巴克", "瑞幸", "麦当劳", "肯德基", "面"])
    ]
    private static let wantHints = ["奶茶", "零食", "盲盒", "冲动", "娱乐", "会员", "游戏", "电影", "视频", "追剧", "耳机", "键盘"]
    private static let needHints = ["刚需", "必须", "必花", "不得不", "非买不可"]

    // MARK: Regex helpers

    private static func matches(_ pattern: String, in text: String) -> [NSTextCheckingResult] {
        guard let re = try? NSRegularExpression(pattern: pattern) else { return [] }
        let ns = text as NSString
        return re.matches(in: text, options: [], range: NSRange(location: 0, length: ns.length))
    }

    private static func has(_ pattern: String, in text: String) -> Bool {
        guard let re = try? NSRegularExpression(pattern: pattern) else { return false }
        let ns = text as NSString
        return re.firstMatch(in: text, options: [], range: NSRange(location: 0, length: ns.length)) != nil
    }

    private static func replace(_ pattern: String, with template: String, in text: String) -> String {
        guard let re = try? NSRegularExpression(pattern: pattern) else { return text }
        let ns = text as NSString
        return re.stringByReplacingMatches(in: text, options: [], range: NSRange(location: 0, length: ns.length), withTemplate: template)
    }

    private static func replaceFirst(_ pattern: String, with template: String, in text: String) -> String {
        guard let re = try? NSRegularExpression(pattern: pattern) else { return text }
        let ns = text as NSString
        guard let m = re.firstMatch(in: text, options: [], range: NSRange(location: 0, length: ns.length)) else { return text }
        return ns.replacingCharacters(in: m.range, with: template)
    }

    private static func substring(_ text: String, _ range: NSRange) -> String {
        (text as NSString).substring(with: range)
    }

    /// Capture groups of the first match; group 0 is the full match. nil if no match.
    private static func groups(_ pattern: String, in text: String) -> [String?]? {
        guard let re = try? NSRegularExpression(pattern: pattern) else { return nil }
        let ns = text as NSString
        guard let m = re.firstMatch(in: text, options: [], range: NSRange(location: 0, length: ns.length)) else { return nil }
        var out: [String?] = []
        for i in 0..<m.numberOfRanges {
            let r = m.range(at: i)
            out.append(r.location == NSNotFound ? nil : ns.substring(with: r))
        }
        return out
    }

    // MARK: Chinese numerals

    private static func cnDigit(_ ch: Character) -> Int {
        switch ch {
        case "零", "〇": return 0
        case "一": return 1
        case "二", "两": return 2
        case "三": return 3
        case "四": return 4
        case "五": return 5
        case "六": return 6
        case "七": return 7
        case "八": return 8
        case "九": return 9
        default: return -1
        }
    }

    static func cnToNumber(_ str: String) -> Double {
        let parts = str.components(separatedBy: "点")
        if parts.count > 1 {
            let intVal = parts[0].isEmpty ? 0 : cnToNumber(parts[0])
            var frac = ""
            var rest = ""
            for ch in parts[1] {
                let d = cnDigit(ch)
                if d >= 0 && rest.isEmpty {
                    frac += String(d)
                } else {
                    rest.append(ch)
                }
            }
            var value = intVal + (frac.isEmpty ? 0 : (Double("0." + frac) ?? 0))
            // 「一点五万」= 1.5 × 10000：小数位后面的单位要乘上
            if let unitCh = rest.first {
                switch unitCh {
                case "万": value *= 10000
                case "千": value *= 1000
                case "百": value *= 100
                case "十": value *= 10
                default: break
                }
            }
            return value
        }
        // 用 Double 累加，避免「一万万万…」这类输入让 Int 溢出崩溃
        var total = 0.0, section = 0.0, num = 0.0
        var hasNum = false, lastUnit = 1.0, zeroSeen = false
        for ch in str {
            let d = cnDigit(ch)
            if d >= 0 {
                if d == 0 { zeroSeen = true }
                num = Double(d)
                hasNum = true
            } else if ch == "十" || ch == "百" || ch == "千" {
                let u: Double = ch == "十" ? 10 : (ch == "百" ? 100 : 1000)
                if !hasNum { num = 1 }
                section += num * u
                num = 0
                hasNum = false
                lastUnit = u
                zeroSeen = false
            } else if ch == "万" {
                section += num
                num = 0
                hasNum = false
                total += (section == 0 ? 1 : section) * 10000
                section = 0
                lastUnit = 10000
                zeroSeen = false
            }
            if total > 1e15 { return total }
        }
        if hasNum {
            if zeroSeen { section += num }
            else if lastUnit == 10000 && section == 0 { total += num * 1000 }
            else if lastUnit >= 100 && section > 0 { section += num * (lastUnit / 10) }
            else { section += num }
        }
        return total + section
    }

    // MARK: Parse

    static func parse(_ raw: String, now: Date = Date()) -> VoiceParseResult {
        // Normalize full-width digits and full-width dot.
        var norm = ""
        for ch in raw {
            if ch == "．" { norm.append("."); continue }
            if let s = ch.unicodeScalars.first, ch.unicodeScalars.count == 1, s.value >= 0xFF10 && s.value <= 0xFF19,
               let ascii = UnicodeScalar(s.value - 0xFEE0) {
                norm.append(Character(ascii))
            } else {
                norm.append(ch)
            }
        }
        // 千分位与「3点5万」式小数点先归一，避免金额被截断
        norm = replace("(?<=\\d),(?=\\d)", with: "", in: norm)
        norm = replace("(?<=\\d)点(?=\\d)", with: ".", in: norm)
        let text = norm.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty {
            return VoiceParseResult(ok: false, error: "先说一句或打一句，例如「喝奶茶花了35」")
        }
        let low = text.lowercased()
        if has("(存了|花了|付了|取了|用了|存|花|取|付)\\s*[-−]\\s*\\d", in: low) {
            return VoiceParseResult(ok: false, error: "金额别带负号，存入还是取出说清楚就行，例如「存了500」")
        }

        // 1) kind
        var kind = "expense"
        if has("(取了|取出|提现|取现|拿出来|提款)", in: low) { kind = "withdraw" }
        else if has("(存了|存入|存下|存进|攒了|攒下|攒够|存起来|发工资存)", in: low) { kind = "deposit" }
        else if has("存\\s*[0-9零〇一二两三四五六七八九十百千万]", in: low) { kind = "deposit" }
        else if has("取\\s*[0-9零〇一二两三四五六七八九十百千万]", in: low) { kind = "withdraw" }

        // 2) date
        let cal = DayDate.calendar
        let today = DayDate.string(from: now)
        func shiftDate(_ days: Int) -> String {
            let d = cal.date(byAdding: .day, value: days, to: now) ?? now
            return DayDate.string(from: d)
        }
        var date = today
        var rest = text
        var dateHit = false
        let dateRules: [(String, Int)] = [("大前天", -3), ("前天", -2), ("昨天|昨日", -1), ("今天|今日", 0)]
        for (pat, off) in dateRules where !dateHit {
            if has(pat, in: rest) {
                date = shiftDate(off)
                rest = replaceFirst(pat, with: " ", in: rest)
                dateHit = true
            }
        }
        if !dateHit, let m = groups("(\\d+|[零〇一二两三四五六七八九十百千]+)天前", in: rest), let token = m[1] {
            let n = Int(token) ?? Int(min(100000, cnToNumber(token)))
            if n > 0 && n <= 3650 {
                date = shiftDate(-n)
            }
            // 超限也把这段摘掉，避免里面的数字被当成金额
            rest = replaceFirst("(\\d+|[零〇一二两三四五六七八九十百千]+)天前", with: " ", in: rest)
            dateHit = true
        }
        if !dateHit, let m = groups("(\\d{4})年(\\d{1,2})月(\\d{1,2})[日号]?", in: rest),
           let yys = m[1], let mms = m[2], let dds = m[3],
           let yy = Int(yys), let mm = Int(mms), let dd = Int(dds) {
            let candidate = String(format: "%04d-%02d-%02d", yy, mm, dd)
            if DayDate.isValid(candidate) && candidate <= today {
                date = candidate
                dateHit = true
            }
            // 日期写了但无效/在未来，也把这段摘掉，避免里面的数字被当成金额
            rest = replaceFirst("(\\d{4})年(\\d{1,2})月(\\d{1,2})[日号]?", with: " ", in: rest)
        }
        if !dateHit, let m = groups("(\\d{1,2})月(\\d{1,2})[日号]?", in: rest),
           let mms = m[1], let dds = m[2], let mm = Int(mms), let dd = Int(dds) {
            let y = cal.component(.year, from: now)
            var candidate = String(format: "%04d-%02d-%02d", y, mm, dd)
            // 没写年份且日期还在未来（如 1 月说「12月31日」），指的是去年那天
            if DayDate.isValid(candidate) && candidate > today {
                let prev = String(format: "%04d-%02d-%02d", y - 1, mm, dd)
                if DayDate.isValid(prev) { candidate = prev }
            }
            if !DayDate.isValid(candidate) {
                // 「2月29日」在平年指最近一个闰年的那天
                for back in 1...4 {
                    let prev = String(format: "%04d-%02d-%02d", y - back, mm, dd)
                    if DayDate.isValid(prev) && prev <= today { candidate = prev; break }
                }
            }
            if DayDate.isValid(candidate) && candidate <= today {
                date = candidate
            }
            rest = replaceFirst("(\\d{1,2})月(\\d{1,2})[日号]?", with: " ", in: rest)
        }

        // 3) amount
        struct Cand {
            let value: Double
            let index: Int
            let len: Int
            let score: Int
            let isArabic: Bool
        }
        var best: Cand? = nil
        func consider(_ c: Cand) {
            guard let b = best else { best = c; return }
            if c.score > b.score { best = c; return }
            if c.score < b.score { return }
            if c.isArabic && !b.isArabic { best = c; return }
            if c.isArabic == b.isArabic && c.index > b.index { best = c; return }
        }

        let nsRest = rest as NSString
        let prefixBefore = "(花了|花|用了|付了|付|交|存了|存|取了|取|是|一共|总共|共|了)$"

        // 3a0) 阿拉伯数字 + 中文单位链：「5万块」= 50000、「5万5千5百块」= 55500、「2.5万块」= 25000。
        // 不单独处理的话，下面的中文候选只剩单个「万」= 10000 会胜出，金额差一个数量级；
        // 长链必须整段解析，否则正则会从中间截取后缀（「5千5百块」）把金额算小 10 倍。
        func chainValue(_ chain: String, tail: String?) -> Double? {
            var value = 0.0
            var prevBase: Double? = nil
            var prevUnit = 0.0
            var lastBase = 0.0
            var lastUnit = 0.0
            for sm in matches("(\\d+(?:\\.\\d+)?)\\s*(万|千|百|十)", in: chain) {
                let seg = substring(chain, sm.range)
                guard let g = groups("^(\\d+(?:\\.\\d+)?)\\s*(万|千|百|十)$", in: seg),
                      let baseStr = g[1], let base = Double(baseStr), let unitStr = g[2] else { return nil }
                let unit: Double = unitStr == "万" ? 10000 : (unitStr == "千" ? 1000 : (unitStr == "百" ? 100 : 10))
                if let pb = prevBase, pb.truncatingRemainder(dividingBy: 1) != 0,
                   unit == prevUnit / 10, base < 10, base.truncatingRemainder(dividingBy: 1) == 0 {
                    // 「1.5万5千」口语是 15500：小数段的下一位按再低一位计，不重复加
                    value += base * (unit / 10)
                } else {
                    value += base * unit
                }
                prevBase = base
                prevUnit = unit
                lastBase = base
                lastUnit = unit
            }
            if lastUnit == 0 { return nil }
            if let tail = tail {
                let tailVal = Double(tail) ?? cnToNumber(tail)
                if tailVal >= 10 {
                    value += tailVal            // 「5万5000块」后半是绝对金额
                } else if tailVal > 0 {
                    var scale = lastUnit / 10   // 「5万5块」= 55000、「5十5块」= 55
                    if lastBase.truncatingRemainder(dividingBy: 1) != 0 { scale /= 10 }
                    value += tailVal * scale
                }
            }
            return value
        }
        for m in matches("((?:\\d+(?:\\.\\d+)?\\s*(?:万|千|百|十)\\s*)+)(?:(\\d+(?:\\.\\d+)?|[零〇一二两三四五六七八九]+)\\s*)?(块|元|钱)", in: rest) {
            let full = substring(rest, m.range)
            guard let g = groups("^((?:\\d+(?:\\.\\d+)?\\s*(?:万|千|百|十)\\s*)+)(?:(\\d+(?:\\.\\d+)?|[零〇一二两三四五六七八九]+)\\s*)?(块|元|钱)$", in: full),
                  let chain = g[1], let value = chainValue(chain, tail: g[2]),
                  value.isFinite, value > 0 else { continue }
            consider(Cand(value: (value * 100).rounded() / 100,
                          index: m.range.location, len: m.range.length, score: 9, isArabic: true))
        }
        // 无「块」后缀的长链「存了5万5千5百」：至少两段才认，避免把单个「5万」类计数误判
        for m in matches("((?:\\d+(?:\\.\\d+)?\\s*(?:万|千|百|十)\\s*){2,})(?:(\\d+(?:\\.\\d+)?|[零〇一二两三四五六七八九]+)\\s*)?", in: rest) {
            let afterIdx = m.range.location + m.range.length
            let after = nsRest.substring(from: min(nsRest.length, afterIdx))
            if has("^(块|元|钱)", in: after) { continue }
            if has("^\\s*(个|杯|件|本|次|天|月|年|号|人|张|斤|只|盒|包|瓶|份|碗|位|条|毫升|升|克|米|岁|小时|分钟|秒|层|楼)", in: after) { continue }
            let full = substring(rest, m.range)
            guard let g = groups("^((?:\\d+(?:\\.\\d+)?\\s*(?:万|千|百|十)\\s*){2,})(?:(\\d+(?:\\.\\d+)?|[零〇一二两三四五六七八九]+)\\s*)?$", in: full),
                  let chain = g[1], let value = chainValue(chain, tail: g[2]),
                  value.isFinite, value > 0 else { continue }
            consider(Cand(value: (value * 100).rounded() / 100,
                          index: m.range.location, len: m.range.length, score: 8, isArabic: true))
        }

        // 3a) Arabic digits
        for m in matches("(\\d+(?:\\.\\d+)?)", in: rest) {
            let numStr = substring(rest, m.range(at: 1))
            guard var v = Double(numStr), v.isFinite, v > 0 else { continue }
            let idx = m.range.location
            var len = m.range.length
            let after = nsRest.substring(from: min(nsRest.length, idx + len))
            let beforeStart = max(0, idx - 3)
            let before = nsRest.substring(with: NSRange(location: beforeStart, length: idx - beforeStart))
            var score = 0
            if let g = groups("^\\s*(块|元)(?:([半])|([0-9零〇一二两三四五六七八九])(?:毛|角)?(?:([0-9零〇一二两三四五六七八九])分?)?)?", in: after),
               let full = g[0], !full.isEmpty {
                score += 5
                var frac = 0.0
                if g[2] != nil {
                    frac = 0.5
                } else if let d1s = g[3] {
                    let d1 = Double(d1s) ?? Double(max(0, cnDigit(Character(d1s))))
                    frac += d1 / 10
                    if let d2s = g[4] {
                        let d2 = Double(d2s) ?? Double(max(0, cnDigit(Character(d2s))))
                        frac += d2 / 100
                    }
                }
                v = ((v + frac) * 100).rounded() / 100
                len += full.utf16.count
                let tail = nsRest.substring(from: min(nsRest.length, idx + len))
                if tail.hasPrefix("钱") { len += 1 }
            } else if let g = groups("^\\s*(毛|角)(?:([0-9零〇一二两三四五六七八九])分?)?", in: after),
                      let full = g[0], !full.isEmpty {
                // 「5毛」= ¥0.5、「5毛5分」= ¥0.55
                score += 5
                v = v / 10
                if let d2s = g[2] {
                    v += (Double(d2s) ?? Double(max(0, cnDigit(Character(d2s))))) / 100
                }
                v = (v * 100).rounded() / 100
                len += full.utf16.count
            } else if has("^\\s*(块|元|钱)", in: after) {
                score += 5
            } else if has("^\\s*(百|千|万|十)", in: after) && !has("^\\s*(百|千|万|十)\\s*(块|元|钱)", in: after) {
                if let g = groups("^\\s*(百|千|万|十)", in: after), let unit = g[1] {
                    let mult: Double = unit == "十" ? 10 : (unit == "百" ? 100 : (unit == "千" ? 1000 : 10000))
                    v *= mult
                    if let full = g[0] {
                        let uOff = (full as NSString).range(of: unit).location
                        len += uOff + 1
                    }
                    let tail = nsRest.substring(from: min(nsRest.length, idx + len))
                    if let ch = tail.first, let dv = Int(String(ch)) {
                        var sub: Double = unit == "百" ? 10 : (unit == "千" ? 100 : (unit == "万" ? 1000 : 1))
                        if numStr.contains(".") { sub /= 10 }
                        v += Double(dv) * sub
                        len += 1
                    }
                }
            } else if has("^\\s*(个|杯|件|本|次|天|月|年|号|人|张|斤|只|盒|包|瓶|份|碗|位|条)", in: after) {
                score -= 4
            }
            if has(prefixBefore, in: before) { score += 3 }
            consider(Cand(value: v, index: idx, len: len, score: score, isArabic: true))
        }

        // 3b) Chinese numerals
        for m in matches("[零〇一二两三四五六七八九十百千万点]+", in: rest) {
            let run = substring(rest, m.range)
            let start = m.range.location
            let end = start + m.range.length
            let after = nsRest.substring(from: min(nsRest.length, end))
            let beforeStart = max(0, start - 3)
            let before = nsRest.substring(with: NSRange(location: beforeStart, length: start - beforeStart))
            if has("^[一两]?[起下直些样定共般]", in: run) { continue }
            if has("^[一两]?点", in: run) && !has("点[零〇一二两三四五六七八九]", in: run) { continue }
            var value = 0.0
            var len = run.utf16.count
            var score = 0
            var hadUnit = false
            if let g = groups("^(块|元|毛|角)(?:([半])|([零〇一二两三四五六七八九])(?:毛|角)?(?:([零〇一二两三四五六七八九])分?)?)?", in: after),
               let unit = g[1], let full = g[0] {
                if unit == "块" || unit == "元" {
                    value = cnToNumber(run)
                    if g[2] != nil {
                        value += 0.5
                    } else if let d1s = g[3] {
                        value += Double(max(0, cnDigit(Character(d1s)))) / 10
                        if let d2s = g[4] { value += Double(max(0, cnDigit(Character(d2s)))) / 100 }
                    }
                    len += full.utf16.count
                    hadUnit = true
                    score += 5
                    let tail = nsRest.substring(from: min(nsRest.length, end + full.utf16.count))
                    if tail.hasPrefix("钱") { len += 1 }
                } else {
                    value = cnToNumber(run) / 10
                    if let d1s = g[3] { value += Double(max(0, cnDigit(Character(d1s)))) / 100 }
                    len += full.utf16.count
                    hadUnit = true
                    score += 5
                }
            } else {
                value = cnToNumber(run)
                if has("[十百千万]", in: run) && run.count >= 2 { score += 3 }
                else if run.count == 1 && cnDigit(Character(run)) >= 0 { score -= 1 }
                if has("^\\s*(个|杯|件|本|次|天|月|年|号|人|张|斤|只|盒|包|瓶|份|碗|位|条)", in: after) { score -= 4 }
            }
            if has(prefixBefore, in: before) { score += 3 }
            value = (value * 100).rounded() / 100
            if !value.isFinite || value <= 0 { continue }
            if !hadUnit && run.count == 1 && !has("(花了|花|用了|付了|付|交|存了|存|取了|取|了)$", in: before) { continue }
            consider(Cand(value: value, index: start, len: len, score: score, isArabic: false))
        }

        guard let chosen = best, chosen.score >= 0 else {
            return VoiceParseResult(ok: false, error: "没听出金额，请加上数字，例如「奶茶 35」")
        }
        if chosen.value > 9999999 {
            return VoiceParseResult(ok: false, error: "金额太大，检查一下是不是听错了")
        }
        if chosen.value < 0.01 {
            return VoiceParseResult(ok: false, error: "金额太小了，至少 ¥0.01")
        }
        let amount = (chosen.value * 100).rounded() / 100

        // 4) category & necessity
        var category = "其他"
        var necessity: String? = nil
        if kind == "expense" {
            for (cat, words) in catRules {
                if words.contains(where: { low.contains($0) }) {
                    category = cat
                    break
                }
            }
            if !LedgerExpenseCats.categories.contains(category) { category = "其他" }
            var nec = LedgerExpenseCats.defaultNecessity(category)
            if needHints.contains(where: { low.contains($0) }) { nec = "need" }
            else if wantHints.contains(where: { low.contains($0) }) { nec = "want" }
            necessity = nec
        } else if kind == "deposit" {
            if low.contains("工资") { category = "工资结余" }
            else if has("(奖金|副业|外快|红包)", in: low) { category = "副业/奖金" }
            else if has("(利息|理财)", in: low) { category = "利息/理财" }
            else if has("(零钱|凑整)", in: low) { category = "零钱凑整" }
            else if has("(省下|省了|省)", in: low) { category = "省下消费" }
            else { category = "其他" }
        } else {
            category = low.contains("计划") ? "计划支出" : "临时周转"
        }

        // 5) note cleanup
        let leftLen = max(0, min(nsRest.length, chosen.index))
        let rightStart = max(0, min(nsRest.length, chosen.index + chosen.len))
        var note = nsRest.substring(to: leftLen) + " " + nsRest.substring(from: rightStart)
        if kind == "expense" {
            note = replace("(花了|花掉|花费|花销|用了|用掉|付了|支付|消费了|消费|支出)", with: " ", in: note)
            note = replace("花\\s*$", with: " ", in: note)
        } else if kind == "deposit" {
            note = replace("(存了|存入|存下|存进|存起来|攒了|攒下|攒够)", with: " ", in: note)
            note = replace("[存攒]\\s*$", with: " ", in: note)
            note = replace("^\\s*[存攒]", with: " ", in: note)
        } else {
            note = replace("(取了|取出|提现|取现|拿出来|提款|取)\\s*", with: " ", in: note)
        }
        note = replace("[，。,.!！?？、;；:：~～\\-—'\"“”‘’()（）]", with: " ", in: note)
        note = replace("\\s+", with: " ", in: note).trimmingCharacters(in: .whitespacesAndNewlines)
        if note.count > 20 { note = String(note.prefix(20)) }
        if note.isEmpty { note = kind == "expense" ? category : (kind == "deposit" ? "存入" : "取出") }

        return VoiceParseResult(ok: true, kind: kind, amount: amount, category: category, necessity: necessity, date: date, note: note, error: nil, raw: text)
    }
}

// MARK: - Expense analytics (same rules as web v2.2)

struct ExpensePeriodRange {
    let scope: String
    let label: String
    let start: String
    let end: String
    let prevStart: String
    let prevEnd: String
    let elapsedDays: Int
    let totalDays: Int
}

struct ExpenseCategoryStat: Identifiable {
    var id: String { name }
    let name: String
    let amount: Double
    let pct: Double
}

struct ExpenseBucket: Identifiable {
    var id: String { key }
    let key: String
    let label: String
    let start: String
    let end: String
    let isCurrent: Bool
    let total: Double
    let count: Int
}

struct ExpenseTopItem: Identifiable {
    let id: String
    let category: String
    let note: String
    let amount: Double
    var label: String { note.isEmpty ? category : note }
    var displayLabel: String { (note.isEmpty || note == category) ? category : category + " · " + note }
}

struct ExpenseFrequent {
    let isNote: Bool
    let name: String
    let count: Int
    let total: Double
}

struct ExpenseAnalysis {
    let scope: String
    let period: ExpensePeriodRange
    let total: Double
    let count: Int
    let hasData: Bool
    let needAmount: Double
    let needPct: Double
    let needCats: [ExpenseCategoryStat]
    let flexAmount: Double
    let flexPct: Double
    let flexCats: [ExpenseCategoryStat]
    let flexFrequent: [ExpenseFrequent]
    let wantAmount: Double
    let wantPct: Double
    let wantCats: [ExpenseCategoryStat]
    let wantItems: [ExpenseTopItem]
    let half: Double
    let all: Double
    let etaDaysA: Int
    let etaDaysB: Int
}

enum ExpenseAnalytics {
    private static let cal: Calendar = {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = .autoupdatingCurrent
        return cal
    }()

    static func addDays(_ dateStr: String, _ n: Int) -> String {
        guard let d = DayDate.parse(dateStr) else { return DayDate.todayStr() }
        let x = cal.date(byAdding: .day, value: n, to: d) ?? d
        return DayDate.string(from: x)
    }

    static func weekStartStr(_ now: Date = Date()) -> String {
        let today = cal.startOfDay(for: now)
        let weekday = cal.component(.weekday, from: today) // 1 = Sunday
        let offset = (weekday + 5) % 7
        let monday = cal.date(byAdding: .day, value: -offset, to: today) ?? today
        return DayDate.string(from: monday)
    }

    // v2.4.6：周期区间按「scope + 当天日期」缓存，切页 / 输入时不再反复跑 DateFormatter 与日历计算
    private static let periodLock = NSLock()
    private static var periodCache: [String: ExpensePeriodRange] = [:]

    static func period(scope: String, now: Date = Date()) -> ExpensePeriodRange {
        let today = DayDate.string(from: now)
        let key = scope + "|" + today
        periodLock.lock()
        if let cached = periodCache[key] {
            periodLock.unlock()
            return cached
        }
        periodLock.unlock()
        let computed = computePeriod(scope: scope, today: today, now: now)
        periodLock.lock()
        if periodCache.count > 32 { periodCache.removeAll() }
        periodCache[key] = computed
        periodLock.unlock()
        return computed
    }

    private static func computePeriod(scope: String, today: String, now: Date) -> ExpensePeriodRange {
        if scope == "week" {
            let start = weekStartStr(now)
            let end = addDays(start, 6)
            let prevStart = addDays(start, -7)
            let prevEnd = addDays(start, -1)
            let elapsed = min(7, max(1, (DayDate.daysBetween(start, today) ?? 0) + 1))
            return ExpensePeriodRange(scope: "week", label: "本周", start: start, end: end, prevStart: prevStart, prevEnd: prevEnd, elapsedDays: elapsed, totalDays: 7)
        }
        let comps = cal.dateComponents([.year, .month], from: now)
        let y = comps.year ?? 2026
        let m = comps.month ?? 1
        let start = String(format: "%04d-%02d-01", y, m)
        let dayRange = cal.range(of: .day, in: .month, for: now)
        let totalDays = dayRange?.count ?? 30
        let end = String(format: "%04d-%02d-%02d", y, m, totalDays)
        let prevComps = cal.dateComponents([.year, .month], from: cal.date(byAdding: .month, value: -1, to: now) ?? now)
        let py = prevComps.year ?? y
        let pm = prevComps.month ?? m
        let prevStart = String(format: "%04d-%02d-01", py, pm)
        let prevDays = cal.range(of: .day, in: .month, for: cal.date(from: DateComponents(year: py, month: pm, day: 1)) ?? now)?.count ?? 30
        let prevEnd = String(format: "%04d-%02d-%02d", py, pm, prevDays)
        let day = cal.component(.day, from: now)
        let elapsed = min(totalDays, max(1, day))
        return ExpensePeriodRange(scope: "month", label: "本月", start: start, end: end, prevStart: prevStart, prevEnd: prevEnd, elapsedDays: elapsed, totalDays: totalDays)
    }

    static func inRange(_ expenses: [Expense], start: String, end: String) -> [Expense] {
        // 未来日期的支出（语音/导入产生）不提前计入本周/本月
        let cappedEnd = min(end, DayDate.todayStr())
        return expenses.filter { $0.date >= start && $0.date <= cappedEnd }
    }

    static func sum(_ list: [Expense]) -> Double {
        Money.round2(list.reduce(0) { $0 + $1.amount })
    }

    static func buckets(expenses: [Expense], mode: String, count: Int = 6, now: Date = Date()) -> [ExpenseBucket] {
        var out: [ExpenseBucket] = []
        if mode == "week" {
            let curStart = weekStartStr(now)
            for i in stride(from: count - 1, through: 0, by: -1) {
                let s = addDays(curStart, -7 * i)
                let e = addDays(s, 6)
                let list = inRange(expenses, start: s, end: e)
                out.append(ExpenseBucket(key: s, label: DayDate.shortDate(s), start: s, end: e, isCurrent: i == 0, total: sum(list), count: list.count))
            }
        } else {
            for i in stride(from: count - 1, through: 0, by: -1) {
                let d = cal.date(byAdding: .month, value: -i, to: now) ?? now
                let comps = cal.dateComponents([.year, .month], from: d)
                let y = comps.year ?? 2026
                let m = comps.month ?? 1
                let s = String(format: "%04d-%02d-01", y, m)
                let days = cal.range(of: .day, in: .month, for: d)?.count ?? 30
                let e = String(format: "%04d-%02d-%02d", y, m, days)
                let list = inRange(expenses, start: s, end: e)
                out.append(ExpenseBucket(key: String(format: "%04d-%02d", y, m), label: "\(m)月", start: s, end: e, isCurrent: i == 0, total: sum(list), count: list.count))
            }
        }
        return out
    }

    static func categoryStats(_ list: [Expense]) -> (total: Double, rows: [ExpenseCategoryStat]) {
        var map: [String: Double] = [:]
        var total = 0.0
        for e in list {
            map[e.category, default: 0] += e.amount
            total += e.amount
        }
        let totalR = Money.round2(total)
        let rows = map.map { (name: $0.key, amount: Money.round2($0.value)) }
            .sorted { $0.amount > $1.amount }
            .map { ExpenseCategoryStat(name: $0.name, amount: $0.amount, pct: total > 0 ? $0.amount / total * 100 : 0) }
        return (totalR, rows)
    }

    static func pacePerDay(records: [LedgerRecord], goal: Goal, now: Date = Date()) -> Double {
        let target = goal.target
        let saved = LedgerStateV2.saved(of: goal, in: records)
        if target <= 0 || saved >= target { return 0 }
        let today = DayDate.string(from: now)
        let dates = records.filter { $0.goalId == goal.id && !$0.date.isEmpty && $0.date <= today }.map { $0.date }.sorted()
        var windowDays = 30
        if let first = dates.first, let elapsed = DayDate.daysBetween(first, today) {
            windowDays = min(30, max(1, elapsed + 1))
        }
        let cutoffDate = cal.date(byAdding: .day, value: -(windowDays - 1), to: now) ?? now
        let cutoffStr = DayDate.string(from: cutoffDate)
        var net = 0.0
        for r in records where r.goalId == goal.id && r.date >= cutoffStr && r.date <= today {
            net += r.isOut ? -r.amount : r.amount
        }
        return net / Double(windowDays)
    }

    static func analysis(expenses: [Expense], records: [LedgerRecord], goal: Goal?, scope: String, now: Date = Date()) -> ExpenseAnalysis {
        let period = period(scope: scope, now: now)
        let list = inRange(expenses, start: period.start, end: period.end)
        let total = sum(list)

        func sub(_ key: String) -> (amount: Double, pct: Double, cats: [ExpenseCategoryStat]) {
            let filtered = list.filter { $0.necessity == key }
            let amt = sum(filtered)
            let pct = total > 0 ? (amt / total * 1000).rounded() / 10 : 0
            return (amt, pct, categoryStats(filtered).rows)
        }
        let need = sub("need")
        let flex = sub("flex")
        let want = sub("want")

        // Flex high-frequency: same note >= 3 times, otherwise same category >= 3 times.
        let flexList = list.filter { $0.necessity == "flex" }
        var noteMap: [String: (count: Int, total: Double)] = [:]
        for e in flexList {
            let n = e.note.trimmingCharacters(in: .whitespacesAndNewlines)
            if n.isEmpty { continue }
            var cur = noteMap[n] ?? (0, 0)
            cur.count += 1
            cur.total = Money.round2(cur.total + e.amount)
            noteMap[n] = cur
        }
        let noteHits = noteMap.filter { $0.value.count >= 3 }.sorted {
            $0.value.total != $1.value.total ? $0.value.total > $1.value.total : $0.value.count > $1.value.count
        }
        var catHits: [(category: String, count: Int, total: Double)] = []
        for c in flex.cats {
            let cnt = flexList.filter { $0.category == c.name }.count
            if cnt >= 3 { catHits.append((c.name, cnt, c.amount)) }
        }
        catHits.sort { $0.total != $1.total ? $0.total > $1.total : $0.count > $1.count }
        var frequent: [ExpenseFrequent] = []
        if let top = noteHits.first {
            frequent.append(ExpenseFrequent(isNote: true, name: top.key, count: top.value.count, total: top.value.total))
        }
        if let topCat = catHits.first, noteHits.isEmpty || topCat.count > (noteHits.first?.value.count ?? 0) {
            frequent.append(ExpenseFrequent(isNote: false, name: topCat.category, count: topCat.count, total: topCat.total))
        }

        let wantItems = list.filter { $0.necessity == "want" }
            .sorted { $0.amount != $1.amount ? $0.amount > $1.amount : $0.createdAt > $1.createdAt }
            .prefix(3)
            .map { ExpenseTopItem(id: $0.id, category: $0.category, note: $0.note, amount: $0.amount) }

        let half = Money.round2(want.amount / 2)
        let all = Money.round2(want.amount)
        var etaA = 0
        var etaB = 0
        if let g = goal, want.amount > 0 {
            let perDay = pacePerDay(records: records, goal: g, now: now)
            let rem = max(0, g.target - LedgerStateV2.saved(of: g, in: records))
            if perDay > 0.01 && rem > 0 {
                let curDays = Int(min(36500, ceil(rem / perDay)))
                etaA = min(curDays, Int(min(36500, floor(half / perDay))))
                etaB = min(curDays, Int(min(36500, floor(all / perDay))))
            }
        }

        return ExpenseAnalysis(
            scope: scope, period: period, total: total, count: list.count, hasData: !list.isEmpty,
            needAmount: need.amount, needPct: need.pct, needCats: need.cats,
            flexAmount: flex.amount, flexPct: flex.pct, flexCats: flex.cats, flexFrequent: frequent,
            wantAmount: want.amount, wantPct: want.pct, wantCats: want.cats, wantItems: Array(wantItems),
            half: half, all: all, etaDaysA: etaA, etaDaysB: etaB
        )
    }
}

import SwiftUI
import Charts

struct MonthPoint: Identifiable {
    let id: String
    let label: String
    let dep: Double
    let net: Double
}

struct CumPoint: Identifiable {
    let id: String
    let date: Date
    let cum: Double
}

struct CategoryRow: Identifiable {
    let id: String
    let name: String
    let amount: Double
    let pct: Double
}

struct StatsView: View {
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var router: AppRouter
    @Environment(\.horizontalSizeClass) private var hSize

    private var statsTab: String { router.statsSection }
    private var isRegular: Bool { hSize == .regular }

    // MARK: Data

    private var monthPoints: [MonthPoint] {
        let cal = DayDate.calendar
        let now = Date()
        let comps = cal.dateComponents([.year, .month], from: now)
        let baseYear = comps.year ?? 2026
        let baseMonth = comps.month ?? 1

        var totals: [String: (dep: Double, out: Double)] = [:]
        for r in store.state.records {
            let key = DayDate.monthKey(r.date)
            guard key.count == 7 else { continue }
            var t = totals[key] ?? (0, 0)
            if r.isOut { t.out += r.amount } else { t.dep += r.amount }
            totals[key] = t
        }

        var out: [MonthPoint] = []
        for offset in stride(from: 5, through: 0, by: -1) {
            var m = baseMonth - offset
            var y = baseYear
            while m <= 0 {
                m += 12
                y -= 1
            }
            let key = String(format: "%04d-%02d", y, m)
            let t = totals[key] ?? (0, 0)
            out.append(MonthPoint(id: key, label: "\(m)月",
                                  dep: Money.round2(t.dep),
                                  net: Money.round2(t.dep - t.out)))
        }
        return out
    }

    private var hasBarData: Bool {
        monthPoints.contains { $0.dep > 0 || $0.net != 0 }
    }

    private var cumPoints: [CumPoint] {
        var byDate: [String: Double] = [:]
        for r in store.state.records where DayDate.isValid(r.date) {
            byDate[r.date, default: 0] += r.isOut ? -r.amount : r.amount
        }
        let dates = byDate.keys.sorted()
        guard !dates.isEmpty else { return [] }
        var cum = 0.0
        var pts: [CumPoint] = []
        for d in dates {
            cum = Money.round2(cum + (byDate[d] ?? 0))
            if let dt = DayDate.parse(d) {
                pts.append(CumPoint(id: d, date: dt, cum: cum))
            }
        }
        return pts
    }

    private var categoryRows: [CategoryRow] {
        var map: [String: Double] = [:]
        var totalIn = 0.0
        for r in store.state.records where !r.isOut {
            let c = r.category.isEmpty ? "其他" : r.category
            map[c, default: 0] += r.amount
            totalIn += r.amount
        }
        let rows = map.map { (name: $0.key, amount: Money.round2($0.value)) }
            .sorted { $0.amount > $1.amount }
            .map { item in
                CategoryRow(id: item.name, name: item.name, amount: item.amount,
                            pct: totalIn > 0 ? item.amount / totalIn * 100.0 : 0)
            }
        return rows
    }

    private var totalIn: Double {
        Money.round2(store.state.records.filter { !$0.isOut }.reduce(0) { $0 + $1.amount })
    }

    private var totalOut: Double {
        Money.round2(store.state.records.filter { $0.isOut }.reduce(0) { $0 + $1.amount })
    }

    // MARK: Body

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                statsSubTabs
                if statsTab == "expense" {
                    ExpenseStatsView()
                } else {
                    saveContent
                }
            }
            .frame(maxWidth: 1120)
            .frame(maxWidth: .infinity)
            .padding(16)
        }
        .background(BackgroundView())
        .navigationTitle("统计")
    }

    @ViewBuilder
    private var statsSubTabs: some View {
        if #available(iOS 26.0, *) {
            GlassGroup(spacing: 4) {
                HStack(spacing: 6) {
                    statsSubTabButton("💰 存钱", "save")
                    statsSubTabButton("💸 花钱", "expense")
                }
            }
        } else {
            HStack(spacing: 4) {
                statsSubTabButton("💰 存钱", "save")
                statsSubTabButton("💸 花钱", "expense")
            }
            .padding(4)
            .background(Theme.controlFillSoft, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(Theme.stroke, lineWidth: 1)
            )
        }
    }

    private func statsSubTabButton(_ title: String, _ key: String) -> some View {
        let on = statsTab == key
        let tint = key == "expense" ? Theme.coral : Theme.mint
        return Button {
            router.statsSection = key
        } label: {
            Text(title)
                .font(.footnote.weight(.semibold))
                .frame(maxWidth: .infinity, minHeight: 44)
                .foregroundStyle(on ? tint : Theme.subtext)
                .ledgerGlassChip(tint: tint, isSelected: on, shape: .capsule)
                .contentShape(Capsule())
        }
        .buttonStyle(GlassChipButtonStyle(scale: 0.97))
    }

    @ViewBuilder
    private var saveContent: some View {
        statGrid

        if isRegular {
            HStack(alignment: .top, spacing: 14) {
                barCard
                cumCard
            }
        } else {
            barCard
            cumCard
        }

        categoryCard
    }

    private var statGrid: some View {
        Group {
            if isRegular {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 200), spacing: 12)], spacing: 12) {
                    statCards
                }
            } else {
                VStack(spacing: 12) {
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                        StatCard(title: "本月净存入", value: Money.s(store.monthNetNow), caption: DayDate.monthLabelNow())
                        StatCard(title: "本周存入", value: Money.s(store.weekDepositNow), caption: "从周一起算")
                        StatCard(title: "连续存钱天数", value: "\(store.streakDays) 天", caption: streakCaption)
                        StatCard(title: "累计记录", value: "\(store.state.records.count) 笔", caption: store.firstRecordDateText)
                    }
                    etaCard
                }
            }
        }
    }

    @ViewBuilder
    private var statCards: some View {
        StatCard(title: "本月净存入", value: Money.s(store.monthNetNow), caption: DayDate.monthLabelNow())
        StatCard(title: "本周存入", value: Money.s(store.weekDepositNow), caption: "从周一起算")
        StatCard(title: "连续存钱天数", value: "\(store.streakDays) 天", caption: streakCaption)
        StatCard(title: "累计记录", value: "\(store.state.records.count) 笔", caption: store.firstRecordDateText)
        etaCard
    }

    private var streakCaption: String {
        if store.streakDays > 1 { return "节奏很稳" }
        if store.streakDays == 1 { return "今天已打卡" }
        return "今天存一笔就算开始"
    }

    private var etaCard: some View {
        let g = store.currentGoal
        let caption = (g?.name ?? "还没有目标") + " · 按最近节奏估算"
        return StatCard(title: "当前目标预计达成", value: store.etaText(for: g), caption: caption, highlight: true)
    }

    private var barCard: some View {
        let pts = monthPoints
        let hasData = pts.contains { $0.dep > 0 || $0.net != 0 }
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("近 6 个月").font(.headline).foregroundStyle(Theme.text)
                Spacer()
                HStack(spacing: 10) {
                    legendDot(Theme.mint, "存入")
                    legendDot(Theme.gold, "净存入")
                }
            }
            if hasData {
                MonthlyBarChartView(points: pts)
            } else {
                Text("记下第一笔，这里就会长出柱子。")
                    .font(.footnote)
                    .foregroundStyle(Theme.subtext)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 70)
            }
        }
        .card()
    }

    private var cumCard: some View {
        let pts = cumPoints
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("累计存钱曲线").font(.headline).foregroundStyle(Theme.text)
                Spacer()
                Text(Money.s(store.totalNet))
                    .font(.footnote.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(Theme.mint)
            }
            if pts.isEmpty {
                Text("还没有数据。")
                    .font(.footnote)
                    .foregroundStyle(Theme.subtext)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 70)
            } else {
                CumulativeChartView(points: pts)
            }
        }
        .card()
    }

    private var categoryCard: some View {
        let rows = categoryRows
        let tIn = totalIn
        let tOut = totalOut
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("钱从哪来").font(.headline).foregroundStyle(Theme.text)
                Spacer()
                Text("分类构成").font(.caption2).foregroundStyle(Theme.subtext)
            }
            CategoryBreakdownView(rows: rows, totalIn: tIn, totalOut: tOut)
        }
        .card()
    }

    private func legendDot(_ color: Color, _ text: String) -> some View {
        HStack(spacing: 4) {
            Circle().fill(color).frame(width: 8, height: 8)
            Text(text).font(.caption2).foregroundStyle(Theme.subtext)
        }
    }
}

// MARK: - 6-month bar chart

struct MonthlyBarChartView: View {
    let points: [MonthPoint]

    private var labels: [String] { points.map { $0.label } }

    private var yDomain: ClosedRange<Double> {
        let lows = points.map { min($0.dep, $0.net, 0) }
        let highs = points.map { max($0.dep, $0.net, 0) }
        let low = lows.min() ?? 0
        let high = highs.max() ?? 1
        return low...(high > low ? high : low + 1)
    }

    var body: some View {
        Chart {
            ForEach(points) { p in
                BarMark(x: .value("月份", p.label), y: .value("金额", p.dep))
                    .foregroundStyle(Theme.mint)
                    .cornerRadius(3)
                    .position(by: .value("系列", "存入"))
                BarMark(x: .value("月份", p.label), y: .value("金额", p.net))
                    .foregroundStyle(Theme.gold)
                    .cornerRadius(3)
                    .position(by: .value("系列", "净存入"))
            }
        }
        .chartXScale(domain: labels)
        .chartYScale(domain: yDomain)
        .chartXAxis {
            AxisMarks(values: .automatic) { value in
                AxisValueLabel {
                    if let s = value.as(String.self) {
                        Text(s).font(.caption2).foregroundStyle(Theme.subtext)
                    }
                }
            }
        }
        .chartYAxis {
            AxisMarks(position: .leading, values: .automatic(desiredCount: 4)) { value in
                AxisGridLine().foregroundStyle(Theme.chartGrid)
                AxisValueLabel {
                    if let v = value.as(Double.self) {
                        Text(Money.shortNum(v)).font(.caption2).foregroundStyle(Theme.subtext)
                    }
                }
            }
        }
        .frame(height: 200)
    }
}

// MARK: - Cumulative savings chart

struct CumulativeChartView: View {
    let points: [CumPoint]

    private var firstDate: Date { points.first?.date ?? Date() }
    private var lastDate: Date { points.last?.date ?? firstDate }
    private var lastPoint: CumPoint? { points.last }
    private var allNonNegative: Bool { points.allSatisfy { $0.cum >= 0 } }

    private var xDomain: ClosedRange<Date> {
        let a = firstDate
        let b = lastDate
        return a...(b > a ? b : DayDate.addDays(1, from: a))
    }

    private var yDomain: ClosedRange<Double> {
        let vals = points.map { $0.cum }
        let low = min(0, vals.min() ?? 0)
        let highRaw = max(0, vals.max() ?? 0)
        let high = highRaw > low ? highRaw : low + 1
        return low...high
    }

    var body: some View {
        Chart {
            if allNonNegative {
                ForEach(points) { p in
                    AreaMark(x: .value("日期", p.date), y: .value("累计", p.cum))
                        .interpolationMethod(.monotone)
                        .foregroundStyle(
                            LinearGradient(colors: [Theme.mint.opacity(0.34), Theme.mint.opacity(0.0)],
                                           startPoint: .top, endPoint: .bottom)
                        )
                }
            }
            ForEach(points) { p in
                LineMark(x: .value("日期", p.date), y: .value("累计", p.cum))
                    .interpolationMethod(.monotone)
                    .foregroundStyle(Theme.mint)
                    .lineStyle(StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round))
            }
            if let lp = lastPoint {
                PointMark(x: .value("日期", lp.date), y: .value("累计", lp.cum))
                    .foregroundStyle(Theme.mint)
                    .symbolSize(60)
            }
        }
        .chartXScale(domain: xDomain)
        .chartYScale(domain: yDomain)
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 4)) { value in
                AxisValueLabel {
                    if let d = value.as(Date.self) {
                        Text(shortDayLabel(d)).font(.caption2).foregroundStyle(Theme.subtext)
                    }
                }
            }
        }
        .chartYAxis {
            AxisMarks(position: .leading, values: .automatic(desiredCount: 4)) { value in
                AxisGridLine().foregroundStyle(Theme.chartGrid)
                AxisValueLabel {
                    if let v = value.as(Double.self) {
                        Text(Money.shortNum(v)).font(.caption2).foregroundStyle(Theme.subtext)
                    }
                }
            }
        }
        .frame(height: 185)
    }

    private func shortDayLabel(_ d: Date) -> String {
        let comps = DayDate.calendar.dateComponents([.month, .day], from: d)
        return "\(comps.month ?? 0)/\(comps.day ?? 0)"
    }
}

// MARK: - Category breakdown horizontal bars

struct CategoryBreakdownView: View {
    let rows: [CategoryRow]
    let totalIn: Double
    let totalOut: Double

    private let colors: [Color] = [
        Theme.mint, Theme.gold, Theme.sky,
        Theme.chartPeach, Theme.chartLavender,
        Theme.chartSage, Theme.chartRose
    ]

    var body: some View {
        if rows.isEmpty {
            Text("还没有存入记录。")
                .font(.footnote)
                .foregroundStyle(Theme.subtext)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 18)
        } else {
            VStack(alignment: .leading, spacing: 12) {
                ForEach(rows.indices, id: \.self) { idx in
                    let row = rows[idx]
                    VStack(alignment: .leading, spacing: 5) {
                        HStack {
                            Text(row.name)
                                .font(.footnote.weight(.medium))
                                .foregroundStyle(Theme.text)
                            Spacer()
                            Text(Money.s(row.amount) + " · " + pctText(row.pct))
                                .font(.caption2)
                                .monospacedDigit()
                                .foregroundStyle(Theme.subtext)
                        }
                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule().fill(Theme.barTrack)
                                Capsule()
                                    .fill(colors[idx % colors.count])
                                    .frame(width: max(0, min(1, row.pct / 100)) * geo.size.width)
                            }
                        }
                        .frame(height: 8)
                    }
                }
                Text("存入合计 " + Money.s(totalIn) + (totalOut > 0 ? " · 取出合计 " + Money.s(totalOut) : ""))
                    .font(.caption2)
                    .foregroundStyle(Theme.subtext)
            }
        }
    }

    private func pctText(_ p: Double) -> String {
        let safe = p.isFinite ? p : 0
        return safe >= 10 ? String(format: "%.0f%%", safe) : String(format: "%.1f%%", safe)
    }
}

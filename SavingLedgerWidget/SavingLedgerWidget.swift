import WidgetKit
import SwiftUI
import UIKit

// MARK: - Timeline

struct SavingLedgerEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot?
}

struct SavingLedgerProvider: TimelineProvider {
    /// 快照是主 App 同步那一刻的值：跨月后「本月花出」应归零，
    /// 快照超过一天没更新时连签天数已不可信，一并清零，避免小组件长期显示旧账。
    static func adjusted(_ snap: WidgetSnapshot?, at now: Date = Date()) -> WidgetSnapshot? {
        guard var s = snap, s.updatedAt > 0 else { return snap }
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = .autoupdatingCurrent
        // updatedAt 在未来（改过时钟）时按现在算，避免误清本月花出
        let updated = min(Date(timeIntervalSince1970: s.updatedAt), now)
        let u = cal.dateComponents([.year, .month], from: updated)
        let n = cal.dateComponents([.year, .month], from: now)
        if u.year != n.year || u.month != n.month {
            s.monthSpent = 0
        }
        let days = cal.dateComponents([.day], from: cal.startOfDay(for: updated), to: cal.startOfDay(for: now)).day ?? 0
        if days > 1 {
            s.streakDays = 0
        }
        return s
    }

    func placeholder(in context: Context) -> SavingLedgerEntry {
        SavingLedgerEntry(date: Date(), snapshot: WidgetSnapshot.sample)
    }

    func getSnapshot(in context: Context, completion: @escaping (SavingLedgerEntry) -> Void) {
        if context.isPreview {
            completion(SavingLedgerEntry(date: Date(), snapshot: WidgetSnapshot.sample))
        } else {
            completion(SavingLedgerEntry(date: Date(), snapshot: Self.adjusted(WidgetSharedStore.load())))
        }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<SavingLedgerEntry>) -> Void) {
        let now = Date()
        let snap = WidgetSharedStore.load()
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = .autoupdatingCurrent
        // 额外排下个午夜与下月 1 日两个 entry：跨天清连签、跨月清本月花出
        // 不依赖系统在边界时刻恰好重新生成 timeline
        var dates = [now]
        if let midnight = cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: now)) {
            dates.append(midnight)
        }
        let comps = cal.dateComponents([.year, .month], from: now)
        if let monthStart = cal.date(from: comps),
           let nextMonth = cal.date(byAdding: .month, value: 1, to: monthStart) {
            dates.append(nextMonth)
        }
        let entries = Array(Set(dates)).sorted().map {
            SavingLedgerEntry(date: $0, snapshot: Self.adjusted(snap, at: $0))
        }
        let next = cal.date(byAdding: .minute, value: 30, to: now) ?? now.addingTimeInterval(1800)
        completion(Timeline(entries: entries, policy: .after(next)))
    }
}

// MARK: - Palette

private func widgetDyn(_ light: UInt32, _ dark: UInt32, alpha: CGFloat = 1) -> Color {
    Color(UIColor { traits in
        let hex = traits.userInterfaceStyle == .dark ? dark : light
        let r = CGFloat((hex >> 16) & 0xff) / 255.0
        let g = CGFloat((hex >> 8) & 0xff) / 255.0
        let b = CGFloat(hex & 0xff) / 255.0
        return UIColor(red: r, green: g, blue: b, alpha: alpha)
    })
}

struct WidgetPalette {
    let accent: Color
    let accentHi: Color
    let text: Color
    let subtext: Color
    let coral: Color
    let gold: Color
    let track: Color
    let stroke: Color
    let bgTop: Color
    let bgMid: Color
    let bgBottom: Color

    static func forAccent(_ key: String) -> WidgetPalette {
        let pair: (light: UInt32, dark: UInt32)
        let hiPair: (light: UInt32, dark: UInt32)
        let bgTopPair: (light: UInt32, dark: UInt32)
        let bgMidPair: (light: UInt32, dark: UInt32)
        let bgBottomPair: (light: UInt32, dark: UInt32)
        // v2.4.9：夜间背景收敛到与 App 新卡面 #101B18 一致的深曜石松绿；白天主题色跟进奶油鼠尾草 × 深松绿 × 暖橘
        switch key {
        case "sky":
            pair = (0x2F5D8C, 0x7FB0DE); hiPair = (0x24486B, 0xA8CBEB)
            bgTopPair = (0xEDF2F7, 0x15221F); bgMidPair = (0xF5F8FA, 0x121E1A); bgBottomPair = (0xFFFFFF, 0x101B18)
        case "amber":
            pair = (0x9A6516, 0xE8B364); hiPair = (0x6F4810, 0xF3D391)
            bgTopPair = (0xFBF4E8, 0x231C14); bgMidPair = (0xFDF8F0, 0x171B17); bgBottomPair = (0xFFFFFF, 0x101B18)
        case "violet":
            pair = (0x5B4B8A, 0xA99BD4); hiPair = (0x3E3363, 0xC9BFE8)
            bgTopPair = (0xF4F1F8, 0x1B1B26); bgMidPair = (0xF8F6FB, 0x151A1D); bgBottomPair = (0xFFFFFF, 0x101B18)
        case "coral":
            pair = (0xC2571C, 0xEE8A52); hiPair = (0x8F3D12, 0xF4B182)
            bgTopPair = (0xFBF0E6, 0x241B16); bgMidPair = (0xFDF7F1, 0x1B1614); bgBottomPair = (0xFFFBF6, 0x101B18)
        default:
            pair = (0x0E7C5A, 0x34D399); hiPair = (0x0F3D31, 0x6EE7B7)
            bgTopPair = (0xEAF4EE, 0x0F302C); bgMidPair = (0xF4F9F5, 0x0D1F1B); bgBottomPair = (0xFFFFFF, 0x101B18)
        }
        return WidgetPalette(
            accent: widgetDyn(pair.light, pair.dark),
            accentHi: widgetDyn(hiPair.light, hiPair.dark),
            text: widgetDyn(0x0F2A22, 0xF2F7F4),
            subtext: widgetDyn(0x5A6B63, 0x9AAFA6),
            coral: widgetDyn(0xC2571C, 0xEE8A52),
            gold: widgetDyn(0x9A6516, 0xE8B364),
            track: widgetDyn(0x0F3D31, 0xFFFFFF, alpha: 0.09),
            stroke: widgetDyn(0x0F3D31, 0xFFFFFF, alpha: 0.08),
            bgTop: widgetDyn(bgTopPair.light, bgTopPair.dark),
            bgMid: widgetDyn(bgMidPair.light, bgMidPair.dark),
            bgBottom: widgetDyn(bgBottomPair.light, bgBottomPair.dark)
        )
    }
}

// MARK: - Formatting helpers

private func percentText(_ p: Double) -> String {
    let v = p.isFinite ? p : 0
    return "\(Int((max(0, min(1, v)) * 100).rounded()))%"
}

private enum WidgetMoneyFormatters {
    static let integer: NumberFormatter = {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.locale = Locale(identifier: "zh_CN")
        f.maximumFractionDigits = 0
        f.minimumFractionDigits = 0
        return f
    }()
    static let decimal: NumberFormatter = {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.locale = Locale(identifier: "zh_CN")
        f.maximumFractionDigits = 2
        f.minimumFractionDigits = 0
        return f
    }()
}

private func moneyText(_ value: Double) -> String {
    let v = value.isFinite ? value : 0
    let f = abs(v - v.rounded()) < 0.005 ? WidgetMoneyFormatters.integer : WidgetMoneyFormatters.decimal
    let s = f.string(from: NSNumber(value: v)) ?? String(format: "%.0f", v)
    return "¥" + s
}

/// 去掉状态文字里的 emoji 前缀也没关系，直接展示；太长时由 lineLimit 截断。
private func cleanStatus(_ text: String) -> String {
    text.trimmingCharacters(in: .whitespacesAndNewlines)
}

// MARK: - iOS 16 / 17 compatibility helpers

extension View {
    @ViewBuilder
    func widgetContainerBackground<Background: View>(@ViewBuilder _ background: () -> Background) -> some View {
        if #available(iOS 17.0, *) {
            self.containerBackground(for: .widget) { background() }
        } else {
            self.background(background())
        }
    }

    @ViewBuilder
    func widgetClearBackground() -> some View {
        if #available(iOS 17.0, *) {
            self.containerBackground(for: .widget) { Color.clear }
        } else {
            self
        }
    }

    /// iOS 17 起系统自带 16pt 内容边距；iOS 16 需要自己加内边距。
    @ViewBuilder
    func widgetAdaptivePadding(_ pad: CGFloat = 14) -> some View {
        if #available(iOS 17.0, *) {
            self
        } else {
            self.padding(pad)
        }
    }
}

// MARK: - Shared visual pieces

struct WidgetBackdrop: View {
    let palette: WidgetPalette

    var body: some View {
        ZStack {
            LinearGradient(colors: [palette.bgTop, palette.bgMid, palette.bgBottom], startPoint: .topLeading, endPoint: .bottomTrailing)
            RadialGradient(colors: [palette.accent.opacity(0.26), Color.clear], center: .topTrailing, startRadius: 2, endRadius: 220)
            RadialGradient(colors: [palette.accentHi.opacity(0.14), Color.clear], center: .bottomLeading, startRadius: 2, endRadius: 160)
        }
    }
}

struct WidgetRing: View {
    let percent: Double
    let palette: WidgetPalette
    var lineWidth: CGFloat = 8

    private var clamped: Double {
        let v = percent.isFinite ? percent : 0
        return max(0, min(1, v))
    }

    var body: some View {
        GeometryReader { geo in
            let size = min(geo.size.width, geo.size.height)
            let r = max(1, (size - lineWidth) / 2)
            let cx = size / 2
            let cy = size / 2
            let angle = (clamped * 360.0 - 90.0) * Double.pi / 180.0
            let ex = cx + r * CGFloat(cos(angle))
            let ey = cy + r * CGFloat(sin(angle))
            ZStack {
                Circle()
                    .stroke(palette.track, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                Circle()
                    .trim(from: 0, to: CGFloat(max(clamped, 0.0001)))
                    .stroke(
                        AngularGradient(
                            gradient: Gradient(colors: [palette.accentHi, palette.accent, palette.accent]),
                            center: .center,
                            startAngle: .degrees(-90),
                            endAngle: .degrees(270)
                        ),
                        style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
                    .shadow(color: palette.accent.opacity(0.45), radius: 4)
                if clamped > 0.004 {
                    Circle()
                        .fill(palette.accent.opacity(0.22))
                        .frame(width: lineWidth * 2.4, height: lineWidth * 2.4)
                        .position(x: ex, y: ey)
                    Circle()
                        .fill(palette.accentHi)
                        .frame(width: lineWidth * 1.25, height: lineWidth * 1.25)
                        .overlay(Circle().stroke(Color.white.opacity(0.95), lineWidth: 1.2))
                        .position(x: ex, y: ey)
                        .shadow(color: palette.accent.opacity(0.85), radius: 3)
                }
            }
            .frame(width: size, height: size)
            .position(x: geo.size.width / 2, y: geo.size.height / 2)
        }
    }
}

private func statusDotColor(_ kind: String, palette: WidgetPalette) -> Color {
    if kind == "rest" { return widgetDyn(0x1D4ED8, 0x60A5FA) }
    if kind == "soft" { return palette.gold }
    return palette.accent
}

// MARK: - Small widget

struct SmallWidgetView: View {
    let snapshot: WidgetSnapshot?
    let palette: WidgetPalette

    var body: some View {
        Group {
            if let snap = snapshot, let goal = snap.goal {
                goalContent(goal)
            } else if snapshot != nil {
                noGoalContent
            } else {
                fallbackContent
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .widgetAdaptivePadding(14)
    }

    private func goalContent(_ goal: WidgetSnapshot.GoalInfo) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 4) {
                Text(goal.emoji)
                    .font(.system(size: 14))
                Text(goal.name)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(palette.text)
                    .lineLimit(1)
                Spacer(minLength: 0)
                Circle()
                    .fill(statusDotColor(goal.statusKind, palette: palette))
                    .frame(width: 7, height: 7)
            }
            ZStack {
                WidgetRing(percent: goal.percent, palette: palette, lineWidth: 9)
                VStack(spacing: 0) {
                    Text(percentText(goal.percent))
                        .font(.system(size: 21, weight: .heavy, design: .rounded))
                        .foregroundStyle(palette.text)
                    Text(moneyText(goal.saved))
                        .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(palette.accent)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                .padding(.horizontal, 8)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.vertical, 2)
            Text(cleanStatus(goal.statusText))
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(palette.subtext)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
    }

    private var noGoalContent: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("🌱").font(.system(size: 24))
            Text("还没有目标")
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(palette.text)
            Text("打开 App 新建一个目标，这里就会显示进度。")
                .font(.system(size: 10.5))
                .foregroundStyle(palette.subtext)
                .lineLimit(3)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var fallbackContent: some View {
        VStack(spacing: 5) {
            ZStack {
                WidgetRing(percent: 0.42, palette: palette, lineWidth: 7)
                    .opacity(0.32)
                Text("42%")
                    .font(.system(size: 15, weight: .heavy, design: .rounded))
                    .foregroundStyle(palette.subtext.opacity(0.75))
            }
            .frame(width: 58, height: 58)
            Text("打开 App 同步数据")
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(palette.text)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Text("记一笔后这里会显示目标进度")
                .font(.system(size: 9.5))
                .foregroundStyle(palette.subtext)
                .lineLimit(2)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
    }
}

// MARK: - Medium widget

struct MediumWidgetView: View {
    let snapshot: WidgetSnapshot?
    let palette: WidgetPalette

    var body: some View {
        Group {
            if let snap = snapshot, let goal = snap.goal {
                content(snap: snap, goal: goal)
            } else if let snap = snapshot {
                noGoalContent(snap: snap)
            } else {
                fallbackContent
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .widgetAdaptivePadding(14)
    }

    private func content(snap: WidgetSnapshot, goal: WidgetSnapshot.GoalInfo) -> some View {
        VStack(spacing: 7) {
            HStack(alignment: .center, spacing: 10) {
                // 左：当前目标进度环 + 名称
                VStack(spacing: 3) {
                    ZStack {
                        WidgetRing(percent: goal.percent, palette: palette, lineWidth: 7)
                        Text(percentText(goal.percent))
                            .font(.system(size: 13, weight: .heavy, design: .rounded))
                            .foregroundStyle(palette.text)
                    }
                    .frame(width: 50, height: 50)
                    Text(goal.emoji + " " + goal.name)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(palette.text)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                    Text(cleanStatus(goal.statusText))
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundStyle(palette.subtext)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
                .frame(width: 92)

                // 右：本月花出 / 全部已存 / 连续存钱
                VStack(alignment: .leading, spacing: 5) {
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text("本月花出")
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(palette.subtext)
                        Spacer(minLength: 2)
                        Text(moneyText(snap.monthSpent))
                            .font(.system(size: 17, weight: .heavy, design: .rounded))
                            .foregroundStyle(palette.coral)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                    if let budget = snap.monthBudget, budget > 0 {
                        budgetBar(spent: snap.monthSpent, budget: budget)
                    }
                    HStack(alignment: .top, spacing: 6) {
                        miniStat(title: "全部已存", value: moneyText(snap.totalSaved), tint: palette.accent)
                        Spacer(minLength: 2)
                        miniStat(title: "连续存钱", value: "🔥 \(snap.streakDays) 天", tint: palette.gold)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxHeight: .infinity)

            // 底部两个快捷胶囊：iOS 17+ 用 Link 直达记存钱 / 记花钱；iOS 16 整块打开 App
            HStack(spacing: 8) {
                capsuleAction(title: "＋ 记存钱", url: "savingledger://add?mode=save", tint: palette.accent)
                capsuleAction(title: "－ 记花钱", url: "savingledger://add?mode=expense", tint: palette.coral)
            }
        }
    }

    private func budgetBar(spent: Double, budget: Double) -> some View {
        let ratio = budget > 0 ? max(0, min(1, spent / budget)) : 0
        return VStack(alignment: .leading, spacing: 2) {
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(palette.track)
                    Capsule()
                        .fill(spent > budget ? palette.coral : palette.accent)
                        .frame(width: max(0, geo.size.width * CGFloat(ratio)))
                }
            }
            .frame(height: 5)
            Text("预算 " + moneyText(budget) + " · 已用 " + percentText(ratio))
                .font(.system(size: 9))
                .foregroundStyle(palette.subtext)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
    }

    private func miniStat(title: String, value: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(title)
                .font(.system(size: 9.5))
                .foregroundStyle(palette.subtext)
                .lineLimit(1)
            Text(value)
                .font(.system(size: 13, weight: .bold, design: .rounded))
                .foregroundStyle(tint)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
    }

    @ViewBuilder
    private func capsuleAction(title: String, url: String, tint: Color) -> some View {
        let pill = Text(title)
            .font(.system(size: 12, weight: .bold))
            .foregroundStyle(tint)
            .frame(maxWidth: .infinity, minHeight: 30)
            .background(tint.opacity(0.16), in: Capsule())
            .overlay(Capsule().stroke(tint.opacity(0.36), lineWidth: 1))
        if #available(iOS 17.0, *) {
            Link(destination: URL(string: url) ?? URL(string: "savingledger://home")!) {
                pill
            }
        } else {
            pill
        }
    }

    private func noGoalContent(snap: WidgetSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("🌱 还没有目标")
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(palette.text)
            Text("打开 App 新建一个存钱目标，这里就会显示进度环、本月花出和连续存钱天数。")
                .font(.system(size: 11))
                .foregroundStyle(palette.subtext)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            HStack(spacing: 8) {
                capsuleAction(title: "＋ 记存钱", url: "savingledger://add?mode=save", tint: palette.accent)
                capsuleAction(title: "－ 记花钱", url: "savingledger://add?mode=expense", tint: palette.coral)
            }
        }
    }

    private var fallbackContent: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                ZStack {
                    WidgetRing(percent: 0.42, palette: palette, lineWidth: 6)
                        .opacity(0.32)
                    Text("42%")
                        .font(.system(size: 12, weight: .heavy, design: .rounded))
                        .foregroundStyle(palette.subtext.opacity(0.75))
                }
                .frame(width: 50, height: 50)
                VStack(alignment: .leading, spacing: 3) {
                    Text("打开 App 同步数据")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(palette.text)
                    Text("如果一直不显示，请检查重签证书时是否保留 App Group：\(WidgetSharedStore.appGroupID)")
                        .font(.system(size: 9.5))
                        .foregroundStyle(palette.subtext)
                        .lineLimit(3)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            Spacer(minLength: 0)
            HStack(spacing: 8) {
                Text("＋ 记存钱")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(palette.accent.opacity(0.55))
                    .frame(maxWidth: .infinity, minHeight: 30)
                    .background(palette.accent.opacity(0.08), in: Capsule())
                Text("－ 记花钱")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(palette.coral.opacity(0.55))
                    .frame(maxWidth: .infinity, minHeight: 30)
                    .background(palette.coral.opacity(0.08), in: Capsule())
            }
        }
    }
}

// MARK: - Lock screen accessory widgets

struct AccessoryCircularView: View {
    let snapshot: WidgetSnapshot?

    var body: some View {
        let goal = snapshot?.goal
        let pct = goal?.percent ?? 0
        Gauge(value: max(0, min(1, pct.isFinite ? pct : 0))) {
            Text("存钱")
        } currentValueLabel: {
            Text(goal == nil ? "—" : percentText(pct))
        }
        .gaugeStyle(.accessoryCircularCapacity)
    }
}

struct AccessoryRectangularView: View {
    let snapshot: WidgetSnapshot?

    var body: some View {
        HStack(spacing: 8) {
            if let goal = snapshot?.goal {
                Gauge(value: max(0, min(1, goal.percent.isFinite ? goal.percent : 0))) {
                    EmptyView()
                } currentValueLabel: {
                    Text(percentText(goal.percent))
                        .font(.system(size: 10, weight: .bold))
                }
                .gaugeStyle(.accessoryCircularCapacity)
                .frame(width: 32, height: 32)

                VStack(alignment: .leading, spacing: 1) {
                    Text(goal.emoji + " " + goal.name)
                        .font(.headline)
                        .lineLimit(1)
                    Text("已存 " + moneyText(goal.saved) + " / " + moneyText(goal.target))
                        .font(.caption)
                        .lineLimit(1)
                    Text(cleanStatus(goal.statusText))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            } else {
                VStack(alignment: .leading, spacing: 1) {
                    Text("存钱小账本")
                        .font(.headline)
                    Text(snapshot == nil ? "打开 App 同步数据" : "还没有目标")
                        .font(.caption)
                }
            }
            Spacer(minLength: 0)
        }
        .widgetURL(URL(string: "savingledger://home"))
    }
}

// MARK: - Entry views

struct SavingLedgerWidgetEntryView: View {
    @Environment(\.widgetFamily) private var family
    let entry: SavingLedgerEntry

    private var palette: WidgetPalette {
        WidgetPalette.forAccent(entry.snapshot?.goal?.accent ?? "mint")
    }

    @ViewBuilder
    private var content: some View {
        Group {
            if family == .systemMedium {
                MediumWidgetView(snapshot: entry.snapshot, palette: palette)
            } else {
                SmallWidgetView(snapshot: entry.snapshot, palette: palette)
            }
        }
        .widgetContainerBackground { WidgetBackdrop(palette: palette) }
        .widgetURL(URL(string: "savingledger://home"))
    }

    var body: some View {
        // 应用主 App 里固定的外观（白天/夜间），跟随系统时不覆盖
        switch entry.snapshot?.themeMode {
        case "dark":
            content.environment(\.colorScheme, .dark)
        case "light":
            content.environment(\.colorScheme, .light)
        default:
            content
        }
    }
}

struct SavingLedgerAccessoryEntryView: View {
    @Environment(\.widgetFamily) private var family
    let entry: SavingLedgerEntry

    var body: some View {
        Group {
            if family == .accessoryRectangular {
                AccessoryRectangularView(snapshot: entry.snapshot)
            } else {
                AccessoryCircularView(snapshot: entry.snapshot)
            }
        }
        .widgetClearBackground()
        .widgetURL(URL(string: "savingledger://home"))
    }
}

// MARK: - Widgets

struct SavingLedgerHomeWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "SavingLedgerWidget", provider: SavingLedgerProvider()) { entry in
            SavingLedgerWidgetEntryView(entry: entry)
        }
        .configurationDisplayName("存钱小账本")
        .description("当前目标进度环、本月花出、全部已存与连续存钱天数；点按底部胶囊一键记存钱或记花钱。")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

struct SavingLedgerLockScreenWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "SavingLedgerLockWidget", provider: SavingLedgerProvider()) { entry in
            SavingLedgerAccessoryEntryView(entry: entry)
        }
        .configurationDisplayName("存钱进度（锁屏）")
        .description("在锁屏上查看当前目标的存钱进度环。")
        .supportedFamilies([.accessoryCircular, .accessoryRectangular])
    }
}

@main
struct SavingLedgerWidgetBundle: WidgetBundle {
    var body: some Widget {
        SavingLedgerHomeWidget()
        SavingLedgerLockScreenWidget()
    }
}

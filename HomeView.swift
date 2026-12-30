import SwiftUI
import Combine
import UIKit

struct HomeView: View {
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var router: AppRouter
    @Environment(\.horizontalSizeClass) private var hSize
    @State private var showNewGoal = false
    // v2.4.9：顶部安全区柔边遮罩状态（滚过顶部或键盘弹出时激活）
    @State private var scrollBaseline: CGFloat?
    @State private var scrolledPastTop = false
    @State private var keyboardUp = false

    private var isRegular: Bool { hSize == .regular }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                scrollOffsetSentinel
                homeTitle
                if !store.duePlans.isEmpty {
                    DuePlansCard()
                }
                if let pair = store.recoveryPair {
                    RecoveryCardView(goal: pair.goal, info: pair.info)
                }
                if store.weeklyCardVisible {
                    WeeklyReviewCardView()
                }
                Group {
                    if isRegular {
                        HStack(alignment: .top, spacing: 18) {
                            VStack(spacing: 14) {
                                HStack(alignment: .top, spacing: 11) {
                                    heroCard
                                    spendCard
                                }
                                .fixedSize(horizontal: false, vertical: true)
                                goalChips
                                goalSection
                            }
                            .frame(maxWidth: .infinity, alignment: .top)
                            VStack(spacing: 14) {
                                RecordFormCard(form: store.form)
                                LedgerCardView()
                            }
                            .frame(maxWidth: .infinity, alignment: .top)
                        }
                    } else {
                        VStack(spacing: 14) {
                            HStack(alignment: .top, spacing: 11) {
                                heroCard
                                spendCard
                            }
                            .fixedSize(horizontal: false, vertical: true)
                            goalChips
                            goalSection
                            RecordFormCard(form: store.form)
                            LedgerCardView()
                        }
                    }
                }
            }
            .frame(maxWidth: 1120)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 16)
            .padding(.top, 4)
            .padding(.bottom, 16)
        }
        .scrollDismissesKeyboard(.interactively)
        .coordinateSpace(name: "homeScroll")
        // v2.4.3：顶部滚动边缘改柔和渐隐——iOS 26+ 系统原生 .soft scrollEdgeEffect，
        // 低版本平滑透明渐变；不再画硬边白条，静止时与渐变背景浑然一体
        .homeTopScrollEdgeEffect()
        // v2.4.9：键盘弹出 / 滚动离开顶部时，激活与画布同色的安全区柔边遮罩，
        // 内容不再撞进状态栏时间与灵动岛；静止在顶部时完全透明无缝
        .overlay(alignment: .top) {
            HomeTopScrim(active: scrolledPastTop || keyboardUp)
        }
        .onPreferenceChange(HomeScrollOffsetKey.self) { y in
            // 回到主线程再更新 UI 状态（onPreferenceChange 闭包在新 SDK 上是 @Sendable）
            DispatchQueue.main.async {
                handleScrollOffset(y)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
            keyboardUp = true
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
            keyboardUp = false
        }
        .background(BackgroundView())
        // v2.4.1：隐藏系统大标题导航栏，把「总览」放进滚动内容顶部，收紧上方留白（仍遵守顶部安全区，不贴撞灵动岛）
        .toolbar(.hidden, for: .navigationBar)
        .sheet(isPresented: $showNewGoal) {
            GoalEditorView(goal: nil)
        }
    }

    // MARK: v2.4.9 滚动 / 键盘顶部遮罩

    private var scrollOffsetSentinel: some View {
        GeometryReader { geo in
            Color.clear
                .preference(key: HomeScrollOffsetKey.self, value: geo.frame(in: .named("homeScroll")).minY)
        }
        .frame(height: 0)
        .accessibilityHidden(true)
    }

    private func handleScrollOffset(_ y: CGFloat) {
        // 首次布局记录内容静止在顶部的基准偏移（含顶部安全区 + 内边距），
        // 之后偏移小于基准即说明内容已向上滚动（键盘把 ScrollView 顶起也算），激活遮罩。
        guard y.isFinite else { return }
        if scrollBaseline == nil {
            scrollBaseline = y
            return
        }
        guard let base = scrollBaseline else { return }
        let past = y < base - 2
        if past != scrolledPastTop {
            scrolledPastTop = past
        }
    }

    // MARK: Title (v2.4.1)

    private var homeTitle: some View {
        Text("总览")
            .font(.system(.largeTitle, design: .default, weight: .bold))
            .foregroundStyle(Theme.text)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 2)
            .accessibilityAddTraits(.isHeader)
    }

    // MARK: Hero

    private var heroCard: some View {
        Button {
            router.statsSection = "save"
            router.tab = .stats
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                Text("全部目标加起来")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Theme.heroTitle)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                Text(Money.s(store.totalActiveSaved))
                    .font(.system(size: isRegular ? 34 : 30, weight: .heavy, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(Theme.heroNumber)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .rollingNumber(store.totalActiveSaved)
                // v2.4.4：底部胶囊行推到底边，与右卡「花钱统计 ›」底边齐平
                Spacer(minLength: 6)
                heroCapsuleRow
            }
            .padding(16)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(
                ZStack {
                    LinearGradient(colors: [Theme.heroA, Theme.heroB, Theme.heroC, Theme.heroD],
                                   startPoint: .topLeading, endPoint: .bottomTrailing)
                    RadialGradient(colors: [Theme.heroSheen, .clear],
                                   center: .topTrailing, startRadius: 4, endRadius: 150)
                }
                .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            )
            .overlay {
                // v2.4.9：深松绿主卡只留一圈克制的白色（夜间薄荷）柔高光边
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .strokeBorder(Theme.heroStroke, lineWidth: 1)
            }
            // v2.3.5：全屏只保留 Hero 主卡这一处轻阴影
            .shadow(color: Theme.heroA.opacity(0.22), radius: 6, x: 0, y: 3)
            .frame(maxWidth: .infinity, minHeight: 118, maxHeight: .infinity, alignment: .topLeading)
            .contentShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        }
        .buttonStyle(PressButtonStyle(scale: 0.985))
        // v2.4.4：左右两张 Hero 卡严格等高（HStack 已 fixedSize 纵向，卡片撑满该高度并顶部对齐）
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .accessibilityLabel("全部目标加起来 " + Money.s(store.totalActiveSaved) + "，点按查看存钱统计")
    }

    // MARK: Hero 底部胶囊行 (v2.4.4：严格单行不折行)

    /// 严格单行：先用标准字号，窄屏自动降一档更紧凑的字号，数字很长时最后一档允许月份胶囊轻微缩放兜底；
    /// 任何情况下都不会再把「本月」和「+¥213」折成上下两行。
    private var heroCapsuleRow: some View {
        ViewThatFits(in: .horizontal) {
            heroCapsuleRowContent(font: .caption.weight(.bold), hPad: 10, vPad: 5, spacing: 8, shrinkable: false)
            heroCapsuleRowContent(font: .caption2.weight(.bold), hPad: 6, vPad: 4, spacing: 4, shrinkable: false)
            heroCapsuleRowContent(font: .system(size: 10, weight: .bold), hPad: 5, vPad: 3.5, spacing: 3, shrinkable: true)
        }
    }

    private func heroCapsuleRowContent(font: Font, hPad: CGFloat, vPad: CGFloat, spacing: CGFloat, shrinkable: Bool) -> some View {
        HStack(spacing: spacing) {
            heroMonthCapsule(font: font, hPad: hPad, vPad: vPad, shrinkable: shrinkable)
            if store.streakDays > 0 {
                Text("🔥 连续 \(store.streakDays) 天")
                    .font(font)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                    .padding(.horizontal, hPad)
                    .padding(.vertical, vPad)
                    .background(Theme.heroCapsuleFill, in: Capsule())
                    .overlay(Capsule().stroke(Theme.heroCapsuleStroke, lineWidth: 1))
                    .foregroundStyle(Theme.heroCapsuleText)
            } else {
                Text("\(store.activeGoals.count) 个目标")
                    .font(font)
                    .foregroundStyle(Theme.heroTitle.opacity(0.92))
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
        }
    }

    @ViewBuilder
    private func heroMonthCapsule(font: Font, hPad: CGFloat, vPad: CGFloat, shrinkable: Bool) -> some View {
        let title = Text("本月 " + Money.signed(store.monthNetNow))
            .font(font)
            .monospacedDigit()
        if shrinkable {
            title
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .padding(.horizontal, hPad)
                .padding(.vertical, vPad)
                .background(Theme.heroCapsuleFill, in: Capsule())
                .overlay(Capsule().stroke(Theme.heroCapsuleStroke, lineWidth: 1))
                .foregroundStyle(Theme.heroCapsuleText)
                .layoutPriority(1)
        } else {
            title
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .padding(.horizontal, hPad)
                .padding(.vertical, vPad)
                .background(Theme.heroCapsuleFill, in: Capsule())
                .overlay(Capsule().stroke(Theme.heroCapsuleStroke, lineWidth: 1))
                .foregroundStyle(Theme.heroCapsuleText)
        }
    }

    // MARK: Spend summary (v2.2: 本月花出 / 本周花出)

    private var spendCard: some View {
        let budget = store.state.monthlyExpenseBudget ?? 0
        return Button {
            router.statsSection = "expense"
            router.tab = .stats
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                Text("本月花出")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.spendLabel)
                Text(Money.s(store.monthExpenseNow))
                    .font(.system(size: 25, weight: .heavy, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(Theme.spendTotal)
                    .lineLimit(1)
                    .minimumScaleFactor(0.55)
                    .rollingNumber(store.monthExpenseNow)
                if budget > 0 {
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Theme.spendTotal.opacity(0.14))
                            Capsule()
                                .fill(LinearGradient(colors: [Color(hex: 0xEE7B3C), Color(hex: 0xD2621F)],
                                                     startPoint: .leading, endPoint: .trailing))
                                .frame(width: max(3, geo.size.width * CGFloat(min(1, max(0, store.monthExpenseNow / budget)))))
                        }
                    }
                    .frame(height: 5)
                    .padding(.vertical, 2)
                }
                Text("本周 " + Money.s(store.weekExpenseNow))
                    .font(.caption2)
                    .foregroundStyle(Theme.spendLabel.opacity(0.92))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .rollingNumber(store.weekExpenseNow)
                // v2.4.4：底部入口推到底边，与左卡胶囊底边对齐
                Spacer(minLength: 6)
                Text("花钱统计 ›")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.spendLink)
                    .frame(minHeight: 22, alignment: .leading)
            }
            .padding(16)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(
                ZStack {
                    LinearGradient(colors: [Theme.spendBgTop, Theme.spendBgMid, Theme.spendBgBottom],
                                   startPoint: .topLeading, endPoint: .bottomTrailing)
                    RadialGradient(colors: [Theme.spendSheen, .clear],
                                   center: .topTrailing, startRadius: 4, endRadius: 140)
                }
                .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            )
            .overlay {
                // v2.4.9：白天纯白花钱卡配极淡暖橘细边；夜间暖铜琥珀细边
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .strokeBorder(Theme.spendStroke, lineWidth: 1)
            }
            // v2.3.5：去掉滚动列表里的离屏阴影，改用高对比描边衬出立体感
            .frame(maxWidth: .infinity, minHeight: 118, maxHeight: .infinity, alignment: .topLeading)
            .contentShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        }
        .buttonStyle(PressButtonStyle(scale: 0.985))
        // v2.4.4：左右两张 Hero 卡严格等高（HStack 已 fixedSize 纵向，卡片撑满该高度并顶部对齐）
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .accessibilityLabel("本月花出 " + Money.s(store.monthExpenseNow) + "，点按查看花钱统计")
    }

    // MARK: Goal chips

    private var goalChips: some View {
        // v2.4.2：轻量纯色胶囊芯片横向滚动，无 .glassEffect 嵌套
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(store.activeGoals) { g in
                    let acc = GoalMeta.accent(g.accent)
                    let selected = store.currentGoal?.id == g.id
                    Button {
                        store.switchActiveGoal(g.id)
                    } label: {
                        HStack(spacing: 6) {
                            Text(g.emoji)
                                .font(.system(size: 14))
                                .frame(width: 28, height: 28)
                                .background(
                                    LinearGradient(colors: [acc.tint(0.32), acc.tint(0.10)],
                                                   startPoint: .topLeading, endPoint: .bottomTrailing),
                                    in: RoundedRectangle(cornerRadius: 9, style: .continuous)
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                                        .stroke(acc.tint(0.28), lineWidth: 1)
                                )
                            Text(g.name)
                                .font(.footnote.weight(.medium))
                                .lineLimit(1)
                        }
                        .padding(.leading, 5)
                        .padding(.trailing, 12)
                        .frame(minHeight: 44)
                        .foregroundStyle(selected ? Theme.onPine : Theme.text.opacity(0.85))
                        .ledgerGlassChip(tint: acc.color, isSelected: selected, shape: .capsule)
                        .contentShape(Capsule())
                    }
                    .buttonStyle(GlassChipButtonStyle(scale: 0.96))
                }
                Button {
                    showNewGoal = true
                } label: {
                    Text("＋ 新目标")
                        .font(.footnote.weight(.medium))
                        .padding(.horizontal, 14)
                        .frame(minHeight: 44)
                        .foregroundStyle(Theme.subtext)
                        .ledgerGlassChip(shape: .capsule)
                        .contentShape(Capsule())
                }
                .buttonStyle(GlassChipButtonStyle(scale: 0.96))
            }
            .padding(.vertical, 2)
        }
    }

    // MARK: Goal section

    @ViewBuilder
    private var goalSection: some View {
        if let g = store.currentGoal {
            VStack(spacing: 12) {
                GoalCardView(goal: g)
                QuickToolsRow()
            }
        } else {
            VStack(alignment: .leading, spacing: 10) {
                Text("🌱").font(.system(size: 34))
                Text("还没有目标").font(.headline).foregroundStyle(Theme.text)
                Text("设一个金额和日期，我帮你算每天要存多少。")
                    .font(.footnote)
                    .foregroundStyle(Theme.subtext)
                Button {
                    showNewGoal = true
                } label: {
                    Text("新建目标")
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 16)
                        .frame(minHeight: 44)
                        .background(Theme.mint, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .foregroundStyle(Theme.onAccent)
                        .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(PressButtonStyle(scale: 0.97))
            }
            .card()
        }
    }
}

// MARK: - Goal card

struct GoalCardView: View {
    @EnvironmentObject private var store: Store
    let goal: Goal
    @State private var showEditor = false
    @State private var showAdjust = false
    @State private var showComplete = false
    @State private var ringMode: RingViewMode = .saved

    private var saved: Double { store.saved(for: goal) }
    private var pct: Double { goal.target > 0 ? max(0, min(1, saved / goal.target)) : 0 }
    private var rem: Double { max(0, goal.target - saved) }
    private var accent: AccentDef { GoalMeta.accent(goal.accent) }
    private var isDone: Bool { goal.target > 0 && rem <= 0 }
    private var isPausedNow: Bool { RhythmEngine.isPausedNow(goal) }
    private var isResting: Bool { isPausedNow || goal.status == "completed" }

    private var leftDays: Int? {
        goal.deadline.isEmpty ? nil : DayDate.daysBetween(DayDate.todayStr(), goal.deadline)
    }

    private var deadlineText: String {
        guard !goal.deadline.isEmpty else { return "还没设目标日期" }
        let ds = goal.deadline.replacingOccurrences(of: "-", with: "/")
        guard let left = leftDays else { return "目标 " + ds }
        if left > 0 { return "\(ds) · 还剩 \(left) 天" }
        if left == 0 { return "\(ds) · 今天" }
        return "\(ds) · 已过期 \(abs(left)) 天"
    }

    private var perDayText: String { pace(1) }
    private var perWeekText: String { pace(7) }
    private var perMonthText: String { pace(30.44) }

    private func pace(_ multiplier: Double) -> String {
        guard rem > 0, let left = leftDays, left > 0 else { return "—" }
        return Money.s(rem / Double(left) * multiplier)
    }

    var body: some View {
        let eta = store.etaText(for: goal)
        return VStack(alignment: .leading, spacing: 12) {
            goalHeaderRow
            HStack(alignment: .center, spacing: 14) {
                VStack(spacing: 4) {
                    GoalRingView(goal: goal, saved: saved, etaText: eta, mode: $ringMode)
                    Text("点圆环切换")
                        .font(.system(size: 9.5))
                        .foregroundStyle(Theme.subtext.opacity(0.8))
                }
                goalStatusColumn
            }
            remainRow
            metricStrip(eta)
            if goal.target > 0 {
                MilestoneRow(goal: goal, saved: saved)
            }
            actionRow
        }
        .tintedCard(tint: accent.color, padding: 18, strength: isResting ? 0.06 : 0.18)
        .saturation(isResting ? 0.72 : 1.0)
        .animation(.easeInOut(duration: 0.3), value: isResting)
        .sheet(isPresented: $showEditor) {
            GoalEditorView(goal: goal)
        }
        .sheet(isPresented: $showAdjust) {
            AdjustPlanSheet(goalId: goal.id, initialMode: "rhythm")
                .environmentObject(store)
        }
        .sheet(isPresented: $showComplete) {
            CompleteExitsSheet(goalId: goal.id)
                .environmentObject(store)
        }
    }

    /// 顶部标题行：图标 + 名称/日期 占满整卡宽度，编辑改为紧凑图标按钮，避免与圆环挤在同一行被截断。
    private var goalHeaderRow: some View {
        HStack(alignment: .center, spacing: 10) {
            Text(goal.emoji)
                .font(.system(size: 19))
                .frame(width: 38, height: 38)
                .background(
                    LinearGradient(colors: [accent.tint(0.30), accent.tint(0.10)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing),
                    in: RoundedRectangle(cornerRadius: 11, style: .continuous)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .stroke(accent.tint(0.42), lineWidth: 1)
                )
            VStack(alignment: .leading, spacing: 2) {
                Text(goal.name)
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(Theme.text)
                    .lineLimit(2)
                    .minimumScaleFactor(0.85)
                    .fixedSize(horizontal: false, vertical: true)
                Text(deadlineText)
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(Theme.subtext)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .layoutPriority(1)
            Spacer(minLength: 4)
            Button {
                showEditor = true
            } label: {
                Image(systemName: "pencil")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Theme.text)
                    .frame(width: 36, height: 36)
                    .ledgerGlassChip(shape: .capsule)
                    .contentShape(Circle())
            }
            .buttonStyle(GlassChipButtonStyle(scale: 0.96))
            .accessibilityLabel("编辑目标")
        }
    }

    /// 圆环右侧：节奏状态与节奏金额。
    private var goalStatusColumn: some View {
        let status = store.rhythmStatus(for: goal)
        return VStack(alignment: .leading, spacing: 6) {
            RhythmPillView(text: status.text, kind: status.kind, accent: accent)
            if let ra = goal.rhythmAmount, ra > 0 {
                Text(GoalMeta.rhythmLabel(goal.rhythm) + "节奏 · " + Money.s(ra))
                    .font(.caption2)
                    .monospacedDigit()
                    .foregroundStyle(Theme.subtext)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private var remainRow: some View {
        if goal.target > 0 {
            if isDone {
                Text("已达成 🎉 看看下一步怎么走")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(accent.color)
            } else {
                HStack(spacing: 4) {
                    Text("还差").font(.footnote).foregroundStyle(Theme.subtext)
                    Text(Money.s(rem))
                        .font(.footnote.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(Theme.text)
                        .rollingNumber(rem)
                }
            }
        } else {
            Text("点右上角 ✎ 设一个目标金额")
                .font(.footnote)
                .foregroundStyle(Theme.subtext)
        }
    }

    private func metricStrip(_ eta: String) -> some View {
        HStack(spacing: 0) {
            metricCell(perDayText, "每天")
            metricDivider
            metricCell(perWeekText, "每周")
            metricDivider
            metricCell(perMonthText, "每月")
            metricDivider
            metricCell(eta, "预计达成", tint: accent.color)
        }
        .padding(.vertical, 9)
        .padding(.horizontal, 2)
        .background(Theme.metricStripFill, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private var metricDivider: some View {
        Rectangle().fill(Theme.stroke).frame(width: 1, height: 24)
    }

    private func metricCell(_ value: String, _ label: String, tint: Color = Theme.text) -> some View {
        VStack(spacing: 1) {
            Text(value)
                .font(.system(size: 12.5, weight: .bold))
                .monospacedDigit()
                .foregroundStyle(tint)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .rollingText(value)
            Text(label)
                .font(.system(size: 10))
                .foregroundStyle(Theme.subtext)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 2)
    }

    private var actionRow: some View {
        GlassGroup(spacing: 4) {
            HStack(spacing: 8) {
                Button {
                    Haptics.impact(.light)
                    showAdjust = true
                } label: {
                    Text("调整计划")
                        .font(.caption.weight(.bold))
                        .padding(.horizontal, 14)
                        .frame(minHeight: 44)
                        .foregroundStyle(Theme.onPine)
                        .ledgerGlassChip(tint: accent.color, isSelected: true, shape: .capsule)
                        .contentShape(Capsule())
                }
                .buttonStyle(GlassChipButtonStyle(scale: 0.96))
                if isDone {
                    actionButton("下一步 ›", tint: accent.color) { showComplete = true }
                }
                if goal.status == "completed" {
                    actionButton("重新启程", tint: Theme.text) { store.resumeGoal(goal.id) }
                } else if isPausedNow {
                    actionButton("开始节奏", tint: Theme.text) { store.resumeGoal(goal.id) }
                } else if !isDone {
                    actionButton("歇一会儿", tint: Theme.text) { store.pauseGoal(goal.id) }
                }
                Spacer(minLength: 0)
            }
        }
    }

    private func actionButton(_ title: String, tint: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.caption.weight(.semibold))
                .padding(.horizontal, 14)
                .frame(minHeight: 44)
                .foregroundStyle(tint)
                .ledgerGlassChip(shape: .capsule)
                .contentShape(Capsule())
        }
        .buttonStyle(GlassChipButtonStyle(scale: 0.96))
    }
}

// MARK: - v2.1 Milestones (10% / 25% / 50% / 75% / 100%)

struct MilestoneRow: View {
    let goal: Goal
    let saved: Double
    private let milestones = [10, 25, 50, 75, 100]
    private let eps = 0.0000001

    private var pct: Double {
        goal.target > 0 ? saved / goal.target * 100 : 0
    }

    private var nextMilestone: Int? {
        milestones.first { pct < Double($0) - eps }
    }

    private var nextNeed: Double {
        guard let next = nextMilestone else { return 0 }
        return max(0, Money.round2(goal.target * Double(next) / 100 - saved))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("小里程碑")
                    .font(.caption)
                    .foregroundStyle(Theme.subtext)
                Spacer(minLength: 4)
                if let next = nextMilestone {
                    HStack(spacing: 3) {
                        Text("距离下一个小里程碑（\(next)%）还差")
                            .font(.caption)
                            .foregroundStyle(Theme.mint.opacity(0.9))
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                        Text(Money.s(nextNeed))
                            .font(.caption.weight(.bold))
                            .monospacedDigit()
                            .foregroundStyle(Theme.text)
                            .rollingNumber(nextNeed)
                    }
                } else {
                    Text("5 个小里程碑全部达成 🎉")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Theme.mint)
                }
            }
            HStack(spacing: 4) {
                ForEach(milestones, id: \.self) { m in
                    milestoneDot(m)
                }
            }
        }
        .padding(.top, 10)
        .overlay(alignment: .top) {
            Rectangle().fill(Theme.stroke).frame(height: 1)
        }
    }

    private func milestoneDot(_ m: Int) -> some View {
        let done = pct >= Double(m) - eps
        let isNext = nextMilestone == m
        return VStack(spacing: 4) {
            Text(done ? "✓" : "\(m)%")
                .font(.system(size: 8.5, weight: .bold))
                .lineLimit(1)
                .minimumScaleFactor(0.65)
                .frame(width: 24, height: 24)
                .background(done ? Theme.mint : (isNext ? Theme.gold.opacity(0.16) : Theme.insetFill), in: Circle())
                .overlay(
                    Circle().stroke(done ? Color.clear : (isNext ? Theme.gold.opacity(0.7) : Theme.stroke), lineWidth: 1)
                )
                .foregroundStyle(done ? Theme.onAccent : (isNext ? Theme.gold : Theme.subtext))
            Text("\(m)%")
                .font(.system(size: 9.5, weight: (done || isNext) ? .semibold : .regular))
                .foregroundStyle(done ? Theme.mint : (isNext ? Theme.gold : Theme.subtext.opacity(0.8)))
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Record form card

struct RecordFormCard: View {
    /// v2.3.5：表单状态独立 ObservableObject，输入金额/备注/切分类只重算这张表单卡，不再带动 Hero / 圆环 / 流水整页重算
    @ObservedObject var form: RecordFormState
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var router: AppRouter
    @FocusState private var focused: Field?
    @State private var showVoice = false
    @State private var focusTask: Task<Void, Never>?

    enum Field { case amount, note }

    private var isExpense: Bool { form.recordMode == "expense" }

    private var titleText: String {
        if form.recordMode == "expense" { return "记一笔花钱" }
        return form.recordMode == "out" ? "记一笔取出" : "记一笔存入"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Text(titleText)
                    .font(.headline)
                    .foregroundStyle(Theme.text)
                Spacer(minLength: 4)
                Button {
                    focused = nil
                    showVoice = true
                } label: {
                    Text("🎤 语音记账")
                        .font(.caption.weight(.bold))
                        .padding(.horizontal, 12)
                        .frame(minHeight: 44)
                        .foregroundStyle(Theme.coral)
                        .ledgerGlassChip(tint: Theme.coral, shape: .capsule, alwaysTint: true)
                        .contentShape(Capsule())
                }
                .buttonStyle(GlassChipButtonStyle(scale: 0.96))
                Text(DayDate.monthLabelNow())
                    .font(.caption2)
                    .foregroundStyle(Theme.subtext)
            }

            typeSegment

            if let preview = store.voicePreview {
                voicePreviewBar(preview)
            }

            if isExpense {
                expenseForm
            } else {
                savingsForm
            }
        }
        .card()
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("完成") { focused = nil }
            }
        }
        .sheet(isPresented: $showVoice) {
            VoiceRecordView()
        }
        .onChange(of: router.recordFocusTick) { tick in
            router.lastHandledFocusTick = tick
            scheduleFocus()
        }
        .onAppear {
            // iOS 16–25 / iPad 只挂载当前页：深链切页与 tick 自增同一事务完成，
            // 本卡挂载时 onChange 不会触发，靠 onAppear 补聚焦；
            // 已处理 tick 存 router，重挂载后不会重复弹键盘
            if router.recordFocusTick != router.lastHandledFocusTick {
                router.lastHandledFocusTick = router.recordFocusTick
                scheduleFocus()
            }
        }
        .onDisappear {
            focusTask?.cancel()
            focusTask = nil
        }
    }

    private func scheduleFocus() {
        focusTask?.cancel()
        focusTask = Task {
            try? await Task.sleep(nanoseconds: 350_000_000)
            guard !Task.isCancelled, router.tab == .home else { return }
            focused = .amount
        }
    }

    // MARK: Voice preview (preview before saving)

    private func voicePreviewBar(_ preview: VoiceParseResult) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("🎤 识别：" + preview.previewText)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Theme.coral)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
                Button {
                    focused = nil
                    _ = store.submitRecordForm()
                } label: {
                    Text("确认记账")
                        .font(.footnote.weight(.bold))
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(Theme.coral, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .foregroundStyle(Theme.onCoralAccent)
                        .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .buttonStyle(PressButtonStyle(scale: 0.97))
                Button {
                    store.dismissVoicePreview()
                } label: {
                    Text("改一改")
                        .font(.footnote.weight(.semibold))
                        .padding(.horizontal, 14)
                        .frame(minHeight: 44)
                        .background(Theme.controlFill, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .stroke(Theme.stroke, lineWidth: 1)
                        )
                        .foregroundStyle(Theme.text)
                        .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .buttonStyle(PressButtonStyle(scale: 0.96))
            }
        }
        .padding(11)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.coral.opacity(0.10), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(Theme.coral.opacity(0.4), lineWidth: 1)
        )
    }

    // MARK: 3-way segment (存入 / 取出 / 花钱)

    @ViewBuilder
    private var typeSegment: some View {
        // v2.4.2：去掉 iOS 26 玻璃分段，统一成轻量纯色胶囊的分段容器
        HStack(spacing: 0) {
            segmentButton(title: "存入", active: form.recordMode == "in", tint: Theme.mint) {
                store.setRecordMode("in")
            }
            segmentButton(title: "取出", active: form.recordMode == "out", tint: Theme.out) {
                store.setRecordMode("out")
            }
            segmentButton(title: "花钱", active: form.recordMode == "expense", tint: Theme.coral, selectedFill: Theme.coralFill) {
                store.setRecordMode("expense")
            }
        }
        .padding(3)
        .background(Theme.insetFill, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func segmentButton(title: String, active: Bool, tint: Color, selectedFill: Color = Theme.pine, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.footnote.weight(.semibold))
                .frame(maxWidth: .infinity, minHeight: 44)
                .foregroundStyle(active ? Theme.onPine : Theme.subtext)
                .ledgerGlassChip(tint: tint, isSelected: active, shape: .capsule, selectedFill: selectedFill)
                .contentShape(Capsule())
        }
        .buttonStyle(GlassChipButtonStyle(scale: 0.96))
    }

    // MARK: Savings form (存入 / 取出)

    @ViewBuilder
    private var savingsForm: some View {
        amountRow
        quickRow

        VStack(alignment: .leading, spacing: 6) {
            Text("分类").font(.caption).foregroundStyle(Theme.subtext)
            FlowLayout(spacing: 8) {
                ForEach(LedgerCats.forType(form.recordMode), id: \.self) { cat in
                    ChipButton(title: cat,
                               icon: LedgerCats.icon(cat),
                               isOn: form.draft.category == cat,
                               tint: form.recordMode == "out" ? Theme.out : Theme.mint) {
                        form.draft.category = cat
                    }
                }
            }
        }

        if store.activeGoals.count > 1 {
            goalPicker
        }

        dateAndNote
        savingsSubmitButton
    }

    private var amountRow: some View {
        HStack(spacing: 8) {
            Text("¥")
                .font(.title2.weight(.bold))
                .foregroundStyle(Theme.subtext)
            TextField("0", text: $form.draft.amount)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.center)
                .font(.system(size: 30, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(Theme.text)
                .focused($focused, equals: .amount)
        }
        .padding(.horizontal, 12)
        .frame(minHeight: 52)
        .background(Theme.inputFill, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .onTapGesture { focused = .amount }
    }

    private var planGoal: Goal? {
        if let g = store.goal(form.draft.goalId), !g.archived { return g }
        return store.currentGoal
    }

    private var quickRow: some View {
        VStack(spacing: 8) {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 62), spacing: 8)], spacing: 8) {
                ForEach(store.state.settings.quick.indices, id: \.self) { idx in
                    quickButton(store.state.settings.quick[idx], warm: false)
                }
            }
            if form.recordMode != "expense" {
                GlassGroup(spacing: 4) {
                    HStack(spacing: 8) {
                        if let ra = planGoal?.rhythmAmount, ra > 0 {
                            extraChip("按计划 " + Money.s(ra), on: form.draft.amount == Money.plain(ra), tint: Theme.mint) {
                                Haptics.selection()
                                form.draft.amount = Money.plain(ra)
                            }
                        }
                        extraChip("零钱凑整", on: false, tint: Theme.gold) {
                            Haptics.selection()
                            let cur = Double(form.draft.amount.trimmingCharacters(in: .whitespaces)) ?? 0
                            var diff = cur > 0 ? ceil(cur / 10.0) * 10.0 - cur : 10.0
                            if diff <= 0 { diff = 10 }
                            form.draft.amount = Money.plain(Money.round2(diff))
                        }
                        Spacer(minLength: 0)
                    }
                }
            }
        }
    }

    private func extraChip(_ title: String, on: Bool, tint: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.caption.weight(.bold))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .padding(.horizontal, 11)
                .frame(minHeight: 44)
                .foregroundStyle(on ? Theme.onPine : tint)
                .ledgerGlassChip(tint: tint, isSelected: on, shape: .capsule, alwaysTint: true)
                .contentShape(Capsule())
        }
        .buttonStyle(GlassChipButtonStyle(scale: 0.96))
    }

    private func quickButton(_ v: Double, warm: Bool) -> some View {
        let current = warm ? form.expenseDraft.amount : form.draft.amount
        let on = current == Money.plain(v)
        let tint = warm ? Theme.coral : Theme.mint
        return Button {
            if warm { form.expenseDraft.amount = Money.plain(v) } else { form.draft.amount = Money.plain(v) }
        } label: {
            Text("¥" + Money.plain(v))
                .font(.footnote.weight(.medium))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity, minHeight: 44)
                .foregroundStyle(on ? Theme.onPine : Theme.text.opacity(0.9))
                .ledgerGlassChip(tint: tint, isSelected: on, shape: .capsule)
                .contentShape(Capsule())
        }
        .buttonStyle(GlassChipButtonStyle(scale: 0.96))
    }

    private var draftGoalLabel: String {
        let cur = store.goal(form.draft.goalId) ?? store.currentGoal
        return (cur?.emoji ?? "🌱") + " " + (cur?.name ?? "选择目标")
    }

    private var goalPicker: some View {
        HStack {
            Text("记到哪个目标").font(.caption).foregroundStyle(Theme.subtext)
            Spacer()
            Menu {
                ForEach(store.activeGoals) { g in
                    Button {
                        form.draft.goalId = g.id
                    } label: {
                        Text((form.draft.goalId == g.id ? "✓ " : "") + g.emoji + " " + g.name)
                    }
                }
            } label: {
                Text(draftGoalLabel + " ▾")
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(Theme.text)
                    .padding(.horizontal, 12)
                    .frame(minHeight: 44)
                    .background(Theme.controlFillStrong, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
        }
    }

    private var dateAndNote: some View {
        VStack(spacing: 8) {
            HStack {
                Text("日期（可补记）").font(.caption).foregroundStyle(Theme.subtext)
                Spacer()
                DatePicker("", selection: $form.draft.date, in: ...Date(), displayedComponents: .date)
                    .labelsHidden()
                    .datePickerStyle(.compact)
                    .environment(\.locale, Locale(identifier: "zh_CN"))
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(Theme.insetFill, in: RoundedRectangle(cornerRadius: 12, style: .continuous))

            TextField("备注（可不填，如：少喝一杯奶茶）", text: $form.draft.note)
                .focused($focused, equals: .note)
                .padding(.horizontal, 12)
                .frame(minHeight: 44)
                .background(Theme.inputFill, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .foregroundStyle(Theme.text)
                .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .onChange(of: form.draft.note) { newValue in
                    if newValue.count > 30 {
                        form.draft.note = String(newValue.prefix(30))
                    }
                }
        }
    }

    private var savingsSubmitLabel: String {
        let base = form.recordMode == "out" ? "取出" : "存入"
        if let amt = Double(form.draft.amount.trimmingCharacters(in: .whitespaces)), amt.isFinite, amt > 0 {
            return base + " " + Money.s(amt)
        }
        return base
    }

    private var savingsSubmitButton: some View {
        let isOut = form.recordMode == "out"
        return Button {
            focused = nil
            _ = store.submitRecordForm()
        } label: {
            Text(savingsSubmitLabel)
                .font(.headline)
                .frame(maxWidth: .infinity, minHeight: 52)
                .background(
                    LinearGradient(
                        colors: isOut ? [Theme.outSubmitA, Theme.outSubmitB]
                                      : [Theme.submitA, Theme.submitB],
                        startPoint: .top, endPoint: .bottom
                    ),
                    in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.18), lineWidth: 1)
                )
                .foregroundStyle(Theme.onAccent)
                .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(PressButtonStyle(scale: 0.97))
    }

    // MARK: Expense form (花钱)

    @ViewBuilder
    private var expenseForm: some View {
        HStack(spacing: 8) {
            Text("¥")
                .font(.title2.weight(.bold))
                .foregroundStyle(Theme.subtext)
            TextField("0", text: $form.expenseDraft.amount)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.center)
                .font(.system(size: 30, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(Theme.text)
                .focused($focused, equals: .amount)
        }
        .padding(.horizontal, 12)
        .frame(minHeight: 52)
        .background(Theme.inputFill, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .onTapGesture { focused = .amount }

        LazyVGrid(columns: [GridItem(.adaptive(minimum: 62), spacing: 8)], spacing: 8) {
            ForEach(LedgerExpenseCats.quick, id: \.self) { v in
                quickButton(v, warm: true)
            }
        }

        VStack(alignment: .leading, spacing: 6) {
            Text("分类").font(.caption).foregroundStyle(Theme.subtext)
            FlowLayout(spacing: 8) {
                ForEach(LedgerExpenseCats.categories, id: \.self) { cat in
                    ChipButton(title: cat,
                               icon: LedgerExpenseCats.icon(cat),
                               isOn: form.expenseDraft.category == cat,
                               tint: Theme.coral) {
                        form.expenseDraft.category = cat
                        form.expenseDraft.necessity = LedgerExpenseCats.defaultNecessity(cat)
                    }
                }
            }
        }

        VStack(alignment: .leading, spacing: 6) {
            Text("这笔钱算什么").font(.caption).foregroundStyle(Theme.subtext)
            HStack(spacing: 7) {
                ForEach(LedgerExpenseCats.necessityKeys, id: \.self) { key in
                    necessityButton(key)
                }
            }
        }

        VStack(spacing: 8) {
            HStack {
                Text("日期（可补记）").font(.caption).foregroundStyle(Theme.subtext)
                Spacer()
                DatePicker("", selection: $form.expenseDraft.date, in: ...Date(), displayedComponents: .date)
                    .labelsHidden()
                    .datePickerStyle(.compact)
                    .environment(\.locale, Locale(identifier: "zh_CN"))
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(Theme.insetFill, in: RoundedRectangle(cornerRadius: 12, style: .continuous))

            TextField("备注（可不填，如：奶茶）", text: $form.expenseDraft.note)
                .focused($focused, equals: .note)
                .padding(.horizontal, 12)
                .frame(minHeight: 44)
                .background(Theme.inputFill, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .foregroundStyle(Theme.text)
                .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .onChange(of: form.expenseDraft.note) { newValue in
                    if newValue.count > 30 {
                        form.expenseDraft.note = String(newValue.prefix(30))
                    }
                }
        }

        expenseSubmitButton
    }

    private func necessityButton(_ key: String) -> some View {
        let on = form.expenseDraft.necessity == key
        let tint = Theme.necessityColor(key)
        return Button {
            form.expenseDraft.necessity = key
        } label: {
            Text(LedgerExpenseCats.necessityLabel(key))
                .font(.caption.weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.72)
                .frame(maxWidth: .infinity, minHeight: 44)
                .foregroundStyle(on ? Theme.onPine : Theme.text.opacity(0.85))
                .ledgerGlassChip(tint: tint, isSelected: on, shape: .capsule)
                .contentShape(Capsule())
        }
        .buttonStyle(GlassChipButtonStyle(scale: 0.96))
    }

    private var expenseSubmitLabel: String {
        if let amt = Double(form.expenseDraft.amount.trimmingCharacters(in: .whitespaces)), amt.isFinite, amt > 0 {
            return "记下花钱 " + Money.s(amt)
        }
        return "记下花钱"
    }

    private var expenseSubmitButton: some View {
        Button {
            focused = nil
            _ = store.submitRecordForm()
        } label: {
            Text(expenseSubmitLabel)
                .font(.headline)
                .frame(maxWidth: .infinity, minHeight: 52)
                .background(
                    LinearGradient(colors: [Theme.spendSubmitA, Theme.spendSubmitB],
                                   startPoint: .top, endPoint: .bottom),
                    in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.18), lineWidth: 1)
                )
                .foregroundStyle(Theme.onCoralAccent)
                .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(PressButtonStyle(scale: 0.97))
    }
}

// MARK: - Ledger card

struct MonthGroup: Identifiable {
    let id: String
    let items: [LedgerRecord]
    let net: Double
}

struct LedgerCardView: View {
    @EnvironmentObject private var store: Store
    @State private var query = ""
    @State private var typeFilter = "all"
    @State private var goalFilter = "all"
    @State private var editing: LedgerRecord?
    // v2.3.5：首屏只建前 30 条，底部「展开更多」逐页追加，避免几百条流水一次性建满视图节点
    @State private var visibleLimit = LedgerCardView.pageSize
    private static let pageSize = 30

    private var filtered: [LedgerRecord] {
        var recs = store.state.records
        if typeFilter != "all" {
            recs = recs.filter { ($0.isOut ? "out" : "in") == typeFilter }
        }
        if goalFilter != "all" {
            recs = recs.filter { $0.goalId == goalFilter }
        }
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if !q.isEmpty {
            recs = recs.filter {
                $0.note.lowercased().contains(q) ||
                $0.category.lowercased().contains(q) ||
                store.goalName($0.goalId).lowercased().contains(q)
            }
        }
        return recs.sorted { a, b in
            a.date != b.date ? a.date > b.date : a.at > b.at
        }
    }

    private var groups: [MonthGroup] {
        var dict: [String: [LedgerRecord]] = [:]
        for r in filtered {
            let key = r.date.count >= 7 ? String(r.date.prefix(7)) : "未知"
            dict[key, default: []].append(r)
        }
        return dict.keys.sorted(by: >).map { key in
            let items = dict[key] ?? []
            let net = items.reduce(0.0) { $0 + ($1.isOut ? -$1.amount : $1.amount) }
            return MonthGroup(id: key, items: items, net: Money.round2(net))
        }
    }

    private var sortedGoals: [Goal] {
        store.state.goals.sorted { a, b in
            (a.archived ? 1 : 0) != (b.archived ? 1 : 0)
                ? (a.archived ? 1 : 0) < (b.archived ? 1 : 0)
                : a.createdAt < b.createdAt
        }
    }

    private var goalFilterLabel: String {
        if goalFilter == "all" { return "全部目标" }
        return store.goalName(goalFilter)
    }

    /// 按 visibleLimit 截断已算好的月分组（不重新排序）。
    private func visibleGroups(_ all: [MonthGroup]) -> [MonthGroup] {
        var remaining = visibleLimit
        var out: [MonthGroup] = []
        for g in all {
            if remaining <= 0 { break }
            let items = g.items.count > remaining ? Array(g.items.prefix(remaining)) : g.items
            out.append(MonthGroup(id: g.id, items: items, net: g.net))
            remaining -= items.count
        }
        return out
    }

    var body: some View {
        let grouped = groups
        let totalCount = grouped.reduce(0) { $0 + $1.items.count }
        let shown = visibleGroups(grouped)
        let shownCount = shown.reduce(0) { $0 + $1.items.count }
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("流水").font(.headline).foregroundStyle(Theme.text)
                Spacer()
                Menu {
                    Button("全部目标") { goalFilter = "all" }
                    ForEach(sortedGoals) { g in
                        Button((goalFilter == g.id ? "✓ " : "") + g.name) { goalFilter = g.id }
                    }
                } label: {
                    Text(goalFilterLabel + " ▾")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(Theme.subtext)
                        .lineLimit(1)
                        .padding(.horizontal, 8)
                        .frame(minHeight: 44)
                        .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
            }

            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .font(.footnote)
                    .foregroundStyle(Theme.subtext)
                TextField("搜备注、分类或目标", text: $query)
                    .font(.footnote)
                    .foregroundStyle(Theme.text)
                    .autocorrectionDisabled()
                if !query.isEmpty {
                    Button {
                        query = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(Theme.subtext)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 10)
            .frame(minHeight: 44)
            .background(Theme.inputFill, in: RoundedRectangle(cornerRadius: 10, style: .continuous))

            HStack(spacing: 8) {
                ForEach(["all", "in", "out"], id: \.self) { t in
                    ChipButton(title: typeLabel(t),
                               isOn: typeFilter == t,
                               tint: t == "out" ? Theme.out : Theme.mint) {
                        typeFilter = t
                    }
                }
                Spacer()
            }

            if grouped.isEmpty {
                VStack(spacing: 6) {
                    Text("🪙").font(.title2)
                    Text(store.state.records.isEmpty ? "还没有记录，记下第一笔吧" : "没有符合条件的记录")
                        .font(.footnote)
                        .foregroundStyle(Theme.subtext)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 18)
            } else {
                LazyVStack(alignment: .leading, spacing: 4) {
                    ForEach(shown) { group in
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(DayDate.monthLabel(group.id))
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(Theme.subtext)
                                Spacer()
                                Text((group.net < 0 ? "净取出 " : "净存入 ") + Money.s(abs(group.net)))
                                    .font(.caption2.weight(.medium))
                                    .monospacedDigit()
                                    .foregroundStyle(group.net < 0 ? Theme.out : Theme.mint.opacity(0.9))
                            }
                            .padding(.top, 4)
                            ForEach(group.items) { rec in
                                Button {
                                    editing = rec
                                } label: {
                                    recordRow(rec)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    if totalCount > shownCount {
                        Button {
                            visibleLimit += Self.pageSize
                        } label: {
                            Text("展开更多（还有 \(totalCount - shownCount) 条）")
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(Theme.mint)
                                .frame(maxWidth: .infinity, minHeight: 44)
                                .background(Theme.controlFillSoft, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .stroke(Theme.stroke, lineWidth: 1)
                                )
                                .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }
                        .buttonStyle(PressButtonStyle(scale: 0.97))
                    }
                }
            }
        }
        .card()
        .onChange(of: query) { _ in visibleLimit = Self.pageSize }
        .onChange(of: typeFilter) { _ in visibleLimit = Self.pageSize }
        .onChange(of: goalFilter) { _ in visibleLimit = Self.pageSize }
        .sheet(item: $editing) { rec in
            RecordEditorView(record: rec)
        }
    }

    private func typeLabel(_ t: String) -> String {
        if t == "in" { return "存入" }
        if t == "out" { return "取出" }
        return "全部"
    }

    private func recordRow(_ r: LedgerRecord) -> some View {
        HStack(spacing: 10) {
            Text(r.isOut ? "−" : "＋")
                .font(.subheadline.weight(.bold))
                .frame(width: 34, height: 34)
                .background(
                    LinearGradient(colors: r.isOut ? [Theme.outSubmitA, Theme.outSubmitB] : [Theme.submitA, Theme.submitB],
                                   startPoint: .topLeading, endPoint: .bottomTrailing),
                    in: RoundedRectangle(cornerRadius: 11, style: .continuous)
                )
                .foregroundStyle(Theme.onAccent)
                .overlay(
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .stroke(Color.white.opacity(0.28), lineWidth: 1)
                )
            VStack(alignment: .leading, spacing: 2) {
                Text(r.note.trimmingCharacters(in: .whitespaces).isEmpty ? r.category : r.note)
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(Theme.text)
                    .lineLimit(1)
                Text(DayDate.mdLabel(r.date) + " · " + r.category + " · " + store.goalName(r.goalId))
                    .font(.caption2)
                    .foregroundStyle(Theme.subtext)
                    .lineLimit(1)
            }
            Spacer(minLength: 6)
            Text((r.isOut ? "−" : "+") + Money.s(r.amount))
                .font(.footnote.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(r.isOut ? Theme.out : Theme.mint)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .frame(minHeight: 44)
        .background(
            LinearGradient(colors: [Theme.controlFill, Theme.controlFillSoft], startPoint: .top, endPoint: .bottom),
            in: RoundedRectangle(cornerRadius: 14, style: .continuous)
        )
        .contentShape(Rectangle())
    }
}

// MARK: - Edit record sheet

struct RecordEditorView: View {
    @EnvironmentObject private var store: Store
    @Environment(\.dismiss) private var dismiss
    let record: LedgerRecord

    @State private var type = "in"
    @State private var amountText = ""
    @State private var date = Date()
    @State private var category = "其他"
    @State private var note = ""
    @State private var goalId = ""
    @State private var loaded = false
    @State private var isLoading = false
    /// v2.4.7：编辑页是独立 sheet，根视图的 Toast 会被盖住，拒绝保存的原因直接显示在表单里
    @State private var saveError: String?

    private var categoryOptions: [String] {
        var opts = LedgerCats.forType(type)
        if !category.isEmpty && !opts.contains(category) { opts.append(category) }
        return opts
    }

    private var goalOptions: [Goal] {
        store.state.goals.filter { !$0.archived || $0.id == record.goalId }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("记录") {
                    Picker("类型", selection: $type) {
                        Text("存入").tag("in")
                        Text("取出").tag("out")
                    }
                    .pickerStyle(.segmented)
                    .onChange(of: type) { newType in
                        // 回填期间不重置分类，否则取出记录的原分类会被静默改掉
                        guard !isLoading else { return }
                        let cats = LedgerCats.forType(newType)
                        if !cats.contains(category) { category = cats.first ?? "其他" }
                    }
                    HStack {
                        Text("金额（元）")
                        TextField("0", text: $amountText)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                    }
                    DatePicker("日期", selection: $date, in: ...Date(), displayedComponents: .date)
                    Picker("分类", selection: $category) {
                        ForEach(categoryOptions, id: \.self) { c in
                            Text(c).tag(c)
                        }
                    }
                    TextField("备注", text: $note)
                    if goalOptions.count > 1 {
                        Picker("所属目标", selection: $goalId) {
                            ForEach(goalOptions) { g in
                                Text(g.emoji + " " + g.name + (g.archived ? "（已归档）" : "")).tag(g.id)
                            }
                        }
                    }
                    if let saveError = saveError {
                        Text(saveError)
                            .font(.footnote)
                            .foregroundStyle(Theme.danger)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

                Section {
                    Button(role: .destructive) {
                        store.deleteRecord(record.id)
                        dismiss()
                    } label: {
                        Text("删除这条记录").frame(maxWidth: .infinity)
                    }
                    Text("删除后 5 秒内可在底部点「撤回」恢复。")
                        .font(.caption)
                        .foregroundStyle(Theme.subtext)
                }
            }
            .scrollContentBackground(.hidden)
            .background(BackgroundView())
            .navigationTitle("编辑记录")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") { save() }
                }
            }
            .onAppear(perform: load)
        }
        .appTheme()
    }

    private func load() {
        guard !loaded else { return }
        loaded = true
        isLoading = true
        type = record.isOut ? "out" : "in"
        amountText = Money.plain(record.amount)
        date = DayDate.date(from: record.date)
        category = record.category
        note = record.note
        goalId = record.goalId
        DispatchQueue.main.async { isLoading = false }
    }

    private func save() {
        saveError = nil
        let amt = Double(amountText.trimmingCharacters(in: .whitespaces)) ?? 0
        guard amt.isFinite, amt >= 0.01, amt <= Money.maxAmount else {
            let msg = "金额要在 ¥0.01 到一万亿之间"
            store.showToast(msg)
            saveError = msg
            return
        }
        let dateStr = DayDate.string(from: date)
        var rec = record
        rec.type = type == "out" ? "out" : "in"
        rec.amount = Money.round2(amt)
        rec.category = category
        rec.date = dateStr
        rec.at = dateStr == DayDate.todayStr() ? DayDate.nowMs() : DayDate.noonMs(dateStr)
        rec.note = String(note.trimmingCharacters(in: .whitespacesAndNewlines).prefix(30))
        if goalOptions.count > 1 && !goalId.isEmpty {
            rec.goalId = goalId
        }
        if store.updateRecord(rec) {
            dismiss()
        } else {
            saveError = store.toast?.text ?? "这条修改保存不了，请检查金额、类型和目标"
        }
    }
}

// MARK: - Goal editor sheet (create + edit + reset progress)

struct GoalEditorView: View {
    @EnvironmentObject private var store: Store
    @Environment(\.dismiss) private var dismiss
    let goal: Goal?
    var carryInitial: Double = 0
    var carrySourceGoalId: String = ""

    @State private var name = ""
    @State private var emoji = "🌱"
    @State private var targetText = ""
    @State private var deadline = Date()
    @State private var hasDeadline = true
    @State private var initialText = "0"
    @State private var rhythm = "flexible"
    @State private var rhythmAmountText = ""
    @State private var accent = "mint"
    @State private var paused = false
    @State private var initialPaused = false
    @State private var loaded = false
    @State private var showResetConfirm = false

    private var isNew: Bool { goal == nil }

    var body: some View {
        NavigationStack {
            Form {
                accentSection
                emojiSection
                targetSection
                rhythmSection
                pauseSection
                if !isNew {
                    resetSection
                }
            }
            .scrollContentBackground(.hidden)
            .background(BackgroundView())
            .navigationTitle(isNew ? "新建目标" : "编辑目标")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(isNew ? "创建" : "保存") { save() }
                }
            }
            .onAppear(perform: load)
            .alert("重置进度", isPresented: $showResetConfirm) {
                Button("取消", role: .cancel) {}
                Button("确认重置", role: .destructive) {
                    if let g = goal {
                        store.resetGoalProgress(g.id)
                    }
                    dismiss()
                }
            } message: {
                Text("会把「\(goal?.name ?? "")」的初始金额清零，并删除它的记录。目标金额和日期保留。")
            }
        }
        .appTheme()
        .onChange(of: rhythm) { _ in
            Haptics.selection()
        }
    }

    // MARK: Sections

    private var accentSection: some View {
        Section("目标主题色") {
            HStack(spacing: 12) {
                ForEach(GoalMeta.accents, id: \.key) { a in
                    Button {
                        Haptics.selection()
                        accent = a.key
                    } label: {
                        Circle()
                            .fill(a.color)
                            .frame(width: 26, height: 26)
                            .padding(4)
                            .background(Theme.controlFill, in: Circle())
                            .overlay(
                                Circle().stroke(accent == a.key ? Theme.selectionRing : Color.clear, lineWidth: 2)
                            )
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(a.name)
                }
            }
            .padding(.vertical, 4)
        }
    }

    private var emojiSection: some View {
        Section("图标") {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 44), spacing: 8)], spacing: 8) {
                ForEach(LedgerCats.emojis, id: \.self) { e in
                    Button {
                        emoji = e
                    } label: {
                        Text(e)
                            .font(.title3)
                            .frame(width: 44, height: 40)
                            .background(emoji == e ? Theme.mint.opacity(0.25) : Theme.controlFill, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .stroke(emoji == e ? Theme.mint : Color.clear, lineWidth: 1.5)
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.vertical, 4)
        }
    }

    private var targetSection: some View {
        Section("目标") {
            TextField("目标名称（例如：旅行基金）", text: $name)
            HStack {
                Text("目标金额（元）")
                TextField("10000", text: $targetText)
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.trailing)
            }
            HStack(spacing: 8) {
                quickDownButton(title: "目标 −10%", pct: 10)
                quickDownButton(title: "目标 −20%", pct: 20)
            }
            Toggle("设截止日期", isOn: $hasDeadline)
                .tint(Theme.mint)
            if hasDeadline {
                DatePicker("目标日期", selection: $deadline, displayedComponents: .date)
            }
            HStack {
                Text("已经存了多少（元）")
                TextField("0", text: $initialText)
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.trailing)
            }
            if isNew && carryInitial > 0 {
                Text("上一目标多存的 " + Money.s(carryInitial) + " 已结转进初始金额。")
                    .font(.caption)
                    .foregroundStyle(Theme.mint)
            } else {
                Text("初始金额算进这个目标的已存金额，适合把旧账一起带进来。")
                    .font(.caption)
                    .foregroundStyle(Theme.subtext)
            }
        }
    }

    private func quickDownButton(title: String, pct: Double) -> some View {
        Button {
            Haptics.selection()
            let cur = Double(targetText.trimmingCharacters(in: .whitespaces)) ?? 0
            guard cur > 0 else { return }
            targetText = Money.plain(max(1, Money.round2(cur * (1 - pct / 100.0))))
        } label: {
            Text(title)
                .font(.caption.weight(.semibold))
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Theme.controlFill, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .foregroundStyle(Theme.text)
        }
        .buttonStyle(.plain)
    }

    private var rhythmSection: some View {
        Section("存钱节奏") {
            Picker("存钱节奏", selection: $rhythm) {
                Text("按周").tag("weekly")
                Text("发薪日").tag("payday")
                Text("随缘灵活").tag("flexible")
            }
            .pickerStyle(.segmented)
            HStack {
                Text("每次计划存多少（元）")
                TextField("可留空", text: $rhythmAmountText)
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.trailing)
            }
            Text(rhythmHint)
                .font(.caption)
                .foregroundStyle(Theme.subtext)
        }
    }

    private var rhythmHint: String {
        if rhythm == "weekly" { return "按周：每周存这个数，会出现在记账卡的「按计划」快捷按钮。" }
        if rhythm == "payday" { return "发薪日：每次发薪存这个数。" }
        return "随缘灵活：有空有钱就存，不设固定节奏。"
    }

    private var pauseSection: some View {
        Section {
            Toggle("暂时歇一会儿", isOn: $paused)
                .tint(Theme.need)
            Text("暂停催存和恢复提醒，一周后可随时回来。")
                .font(.caption)
                .foregroundStyle(Theme.subtext)
        }
    }

    private var resetSection: some View {
        Section {
            Button(role: .destructive) {
                showResetConfirm = true
            } label: {
                Text("重置这个目标的进度（清空已存）").frame(maxWidth: .infinity)
            }
        }
    }

    // MARK: Load / save

    private func load() {
        guard !loaded else { return }
        loaded = true
        if let g = goal {
            name = g.name
            emoji = g.emoji
            targetText = Money.plain(g.target)
            // 无截止日期的目标不要在编辑时被悄悄改成今天
            hasDeadline = !g.deadline.isEmpty
            deadline = DayDate.parse(g.deadline) ?? DayDate.parse(DayDate.addMonths(6)) ?? Date()
            initialText = Money.plain(g.initial)
            accent = GoalMeta.normalizeAccent(g.accent)
            rhythm = GoalMeta.normalizeRhythm(g.rhythm)
            if let ra = g.rhythmAmount, ra > 0 {
                rhythmAmountText = Money.plain(ra)
            } else {
                rhythmAmountText = ""
            }
            paused = RhythmEngine.isPausedNow(g)
            initialPaused = paused
        } else {
            name = ""
            emoji = "🌱"
            targetText = ""
            hasDeadline = true
            deadline = DayDate.parse(DayDate.addMonths(6)) ?? Date()
            initialText = carryInitial > 0 ? Money.plain(carryInitial) : "0"
            accent = "mint"
            rhythm = "flexible"
            rhythmAmountText = ""
            paused = false
            initialPaused = false
        }
    }

    private func save() {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanName = String((trimmed.isEmpty ? "存钱目标" : trimmed).prefix(20))
        let targetRaw = Double(targetText.trimmingCharacters(in: .whitespaces)) ?? 0
        guard targetRaw.isFinite, targetRaw >= 0.01, targetRaw <= Money.maxAmount else {
            store.showToast("目标金额要在 ¥0.01 到一万亿之间")
            return
        }
        let target = Money.round2(targetRaw)
        let deadlineStr = hasDeadline ? DayDate.string(from: deadline) : ""
        let initialRaw = Double(initialText.trimmingCharacters(in: .whitespaces)) ?? 0
        guard initialRaw.isFinite, initialRaw >= 0, initialRaw <= Money.maxAmount else {
            store.showToast("初始金额要在 ¥0 到一万亿之间")
            return
        }
        let initial = Money.round2(initialRaw)
        let raRaw = rhythmAmountText.trimmingCharacters(in: .whitespaces)
        let raParsed = raRaw.isEmpty ? nil : Double(raRaw)
        if let raParsed = raParsed, !raParsed.isFinite || raParsed < 0 || raParsed > Money.maxAmount {
            store.showToast("每次计划金额要在 ¥0 到一万亿之间")
            return
        }
        let raVal = raParsed.map { Money.round2($0) }
        let rhythmAmount: Double? = (raVal != nil && raVal! > 0) ? raVal : nil
        if var g = goal {
            g.name = cleanName
            g.emoji = emoji
            g.target = target
            g.deadline = deadlineStr
            g.initial = initial
            g.rhythm = GoalMeta.normalizeRhythm(rhythm)
            g.rhythmAmount = rhythmAmount
            g.accent = GoalMeta.normalizeAccent(accent)
            // 只有用户实际拨动了开关才改暂停状态；普通编辑不顺延 pausedUntil、不清 snooze
            if paused != initialPaused {
                if paused {
                    g.status = "paused"
                    g.pausedUntil = DayDate.string(from: DayDate.addDays(7, from: Date()))
                } else if g.status == "paused" {
                    g.status = "active"
                    g.pausedUntil = nil
                    g.snoozeUntil = nil
                } else {
                    // active 但有未来 pausedUntil（下周再开始）：关掉开关即取消顺延
                    g.pausedUntil = nil
                    g.snoozeUntil = nil
                }
            }
            store.updateGoal(g)
        } else {
            store.createGoal(name: cleanName, emoji: emoji, target: target, deadline: deadlineStr, initial: initial, rhythm: rhythm, rhythmAmount: rhythmAmount, accent: accent, paused: paused, carryFromGoalId: carrySourceGoalId.isEmpty ? nil : carrySourceGoalId)
        }
        dismiss()
    }
}

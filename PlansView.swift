import SwiftUI

// MARK: - Due plans card (top of Home)

struct DuePlansCard: View {
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var router: AppRouter

    private var due: [RecurringPlan] { store.duePlans }

    var body: some View {
        if !due.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("📅 定投计划已到期")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(Theme.gold)
                    Spacer()
                    Button("管理计划 ›") {
                        router.challengeSection = .plans
                        router.tab = .challenge
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.mint)
                    .buttonStyle(.plain)
                }
                ForEach(due) { p in
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text(p.title)
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(Theme.text)
                                .lineLimit(1)
                            Spacer(minLength: 6)
                            Text(Money.s(p.amount))
                                .font(.headline.weight(.heavy))
                                .monospacedDigit()
                                .foregroundStyle(Theme.gold)
                        }
                        Text("\(PlanPeriod.scheduleText(p)) 已到期 · 存入「\(store.goalName(p.goalId))」· \(planCategory(p))")
                            .font(.caption2)
                            .foregroundStyle(Theme.subtext)
                            .lineLimit(2)
                        HStack(spacing: 8) {
                            Button {
                                store.confirmPlan(p.id)
                            } label: {
                                Text("确认已存")
                                    .font(.footnote.weight(.bold))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 10)
                                    .background(Theme.mint, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                                    .foregroundStyle(Theme.onAccent)
                            }
                            .buttonStyle(.plain)
                            Button {
                                store.skipPlan(p.id)
                            } label: {
                                Text("跳过本期")
                                    .font(.footnote.weight(.semibold))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 10)
                                    .background(Theme.controlFill, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                                            .stroke(Theme.stroke, lineWidth: 1)
                                    )
                                    .foregroundStyle(Theme.text)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(12)
                    .background(Theme.insetFill, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .stroke(Theme.gold.opacity(0.3), lineWidth: 1)
                    )
                }
            }
            .tintedCard(tint: Theme.gold, padding: 18, strength: 0.22)
        }
    }

    private func planCategory(_ p: RecurringPlan) -> String {
        let c = (p.category ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return c.isEmpty ? "工资结余" : c
    }
}

// MARK: - Quick tool links under the goal card

struct QuickToolsRow: View {
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var router: AppRouter

    var body: some View {
        GlassGroup(spacing: 4) {
            HStack(spacing: 9) {
                toolButton(icon: "📅",
                           title: "定投计划",
                           subtitle: store.state.recurringPlans.isEmpty ? "还没设置" : "\(store.state.recurringPlans.count) 个计划",
                           badge: store.duePlans.isEmpty ? nil : "\(store.duePlans.count) 待确认",
                           badgeTint: Theme.gold,
                           bg: [Theme.amberCardTop, Theme.amberCardBottom],
                           iconBg: [Color(hex: 0xF8E2C4), Color(hex: 0xE9A65C)]) {
                    router.challengeSection = .plans
                    router.tab = .challenge
                }
                toolButton(icon: "🧊",
                           title: "冷静池",
                           subtitle: store.activeCooldownItems.isEmpty ? "想买先放一放" : "\(store.activeCooldownItems.count) 件冷却中",
                           badge: store.activeCooldownItems.isEmpty ? nil : "\(store.activeCooldownItems.count) 件",
                           badgeTint: Theme.sky,
                           bg: [Theme.iceCardTop, Theme.iceCardBottom],
                           iconBg: [Color(hex: 0xDCE8F4), Color(hex: 0x7BA7CE)]) {
                    router.challengeSection = .cooldown
                    router.tab = .challenge
                }
            }
        }
    }

    private func toolButton(icon: String, title: String, subtitle: String, badge: String?, badgeTint: Color, bg: [Color], iconBg: [Color], action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Text(icon)
                    .font(.system(size: 15))
                    .frame(width: 30, height: 30)
                    .background(
                        LinearGradient(colors: iconBg, startPoint: .topLeading, endPoint: .bottomTrailing),
                        in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .stroke(Color.white.opacity(0.32), lineWidth: 1)
                    )
                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(.footnote.weight(.bold))
                        .foregroundStyle(Theme.text)
                        .lineLimit(1)
                    Text(subtitle)
                        .font(.caption2)
                        .foregroundStyle(Theme.subtext)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                Spacer(minLength: 2)
                if let badge = badge {
                    Text(badge)
                        .font(.caption2.weight(.bold))
                        .lineLimit(1)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 4)
                        .background(badgeTint.opacity(0.16), in: Capsule())
                        .overlay(
                            Capsule().stroke(badgeTint.opacity(0.35), lineWidth: 1)
                        )
                        .foregroundStyle(badgeTint)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .ledgerGlassPanel(
                cornerRadius: 16,
                tint: badgeTint,
                tintOpacity: 0.18,
                legacyFills: bg,
                legacyStrokes: [badgeTint.opacity(0.36), badgeTint.opacity(0.36)]
            )
            // v2.3.5：入口卡去掉离屏阴影，改用更清晰的彩色描边
            // v2.4.0：iOS 26+ 换成带轻 tint 的原生液态玻璃入口卡
        }
        .buttonStyle(GlassChipButtonStyle(scale: 0.98))
    }
}

// MARK: - Plans section (Challenge tab → 定投计划)

struct PlansSectionView: View {
    @EnvironmentObject private var store: Store
    @Binding var showNewPlan: Bool
    @Binding var editPlan: RecurringPlan?
    @Binding var deletePlanTarget: RecurringPlan?

    private var sortedPlans: [RecurringPlan] {
        store.state.recurringPlans.sorted { a, b in
            let aa = a.enabled ? 0 : 1
            let bb = b.enabled ? 0 : 1
            if aa != bb { return aa < bb }
            return a.createdAt < b.createdAt
        }
    }

    private var enabledPlans: [RecurringPlan] {
        store.state.recurringPlans.filter { $0.enabled }
    }

    private var monthlyTotal: Double {
        Money.round2(enabledPlans.filter { $0.frequency == "monthly" }.reduce(0) { $0 + $1.amount })
    }

    private var weeklyTotal: Double {
        Money.round2(enabledPlans.filter { $0.frequency != "monthly" }.reduce(0) { $0 + $1.amount })
    }

    private var dueCount: Int { store.duePlans.count }

    var body: some View {
        VStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("周期定投计划")
                        .font(.headline)
                        .foregroundStyle(Theme.text)
                    Spacer()
                    Button {
                        showNewPlan = true
                    } label: {
                        Text("＋ 新建计划")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(Theme.mint)
                    }
                    .buttonStyle(.plain)
                }
                Text("到日子会在总览顶部提醒，点「确认已存」就记一笔存入，也可以跳过本期。")
                    .font(.footnote)
                    .foregroundStyle(Theme.subtext)

                HStack(spacing: 8) {
                    statBox(value: "\(enabledPlans.count) 个", label: "进行中")
                    statBox(value: Money.s(monthlyTotal), label: "每月定投")
                    statBox(value: Money.s(weeklyTotal), label: "每周定投")
                }

                if dueCount > 0 {
                    Text("本期有 \(dueCount) 个计划待确认，总览顶部也可以一键确认。")
                        .font(.caption)
                        .foregroundStyle(Theme.gold)
                }

                if sortedPlans.isEmpty {
                    VStack(spacing: 6) {
                        Text("📅").font(.title2)
                        Text("还没有定投计划。把发工资日、每周五这种固定日子设成计划，到日子一键确认存进来。")
                            .font(.footnote)
                            .foregroundStyle(Theme.subtext)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                } else {
                    VStack(spacing: 8) {
                        ForEach(sortedPlans) { p in
                            PlanRowView(plan: p,
                                        onConfirm: { store.confirmPlan(p.id) },
                                        onSkip: { store.skipPlan(p.id) },
                                        onEdit: { editPlan = p },
                                        onToggle: { store.togglePlanEnabled(p.id) },
                                        onDelete: { deletePlanTarget = p })
                        }
                    }
                }
            }
            .card()

            VStack(alignment: .leading, spacing: 8) {
                Text("怎么用")
                    .font(.headline)
                    .foregroundStyle(Theme.text)
                Text("每月计划选 1–28 日（避开月底没有 29–31 号的问题），每周计划选周一到周日。计划只是提醒 + 一键记账，不会自动从银行卡扣款，钱还是你自己转。")
                    .font(.footnote)
                    .foregroundStyle(Theme.subtext)
            }
            .card()
        }
    }

    private func statBox(value: String, label: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(.subheadline.weight(.bold))
                .monospacedDigit()
                .foregroundStyle(Theme.text)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(label)
                .font(.caption2)
                .foregroundStyle(Theme.subtext)
        }
        .padding(9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.insetFill, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}

// MARK: - Plan row

struct PlanRowView: View {
    @EnvironmentObject private var store: Store
    let plan: RecurringPlan
    let onConfirm: () -> Void
    let onSkip: () -> Void
    let onEdit: () -> Void
    let onToggle: () -> Void
    let onDelete: () -> Void

    private var due: Bool { store.planIsDue(plan) }
    private var paused: Bool { !plan.enabled }
    private var confirmed: Bool { plan.lastConfirmedPeriod == PlanPeriod.periodKey(for: plan) }

    private var badgeText: String {
        if paused { return "已暂停" }
        if due { return "本期待确认" }
        if confirmed { return "本期已处理" }
        return "未到日子"
    }

    private var badgeColor: Color {
        if paused { return Theme.subtext }
        if due { return Theme.gold }
        if confirmed { return Theme.mint }
        return Theme.subtext
    }

    private var categoryText: String {
        let c = (plan.category ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return c.isEmpty ? "工资结余" : c
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(plan.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.text)
                    .lineLimit(1)
                Text(badgeText)
                    .font(.caption2.weight(.bold))
                    .lineLimit(1)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(badgeColor.opacity(0.15), in: Capsule())
                    .foregroundStyle(badgeColor)
                Spacer(minLength: 4)
                Text(Money.s(plan.amount))
                    .font(.subheadline.weight(.heavy))
                    .monospacedDigit()
                    .foregroundStyle(Theme.mint)
            }
            Text("\(PlanPeriod.scheduleText(plan)) · 存入「\(store.goalName(plan.goalId))」· \(categoryText)")
                .font(.caption2)
                .foregroundStyle(Theme.subtext)
                .lineLimit(2)

            if due {
                HStack(spacing: 8) {
                    Button(action: onConfirm) {
                        Text("确认已存")
                            .font(.footnote.weight(.bold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 9)
                            .background(Theme.mint, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .foregroundStyle(Theme.onAccent)
                    }
                    .buttonStyle(.plain)
                    Button(action: onSkip) {
                        Text("跳过本期")
                            .font(.footnote.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 9)
                            .background(Theme.controlFill, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .stroke(Theme.gold.opacity(0.4), lineWidth: 1)
                            )
                            .foregroundStyle(Theme.gold)
                    }
                    .buttonStyle(.plain)
                }
            }

            HStack(spacing: 8) {
                miniButton("编辑", action: onEdit)
                miniButton(paused ? "启用" : "暂停", action: onToggle)
                miniButton("删除", tint: Theme.out, action: onDelete)
                Spacer()
            }
        }
        .padding(12)
        .background(Theme.controlFillSoft, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(due ? Theme.gold.opacity(0.36) : Theme.stroke, lineWidth: 1)
        )
        .opacity(paused ? 0.65 : 1)
    }

    private func miniButton(_ title: String, tint: Color = Theme.text, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.caption.weight(.medium))
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Theme.controlFill, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .stroke(Theme.stroke, lineWidth: 1)
                )
                .foregroundStyle(tint)
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Plan editor sheet

struct PlanEditorView: View {
    @EnvironmentObject private var store: Store
    @Environment(\.dismiss) private var dismiss
    let plan: RecurringPlan?

    @State private var title = ""
    @State private var amountText = ""
    @State private var frequency = "weekly"
    @State private var dayOfWeek = 5
    @State private var dayOfMonth = 1
    @State private var goalId = ""
    @State private var category = "工资结余"
    @State private var enabled = true
    @State private var loaded = false

    private var isNew: Bool { plan == nil }
    private let dowNames = ["周一", "周二", "周三", "周四", "周五", "周六", "周日"]

    private var goalOptions: [Goal] {
        // 新计划只能存入未归档目标；编辑已有计划时保留它当前的目标（哪怕已归档）以便改走
        store.state.goals
            .filter { !$0.archived || $0.id == plan?.goalId }
            .sorted { a, b in
                let aa = a.archived ? 1 : 0
                let bb = b.archived ? 1 : 0
                if aa != bb { return aa < bb }
                return a.createdAt < b.createdAt
            }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("计划") {
                    TextField("计划名称（例如：发工资定存）", text: $title)
                        .onChange(of: title) { newValue in
                            if newValue.count > 20 {
                                title = String(newValue.prefix(20))
                            }
                        }
                    HStack {
                        Text("金额（元）")
                        TextField("1000", text: $amountText)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                    }
                }

                Section("周期") {
                    Picker("周期", selection: $frequency) {
                        Text("每周").tag("weekly")
                        Text("每月").tag("monthly")
                    }
                    .pickerStyle(.segmented)

                    if frequency == "weekly" {
                        Picker("每周几", selection: $dayOfWeek) {
                            ForEach(1...7, id: \.self) { d in
                                Text(dowNames[d - 1]).tag(d)
                            }
                        }
                    } else {
                        Picker("每月几号", selection: $dayOfMonth) {
                            ForEach(1...28, id: \.self) { d in
                                Text("\(d) 号").tag(d)
                            }
                        }
                    }
                }

                Section("存入") {
                    Picker("存入目标", selection: $goalId) {
                        ForEach(goalOptions) { g in
                            Text(g.emoji + " " + g.name + (g.archived ? "（已归档）" : "")).tag(g.id)
                        }
                    }
                    Picker("分类", selection: $category) {
                        ForEach(LedgerCats.income, id: \.self) { c in
                            Text(c).tag(c)
                        }
                    }
                }

                Section {
                    Toggle("启用这个计划", isOn: $enabled)
                    Text("到日子会在总览顶部提醒，点「确认已存」自动记一笔存入；不会自动扣款。")
                        .font(.caption)
                        .foregroundStyle(Theme.subtext)
                }
            }
            .scrollContentBackground(.hidden)
            .background(BackgroundView())
            .navigationTitle(isNew ? "新建定投计划" : "编辑定投计划")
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
        }
        .appTheme()
    }

    private func load() {
        guard !loaded else { return }
        loaded = true
        if let p = plan {
            title = p.title
            amountText = Money.plain(p.amount)
            frequency = p.frequency == "monthly" ? "monthly" : "weekly"
            dayOfWeek = min(7, max(1, p.dayOfWeek ?? 5))
            dayOfMonth = min(28, max(1, p.dayOfMonth ?? 1))
            goalId = p.goalId.isEmpty ? (store.currentGoal?.id ?? goalOptions.first?.id ?? "") : p.goalId
            category = p.category ?? "工资结余"
            enabled = p.enabled
        } else {
            title = ""
            amountText = ""
            frequency = "weekly"
            let cal = Calendar(identifier: .gregorian)
            let wd = cal.component(.weekday, from: Date())
            dayOfWeek = (wd + 5) % 7 + 1
            let dom = cal.component(.day, from: Date())
            dayOfMonth = min(28, max(1, dom))
            goalId = store.currentGoal?.id ?? goalOptions.first?.id ?? ""
            category = "工资结余"
            enabled = true
        }
    }

    private func save() {
        let trimmedAmount = amountText.trimmingCharacters(in: .whitespacesAndNewlines)
        let amtRaw = Double(trimmedAmount) ?? 0
        guard amtRaw.isFinite, amtRaw >= 0.01, amtRaw <= Money.maxAmount else {
            store.showToast("金额要在 ¥0.01 到一万亿之间")
            return
        }
        let amt = Money.round2(amtRaw)
        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalTitle = cleanTitle.isEmpty ? "定投计划" : String(cleanTitle.prefix(20))
        let gid = goalId.isEmpty ? (store.currentGoal?.id ?? goalOptions.first?.id ?? "") : goalId
        if var existing = plan {
            existing.title = finalTitle
            existing.amount = amt
            existing.frequency = frequency
            existing.goalId = gid
            existing.category = category
            existing.enabled = enabled
            if frequency == "monthly" {
                existing.dayOfMonth = dayOfMonth
                existing.dayOfWeek = nil
            } else {
                existing.dayOfWeek = dayOfWeek
                existing.dayOfMonth = nil
            }
            _ = store.upsertPlan(existing)
        } else {
            let p = RecurringPlan(id: UUID().uuidString,
                                  goalId: gid,
                                  title: finalTitle,
                                  amount: amt,
                                  frequency: frequency,
                                  dayOfWeek: frequency == "weekly" ? dayOfWeek : nil,
                                  dayOfMonth: frequency == "monthly" ? dayOfMonth : nil,
                                  category: category,
                                  enabled: enabled,
                                  lastConfirmedPeriod: nil,
                                  createdAt: ISODate.nowString())
            _ = store.upsertPlan(p)
        }
        dismiss()
    }
}

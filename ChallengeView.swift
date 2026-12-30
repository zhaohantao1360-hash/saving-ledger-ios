import SwiftUI

struct ChallengeView: View {
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var router: AppRouter
    @Environment(\.horizontalSizeClass) private var hSize

    @State private var loText = "1"
    @State private var hiText = "365"
    @State private var showReset52 = false
    @State private var showReset365 = false
    @State private var showNewPlan = false
    @State private var editPlan: RecurringPlan?
    @State private var deletePlanTarget: RecurringPlan?
    @FocusState private var rangeFocus: RangeField?

    enum RangeField { case lo, hi }

    private var isRegular: Bool { hSize == .regular }

    private var deletePlanBinding: Binding<Bool> {
        Binding(get: { deletePlanTarget != nil }, set: { if !$0 { deletePlanTarget = nil } })
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                sectionPicker
                switch router.challengeSection {
                case .challenge:
                    challengeContent
                case .plans:
                    PlansSectionView(showNewPlan: $showNewPlan, editPlan: $editPlan, deletePlanTarget: $deletePlanTarget)
                case .cooldown:
                    CooldownSectionView()
                }
            }
            .frame(maxWidth: 1120)
            .frame(maxWidth: .infinity)
            .padding(16)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(BackgroundView())
        .navigationTitle("挑战")
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("完成") { rangeFocus = nil }
            }
        }
        .onAppear { syncRangeTexts() }
        .onChange(of: store.state.challenges.d365.range) { _ in
            syncRangeTexts()
        }
        .sheet(isPresented: $showNewPlan) {
            PlanEditorView(plan: nil)
        }
        .sheet(item: $editPlan) { p in
            PlanEditorView(plan: p)
        }
        .alert("删除定投计划", isPresented: deletePlanBinding, presenting: deletePlanTarget) { p in
            Button("取消", role: .cancel) { deletePlanTarget = nil }
            Button("删除", role: .destructive) {
                store.deletePlan(p.id)
                deletePlanTarget = nil
            }
        } message: { p in
            Text("删除「\(p.title)」后不会再提醒。已经确认记下的存入记录会保留。")
        }
    }

    // MARK: Section picker (挑战 / 定投计划 / 冷静池)

    @ViewBuilder
    private var sectionPicker: some View {
        // v2.4.2：统一轻量纯色胶囊分段，去掉 iOS 26 玻璃套玻璃
        HStack(spacing: 4) { sectionButtons }
            .padding(4)
            .background(Theme.controlFill, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(Theme.stroke, lineWidth: 1)
            )
    }

    @ViewBuilder
    private var sectionButtons: some View {
        ForEach(ChallengeSection.allCases) { sec in
            let on = router.challengeSection == sec
            Button {
                router.challengeSection = sec
            } label: {
                HStack(spacing: 4) {
                    Text(sec.shortTitle)
                        .font(.footnote.weight(.semibold))
                        .lineLimit(1)
                    if let n = badgeCount(sec), n > 0 {
                        Text("\(n)")
                            .font(.system(size: 10, weight: .bold))
                            .monospacedDigit()
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(Theme.gold.opacity(0.22), in: Capsule())
                            .foregroundStyle(Theme.gold)
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 9)
                .foregroundStyle(on ? Theme.onPine : Theme.subtext)
                .ledgerGlassChip(tint: Theme.mint, isSelected: on, shape: .capsule)
                .contentShape(Capsule())
            }
            .buttonStyle(GlassChipButtonStyle(scale: 0.97))
        }
    }

    private func badgeCount(_ sec: ChallengeSection) -> Int? {
        switch sec {
        case .challenge: return nil
        case .plans: return store.duePlans.count
        case .cooldown: return store.activeCooldownItems.count
        }
    }

    @ViewBuilder
    private var challengeContent: some View {
        if isRegular {
            HStack(alignment: .top, spacing: 18) {
                VStack(spacing: 14) {
                    week52Card
                    methodsCard
                }
                .frame(maxWidth: .infinity, alignment: .top)
                VStack(spacing: 14) {
                    day365Card
                }
                .frame(maxWidth: .infinity, alignment: .top)
            }
        } else {
            VStack(spacing: 14) {
                week52Card
                day365Card
                methodsCard
            }
        }
    }

    private func syncRangeTexts() {
        let r = store.state.challenges.d365.range
        let lo = String(r.first ?? 1)
        let hi = String(r.last ?? 365)
        // v2.4.6：值没变就不写 @State，避免首次出现 / 切页时无意义地再重绘一次 365 格
        if loText != lo { loText = lo }
        if hiText != hi { hiText = hi }
    }

    private func applyRange() {
        rangeFocus = nil
        let loTrim = loText.trimmingCharacters(in: .whitespaces)
        let hiTrim = hiText.trimmingCharacters(in: .whitespaces)
        guard let lo = Int(loTrim), let hi = Int(hiTrim) else {
            store.showToast("填一个 1–365 的数字")
            return
        }
        store.apply365Range(lo: lo, hi: hi)
    }

    // MARK: 52-week card

    private var week52Card: some View {
        // v2.4.6：一次预算 Set，统计 / 进度条 / 52 格 / 重置提示共用，不再重复排序扫描
        let doneSet: Set<Int> = Set(store.state.challenges.w52.done.keys.compactMap { Int($0) }.filter { (1...52).contains($0) })
        let total: Double = Double(doneSet.reduce(0) { (acc: Int, w: Int) -> Int in acc + w * 10 })
        let remaining: Double = max(0, 13780 - total)
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("52 周存钱法")
                    .font(.headline)
                    .foregroundStyle(Theme.text)
                Spacer()
                Button("重置") { showReset52 = true }
                    .font(.footnote)
                    .foregroundStyle(Theme.subtext)
            }
            Text("第 1 周 ¥10，第 2 周 ¥20……每周比上周多存 ¥10。走完一年一共 ¥13,780。")
                .font(.footnote)
                .foregroundStyle(Theme.subtext)

            HStack(spacing: 8) {
                chalStat(value: "\(doneSet.count)", unit: "/52", label: "已完成")
                chalStat(value: Money.s(total), unit: nil, label: "已存下")
                chalStat(value: Money.s(remaining), unit: nil, label: "还差")
            }

            ProgressBar(progress: Double(doneSet.count) / 52.0, height: 8, colors: [Theme.goldDeep, Theme.gold])

            Toggle(isOn: Binding(get: { store.state.settings.autoRecordChallenge },
                                set: { store.setAutoRecordChallenge($0) })) {
                Text("打卡时自动记一笔存入（分类「挑战打卡」），账本和统计会一起更新；52 周与 365 天共用这个开关")
                    .font(.caption)
                    .foregroundStyle(Theme.subtext)
            }
            .tint(Theme.mint)

            LazyVGrid(columns: [GridItem(.adaptive(minimum: 68), spacing: 6)], spacing: 6) {
                ForEach(1...52, id: \.self) { w in
                    WeekCellView(week: w, done: doneSet.contains(w)) {
                        store.toggleWeek(w)
                    }
                }
            }
        }
        .card()
        .alert("重置 52 周挑战", isPresented: $showReset52) {
            Button("取消", role: .cancel) {}
            Button("确认重置", role: .destructive) { store.resetChallenge52() }
        } message: {
            Text("会清掉 \(doneSet.count) 个打卡标记，已经记进账本的记录会保留（那都是真的存下的钱）。")
        }
    }

    // MARK: 365-day card

    private var day365Card: some View {
        // v2.4.6：切页卡顿主因之一——以前 365 格每格都调 store.todayPick（每次 DateFormatter），
        // 且 daysDone 被反复 map+sort。现在一次预算好 Set / 总额 / 今日抽中数字，格子直接读局部值。
        let doneSet: Set<Int> = Set(store.state.challenges.d365.done.keys.compactMap { Int($0) }.filter { (1...365).contains($0) })
        let total: Double = Double(doneSet.reduce(0) { (acc: Int, d: Int) -> Int in acc + d })
        let remaining: Double = max(0, 66795 - total)
        let pick: Int? = store.state.challenges.d365.picks[DayDate.todayStr()]
        let columns: [GridItem] = gridColumns365
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("365 天存钱法")
                    .font(.headline)
                    .foregroundStyle(Theme.text)
                Spacer()
                Button("重置") { showReset365 = true }
                    .font(.footnote)
                    .foregroundStyle(Theme.subtext)
            }
            Text("每天挑一个还没用过的数字存下，1 到 365 全部走完是 ¥66,795。手头紧的日子挑小数字；打卡和 52 周共用上面的自动记账开关。")
                .font(.footnote)
                .foregroundStyle(Theme.subtext)

            HStack(spacing: 10) {
                pickBox(pick: pick, doneSet: doneSet)
                Spacer(minLength: 6)
                Button("抽一个") { store.pick365() }
                    .font(.footnote.weight(.semibold))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(Theme.controlFillStrong, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .foregroundStyle(Theme.text)
                    .buttonStyle(.plain)
            }
            .padding(10)
            .background(Theme.insetFill, in: RoundedRectangle(cornerRadius: 12, style: .continuous))

            if let p = pick, !doneSet.contains(p) {
                Button {
                    store.toggle365(p)
                } label: {
                    Text("存下 ¥\(p)")
                        .font(.subheadline.weight(.semibold))
                        .monospacedDigit()
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(Theme.mint, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .foregroundStyle(Theme.onAccent)
                }
                .buttonStyle(.plain)
            }

            HStack(spacing: 8) {
                Text("抽取范围").font(.footnote).foregroundStyle(Theme.subtext)
                TextField("1", text: $loText)
                    .keyboardType(.numberPad)
                    .multilineTextAlignment(.center)
                    .focused($rangeFocus, equals: .lo)
                    .frame(width: 56)
                    .padding(.vertical, 7)
                    .background(Theme.inputFill, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                    .foregroundStyle(Theme.text)
                Text("–").foregroundStyle(Theme.subtext)
                TextField("365", text: $hiText)
                    .keyboardType(.numberPad)
                    .multilineTextAlignment(.center)
                    .focused($rangeFocus, equals: .hi)
                    .frame(width: 56)
                    .padding(.vertical, 7)
                    .background(Theme.inputFill, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                    .foregroundStyle(Theme.text)
                Spacer(minLength: 4)
                Button("应用") { applyRange() }
                    .font(.footnote.weight(.semibold))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(Theme.controlFillStrong, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .foregroundStyle(Theme.text)
                    .buttonStyle(.plain)
            }

            HStack(spacing: 8) {
                chalStat(value: "\(doneSet.count)", unit: "/365", label: "已完成")
                chalStat(value: Money.s(total), unit: nil, label: "已存下")
                chalStat(value: Money.s(remaining), unit: nil, label: "还差")
            }

            ProgressBar(progress: Double(doneSet.count) / 365.0, height: 8)

            day365Grid(doneSet: doneSet, pick: pick, columns: columns)
        }
        .card()
        .alert("重置 365 天挑战", isPresented: $showReset365) {
            Button("取消", role: .cancel) {}
            Button("确认重置", role: .destructive) { store.resetChallenge365() }
        } message: {
            Text("会清掉 \(doneSet.count) 个打卡标记，已经记进账本的记录会保留（那都是真的存下的钱）。")
        }
    }

    private func day365Grid(doneSet: Set<Int>, pick: Int?, columns: [GridItem]) -> some View {
        LazyVGrid(columns: columns, spacing: 3) {
            ForEach(1...365, id: \.self) { n in
                let isDone = doneSet.contains(n)
                let isPicked = pick == n
                Button {
                    store.toggle365(n)
                } label: {
                    DayCellView(n: n, done: isDone, picked: isPicked)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("存下 ¥\(n)" + (isDone ? "，已完成" : (isPicked ? "，今天抽中" : "，未完成")))
                .accessibilityAddTraits(isDone ? AccessibilityTraits.isSelected : AccessibilityTraits())
            }
        }
    }

    private var gridColumns365: [GridItem] {
        let count = isRegular ? 18 : 15
        return Array(repeating: GridItem(.flexible(), spacing: 3), count: count)
    }

    @ViewBuilder
    private func pickBox(pick: Int?, doneSet: Set<Int>) -> some View {
        if let p = pick {
            HStack(spacing: 2) {
                Text("今天抽到").font(.footnote).foregroundStyle(Theme.subtext)
                Text("¥\(p)").font(.footnote.weight(.bold)).monospacedDigit().foregroundStyle(Theme.gold)
                if doneSet.contains(p) {
                    Text(" · 已存").font(.caption).foregroundStyle(Theme.mint)
                }
            }
        } else {
            Text("今天还没抽").font(.footnote).foregroundStyle(Theme.subtext)
        }
    }

    private func chalStat(value: String, unit: String?, label: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline, spacing: 1) {
                Text(value)
                    .font(.subheadline.weight(.bold))
                    .monospacedDigit()
                    .foregroundStyle(Theme.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.55)
                if let unit = unit {
                    Text(unit).font(.caption2).foregroundStyle(Theme.subtext)
                }
            }
            Text(label).font(.caption2).foregroundStyle(Theme.subtext)
        }
        .padding(9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.insetFill, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    // MARK: Methods + daily tip

    private var methodsCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("存钱方法").font(.headline).foregroundStyle(Theme.text)
                Spacer()
                Text("挑一条先做起来").font(.caption2).foregroundStyle(Theme.subtext)
            }
            ForEach(LedgerCats.methods.indices, id: \.self) { i in
                methodRow(LedgerCats.methods[i])
            }
            Text("今日一句：" + LedgerCats.dailyTip)
                .font(.footnote)
                .foregroundStyle(Theme.gold)
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Theme.gold.opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .card()
    }

    private func methodRow(_ m: (title: String, text: String)) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(m.title).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text)
            Text(m.text).font(.footnote).foregroundStyle(Theme.subtext)
        }
        .padding(.vertical, 2)
    }
}

struct WeekCellView: View {
    let week: Int
    let done: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 2) {
                Text("第\(week)周").font(.system(size: 10, weight: .medium))
                Text("¥\(week * 10)").font(.system(size: 11, weight: .semibold)).monospacedDigit()
            }
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 7)
            .background(done ? Theme.gold.opacity(0.24) : Theme.controlFill, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .stroke(done ? Theme.gold : Theme.stroke, lineWidth: 1)
            )
            .foregroundStyle(done ? Theme.gold : Theme.text.opacity(0.85))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("第 \(week) 周，存 ¥\(week * 10)" + (done ? "，已完成" : "，未完成"))
        .accessibilityAddTraits(done ? AccessibilityTraits.isSelected : AccessibilityTraits())
    }
}

struct DayCellView: View {
    let n: Int
    let done: Bool
    let picked: Bool

    private var borderColor: Color {
        if done { return Theme.mint.opacity(0.9) }
        if picked { return Theme.gold }
        return Color.clear
    }

    private var textColor: Color {
        if done { return Theme.mint }
        if picked { return Theme.gold }
        return Theme.text.opacity(0.8)
    }

    var body: some View {
        Text("\(n)")
            .font(.system(size: 9, weight: .medium))
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .frame(maxWidth: .infinity)
            .frame(height: 22)
            .background(done ? Theme.mint.opacity(0.26) : Theme.controlFill, in: RoundedRectangle(cornerRadius: 5, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .stroke(borderColor, lineWidth: picked && !done ? 1.4 : 0.8)
            )
            .foregroundStyle(textColor)
            .contentShape(Rectangle())
    }
}

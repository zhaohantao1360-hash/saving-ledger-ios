import SwiftUI
import Foundation

// MARK: - Cooldown pool section (Challenge tab → 冷静池)

struct CooldownSectionView: View {
    @EnvironmentObject private var store: Store

    @State private var title = ""
    @State private var amountText = ""
    @State private var hours = 24
    @State private var goalId = ""
    @FocusState private var focus: Field?

    enum Field { case title, amount }

    private var goals: [Goal] { store.activeGoals }

    private var goalLabel: String {
        if let g = goals.first(where: { $0.id == goalId }) {
            return g.emoji + " " + g.name
        }
        let cur = store.currentGoal
        return (cur?.emoji ?? "🌱") + " " + (cur?.name ?? "当前目标")
    }

    var body: some View {
        VStack(spacing: 14) {
            summaryCard
            addCard
            listCard
        }
        .onAppear { syncGoal() }
        .onChange(of: store.state.activeGoalId) { _ in syncGoal() }
        .onChange(of: store.state.goals.count) { _ in syncGoal() }
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("完成") { focus = nil }
            }
        }
    }

    private func syncGoal() {
        if goalId.isEmpty || !goals.contains(where: { $0.id == goalId }) {
            goalId = store.currentGoal?.id ?? goals.first?.id ?? ""
        }
    }

    // MARK: Summary

    private var summaryCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("🧊 冷静池 · 忍住已省下")
                .font(.footnote)
                .foregroundStyle(Theme.subtext)
            Text(Money.s(store.cooldownSavedTotal))
                .font(.system(size: 32, weight: .heavy, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(Theme.mint)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text("冷却中 \(store.activeCooldownItems.count) 件 · 忍住 \(store.cooldownSavedCount) 件 · 还是买了 \(store.cooldownBoughtCount) 件")
                .font(.caption)
                .foregroundStyle(Theme.subtext)
        }
        .card()
    }

    // MARK: Add form

    private var addCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("想买点什么？先放冷静池")
                .font(.headline)
                .foregroundStyle(Theme.text)

            TextField("想买的东西（例如：新耳机）", text: $title)
                .focused($focus, equals: .title)
                .padding(10)
                .background(Color.black.opacity(0.25), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .foregroundStyle(Theme.text)
                .onChange(of: title) { newValue in
                    if newValue.count > 20 {
                        title = String(newValue.prefix(20))
                    }
                }

            HStack(spacing: 8) {
                Text("¥")
                    .font(.headline)
                    .foregroundStyle(Theme.subtext)
                TextField("价格", text: $amountText)
                    .keyboardType(.decimalPad)
                    .focused($focus, equals: .amount)
                    .padding(10)
                    .background(Color.black.opacity(0.25), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .foregroundStyle(Theme.text)
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("冷静多久")
                    .font(.caption)
                    .foregroundStyle(Theme.subtext)
                HStack(spacing: 7) {
                    ForEach([12, 24, 72], id: \.self) { h in
                        hourButton(h)
                    }
                }
            }

            if goals.isEmpty {
                Text("还没有目标，先在「我的」新建一个，忍住了才有地方转存。")
                    .font(.caption)
                    .foregroundStyle(Theme.subtext)
            } else {
                HStack {
                    Text("忍住了转存到")
                        .font(.caption)
                        .foregroundStyle(Theme.subtext)
                    Spacer(minLength: 6)
                    Menu {
                        ForEach(goals) { g in
                            Button((goalId == g.id ? "✓ " : "") + g.emoji + " " + g.name) {
                                goalId = g.id
                            }
                        }
                    } label: {
                        Text(goalLabel + " ▾")
                            .font(.footnote.weight(.medium))
                            .foregroundStyle(Theme.text)
                            .lineLimit(1)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                }
            }

            Button {
                focus = nil
                let amt = Double(amountText.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0
                let gid = goalId.isEmpty ? (store.currentGoal?.id ?? "") : goalId
                if store.addCooldownItem(title: title, amount: amt, hours: hours, goalId: gid) {
                    title = ""
                    amountText = ""
                    hours = 24
                }
            } label: {
                Text("放进冷静池")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(Theme.mint, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .foregroundStyle(Color.black)
            }
            .buttonStyle(.plain)
        }
        .card()
    }

    private func hourButton(_ h: Int) -> some View {
        let on = hours == h
        return Button {
            hours = h
        } label: {
            Text("\(h) 小时")
                .font(.footnote.weight(.semibold))
                .lineLimit(1)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 9)
                .background(on ? Theme.mint.opacity(0.2) : Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(on ? Theme.mint.opacity(0.7) : Theme.stroke, lineWidth: 1)
                )
                .foregroundStyle(on ? Theme.mint : Theme.text.opacity(0.85))
        }
        .buttonStyle(.plain)
    }

    // MARK: Active + resolved list

    private var listCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("冷却中")
                    .font(.headline)
                    .foregroundStyle(Theme.text)
                Spacer()
                Text("到点再决定")
                    .font(.caption2)
                    .foregroundStyle(Theme.subtext)
            }

            if store.activeCooldownItems.isEmpty {
                VStack(spacing: 6) {
                    Text("🧊").font(.title2)
                    Text("现在没有冷却中的东西。想买什么先放进来，等倒计时结束再决定。")
                        .font(.footnote)
                        .foregroundStyle(Theme.subtext)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 16)
            } else {
                ForEach(store.activeCooldownItems) { item in
                    CooldownActiveCard(item: item)
                }
            }

            if !store.resolvedCooldownItems.isEmpty {
                Text("已经决定的")
                    .font(.caption)
                    .foregroundStyle(Theme.subtext)
                    .padding(.top, 4)
                ForEach(store.resolvedCooldownItems) { item in
                    CooldownResolvedRow(item: item)
                }
            }
        }
        .card()
    }
}

// MARK: - Active item card (live countdown)

struct CooldownActiveCard: View {
    @EnvironmentObject private var store: Store
    let item: CooldownItem

    private var goalName: String {
        if let gid = item.goalId, let g = store.goal(gid) {
            return g.name
        }
        return store.currentGoal?.name ?? "当前目标"
    }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let end = ISODate.parse(item.expiresAt) ?? Date.distantFuture
            let expired = context.date >= end
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(item.title)
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(Theme.text)
                        .lineLimit(1)
                    Spacer(minLength: 6)
                    Text(Money.s(item.amount))
                        .font(.headline.weight(.heavy))
                        .monospacedDigit()
                        .foregroundStyle(Theme.text)
                }
                Text("\(ISODate.display(item.createdAt)) 放入 · 冷静 \(item.hours) 小时 · 转存到「\(goalName)」")
                    .font(.caption2)
                    .foregroundStyle(Theme.subtext)
                    .lineLimit(2)
                Text(countdownText(now: context.date, end: end, expired: expired))
                    .font(.subheadline.weight(.bold))
                    .monospacedDigit()
                    .foregroundStyle(expired ? Theme.gold : Theme.mint)
                HStack(spacing: 7) {
                    Button {
                        store.saveCooldown(item.id)
                    } label: {
                        Text("忍住了，转存")
                            .font(.footnote.weight(.bold))
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(Theme.mint, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                            .foregroundStyle(Color.black)
                    }
                    .buttonStyle(.plain)
                    Button {
                        store.buyCooldown(item.id)
                    } label: {
                        Text("还是买了")
                            .font(.footnote.weight(.semibold))
                            .lineLimit(1)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 11, style: .continuous)
                                    .stroke(Theme.stroke, lineWidth: 1)
                            )
                            .foregroundStyle(Theme.text)
                    }
                    .buttonStyle(.plain)
                    Button {
                        store.deleteCooldown(item.id)
                    } label: {
                        Image(systemName: "xmark")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(Theme.subtext)
                            .frame(width: 34, height: 34)
                            .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 11, style: .continuous)
                                    .stroke(Theme.stroke, lineWidth: 1)
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(12)
            .background(Color.black.opacity(0.16), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(expired ? Theme.gold.opacity(0.4) : Theme.stroke, lineWidth: 1)
            )
        }
    }

    private func countdownText(now: Date, end: Date, expired: Bool) -> String {
        if expired { return "已到期 · 可以决定了" }
        let total = max(1, Int(ceil(end.timeIntervalSince(now))))
        let h = total / 3600
        let m = (total % 3600) / 60
        let s = total % 60
        return String(format: "还剩 %02d:%02d:%02d", h, m, s)
    }
}

// MARK: - Resolved row

struct CooldownResolvedRow: View {
    @EnvironmentObject private var store: Store
    let item: CooldownItem

    private var isSaved: Bool { item.status == "saved" }

    private var goalName: String {
        if let gid = item.goalId, let g = store.goal(gid) {
            return g.name
        }
        return store.currentGoal?.name ?? "目标"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(item.title)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Theme.text)
                    .lineLimit(1)
                Text(isSaved ? "忍住了 · 已转存" : "还是买了")
                    .font(.caption2.weight(.bold))
                    .lineLimit(1)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background((isSaved ? Theme.mint : Theme.out).opacity(0.16), in: Capsule())
                    .foregroundStyle(isSaved ? Theme.mint : Theme.out)
                Spacer(minLength: 4)
                Text(Money.s(item.amount))
                    .font(.footnote.weight(.bold))
                    .monospacedDigit()
                    .foregroundStyle(isSaved ? Theme.mint : Theme.out)
            }
            HStack {
                Text((isSaved ? "已转存到「\(goalName)」 · " : "") + ISODate.display(item.resolvedAt ?? item.createdAt))
                    .font(.caption2)
                    .foregroundStyle(Theme.subtext)
                    .lineLimit(2)
                Spacer(minLength: 4)
                Button("删除") {
                    store.deleteCooldown(item.id)
                }
                .font(.caption2.weight(.medium))
                .foregroundStyle(Theme.subtext)
                .buttonStyle(.plain)
            }
        }
        .padding(11)
        .background(Color.white.opacity(0.035), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .opacity(0.85)
    }
}

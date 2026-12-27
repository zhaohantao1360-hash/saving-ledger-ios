import SwiftUI

struct ContentView: View {
    @StateObject private var store = Store()

    var body: some View {
        TabView {
            HomeView()
                .environmentObject(store)
                .tabItem { Label("存钱", systemImage: "banknote.fill") }
            TipsView()
                .tabItem { Label("方法", systemImage: "lightbulb.fill") }
        }
        .tint(Color(red: 0.25, green: 0.88, blue: 0.58))
        .preferredColorScheme(.dark)
    }
}

struct HomeView: View {
    @EnvironmentObject private var store: Store
    @State private var amountText: String = ""
    @State private var noteText: String = ""
    @State private var showEditor: Bool = false

    private var target: Double { store.state.target }

    private var progress: Double {
        target > 0 ? min(1, max(0, store.saved / target)) : 0
    }

    private var daysLeft: Int {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        let end = cal.startOfDay(for: store.state.deadline)
        return cal.dateComponents([.day], from: today, to: end).day ?? 0
    }

    private var metaText: String {
        let remaining = max(0, target - store.saved)
        if target <= 0 {
            return "先点「改目标」设一个目标金额吧"
        }
        if remaining <= 0 {
            return "目标达成啦，考虑加个新目标？"
        }
        if daysLeft > 0 {
            let perDay = remaining / Double(daysLeft)
            return "还剩 \(daysLeft) 天 · 还差 \(Money.s(remaining)) · 平均每天存 \(Money.s(perDay))"
        }
        return "已过目标日期，还差 \(Money.s(remaining))，可以把日期往后调一调"
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    goalCard
                    addCard
                    recordsCard
                }
                .padding(16)
            }
            .background(BackgroundView())
            .navigationTitle("存钱小账本")
            .sheet(isPresented: $showEditor) {
                GoalEditorView().environmentObject(store)
            }
        }
    }

    private var goalCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(store.state.goalName)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Spacer()
                Button("改目标") { showEditor = true }
                    .font(.subheadline)
            }
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(Money.s(store.saved))
                    .font(.system(size: 34, weight: .heavy, design: .rounded))
                Text("/ \(Money.s(target))")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.12))
                    Capsule()
                        .fill(LinearGradient(
                            colors: [Color(red: 0.18, green: 0.84, blue: 0.55),
                                     Color(red: 0.55, green: 0.96, blue: 0.78)],
                            startPoint: .leading,
                            endPoint: .trailing))
                        .frame(width: max(0, geo.size.width * progress))
                }
            }
            .frame(height: 12)
            Text(metaText)
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .card()
    }

    private var addCard: some View {
        VStack(spacing: 10) {
            HStack(spacing: 8) {
                ForEach([10.0, 50.0, 100.0, 500.0], id: \.self) { value in
                    Button {
                        amountText = String(Int(value))
                    } label: {
                        Text("¥\(Int(value))")
                            .font(.subheadline)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(Color.white.opacity(0.08))
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
            HStack(spacing: 8) {
                TextField("金额", text: $amountText)
                    .keyboardType(.decimalPad)
                    .padding(12)
                    .background(Color.black.opacity(0.25))
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                Button("存下来") { submit() }
                    .font(.headline)
                    .padding(.vertical, 12)
                    .padding(.horizontal, 18)
                    .background(Color(red: 0.3, green: 0.9, blue: 0.6))
                    .foregroundStyle(Color.black)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            TextField("备注（可不填，如：少喝一杯奶茶）", text: $noteText)
                .padding(12)
                .background(Color.black.opacity(0.25))
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .card()
    }

    private var recordsCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("最近存入")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            if store.state.records.isEmpty {
                Text("还没有记录，点上面的按钮存第一笔吧。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(Array(store.state.records.reversed())) { rec in
                    HStack(spacing: 10) {
                        Text("+" + Money.s(rec.amount))
                            .font(.headline)
                            .foregroundStyle(Color(red: 0.55, green: 0.96, blue: 0.78))
                        if !rec.note.isEmpty {
                            Text(rec.note)
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                        Spacer()
                        Text(Self.dateString(rec.date))
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        Button {
                            store.delete(rec)
                        } label: {
                            Image(systemName: "xmark.circle")
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.vertical, 4)
                }
            }
        }
        .card()
    }

    private func submit() {
        guard let v = Double(amountText), v > 0 else { return }
        store.add(amount: v, note: noteText.trimmingCharacters(in: .whitespacesAndNewlines))
        amountText = ""
        noteText = ""
    }

    private static let dateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    private static func dateString(_ d: Date) -> String {
        dateFormatter.string(from: d)
    }
}

struct GoalEditorView: View {
    @EnvironmentObject private var store: Store
    @Environment(\.dismiss) private var dismiss

    @State private var name: String = ""
    @State private var targetText: String = ""
    @State private var deadline: Date = Date()
    @State private var initialText: String = "0"
    @State private var loaded: Bool = false

    var body: some View {
        NavigationStack {
            Form {
                Section("目标") {
                    TextField("目标名字", text: $name)
                    TextField("目标金额（元）", text: $targetText)
                        .keyboardType(.decimalPad)
                    DatePicker("目标日期", selection: $deadline, displayedComponents: .date)
                    TextField("已经存了多少（元）", text: $initialText)
                        .keyboardType(.decimalPad)
                }
            }
            .navigationTitle("改目标")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") { save() }
                }
            }
            .onAppear {
                if !loaded {
                    loaded = true
                    name = store.state.goalName
                    targetText = Money.plain(store.state.target)
                    deadline = store.state.deadline
                    initialText = Money.plain(store.state.initial)
                }
            }
        }
    }

    private func save() {
        guard let t = Double(targetText), t > 0 else { return }
        var s = store.state
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        s.goalName = trimmed.isEmpty ? "我的存钱目标" : trimmed
        s.target = t
        s.deadline = deadline
        s.initial = max(0, Double(initialText) ?? 0)
        store.state = s
        dismiss()
    }
}

struct MethodItem: Identifiable {
    let id = UUID()
    let title: String
    let text: String
}

struct TipsView: View {
    private let methods: [MethodItem] = [
        MethodItem(title: "先存后花", text: "工资一到账，先转 10% 到存钱账户，剩下的再拿来花。先付给自己。"),
        MethodItem(title: "52 周存钱法", text: "第 1 周存 ¥10，第 2 周 ¥20……每周多存 ¥10。最后一周 ¥520，一年一共 ¥13,780。"),
        MethodItem(title: "365 天存钱法", text: "每天从 ¥1 到 ¥365 里挑一个数存下，一年最多 ¥66,795。手头紧的日子就挑小数字。"),
        MethodItem(title: "50 / 30 / 20", text: "收入里 50% 给必需，30% 给想要，20% 存起来。"),
        MethodItem(title: "24 小时冷静期", text: "想买超过 ¥300 的东西，先放购物车等一天，还想要再买。"),
        MethodItem(title: "零头存起来", text: "每笔消费凑个整，把零头存进去：花了 ¥27，就存 ¥3。")
    ]

    private let dailyTips: [String] = [
        "每天一杯奶茶 ¥20，一年就是 ¥7,300——够一趟旅行了。",
        "存钱不是省下剩下的，而是先存再花。",
        "每次想买什么，先问自己：这东西一周后我还会想要吗？",
        "工资到账那天，就是存钱最好的日子。",
        "把小钱存起来，时间会替你变多。",
        "目标写下来，比只在心里想，实现的机会大得多。",
        "一天存 ¥30，一个月就是 ¥900。"
    ]

    private var dailyTip: String {
        let day = Int(Date().timeIntervalSince1970 / 86400)
        return dailyTips[day % dailyTips.count]
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {
                    ForEach(methods) { m in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(m.title).font(.headline)
                            Text(m.text).font(.footnote).foregroundStyle(.secondary)
                        }
                        .card()
                    }
                    Text("今日一句：" + dailyTip)
                        .font(.footnote)
                        .padding(14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.yellow.opacity(0.15))
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                .padding(16)
            }
            .background(BackgroundView())
            .navigationTitle("方法")
        }
    }
}

struct BackgroundView: View {
    var body: some View {
        LinearGradient(
            colors: [Color(red: 0.05, green: 0.14, blue: 0.11),
                     Color(red: 0.07, green: 0.22, blue: 0.16)],
            startPoint: .top,
            endPoint: .bottom
        )
        .ignoresSafeArea()
    }
}

struct CardModifier: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.white.opacity(0.07))
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .stroke(Color.white.opacity(0.10), lineWidth: 1)
            )
    }
}

extension View {
    func card() -> some View {
        modifier(CardModifier())
    }
}

import SwiftUI

enum AppTab: String, CaseIterable, Identifiable {
    case home, stats, challenge, settings

    var id: String { rawValue }

    var title: String {
        switch self {
        case .home: return "总览"
        case .stats: return "统计"
        case .challenge: return "挑战"
        case .settings: return "我的"
        }
    }

    var icon: String {
        switch self {
        case .home: return "house.fill"
        case .stats: return "chart.bar.fill"
        case .challenge: return "flag.checkered"
        case .settings: return "person.crop.circle.fill"
        }
    }
}

enum ChallengeSection: String, CaseIterable, Identifiable {
    case challenge, plans, cooldown

    var id: String { rawValue }

    var shortTitle: String {
        switch self {
        case .challenge: return "挑战"
        case .plans: return "定投计划"
        case .cooldown: return "冷静池"
        }
    }
}

final class AppRouter: ObservableObject {
    @Published var tab: AppTab = .home
    @Published var challengeSection: ChallengeSection = .challenge
    @Published var statsSection: String = "save"
    /// v2.3.2：小组件深链 / 快捷入口自增，记一笔卡监听后自动聚焦金额框
    @Published var recordFocusTick: Int = 0
    /// 已处理过的聚焦 tick 存在 router 里跨重挂载保留，
    /// 否则 iOS 16–25 / iPad 切页重挂载后每次回总览都会再弹键盘
    var lastHandledFocusTick: Int = 0
}

struct ContentView: View {
    @StateObject private var store = Store()
    @StateObject private var router = AppRouter()
    @AppStorage("saving-ledger-theme") private var themeSetting = "system"
    @Environment(\.horizontalSizeClass) private var hSize
    @Environment(\.scenePhase) private var scenePhase

    private var isRegular: Bool { hSize == .regular }

    var body: some View {
        ZStack {
            if isRegular {
                RegularRootView(tab: $router.tab)
            } else {
                CompactRootView(tab: $router.tab)
            }
            VStack {
                Spacer()
                ToastHost()
            }
            CelebrationHost()
        }
        .environmentObject(store)
        .environmentObject(router)
        .tint(Theme.mint)
        .appTheme()
        .onAppear {
            store.endExpiredPauses()
            store.syncWidgetSnapshot()
        }
        .alert("数据读不出来", isPresented: $store.corruptDataDetected) {
            Button("知道了", role: .cancel) {}
        } message: {
            Text("本机账本数据已损坏或格式不对，原文已在本机保留副本、没有被覆盖。先不要记新账：到「我的 → 数据」导出损坏数据副本留底，再导入一份之前的 JSON 备份恢复。")
        }
        .onChange(of: scenePhase) { phase in
            if phase == .active {
                store.endExpiredPauses()
                store.syncWidgetSnapshot()
            } else if phase == .background || phase == .inactive {
                // v2.3.4：进后台前立刻把去抖中的账本落盘
                // v2.3.5：blocking: true 确保挂起前同步写完；平时（去抖到点）走后台队列
                store.flushPendingSync(blocking: true)
            }
        }
        .onChange(of: themeSetting) { _ in
            store.syncWidgetSnapshot()
        }
        .onOpenURL { url in
            handleDeepLink(url)
        }
        .sheet(item: $store.completingGoal) { target in
            CompleteExitsSheet(goalId: target.id)
                .environmentObject(store)
        }
        .sheet(item: $store.presentAdjust) { req in
            AdjustPlanSheet(goalId: req.goalId, initialMode: req.mode)
                .environmentObject(store)
        }
        .sheet(item: $store.newGoalCarry) { req in
            GoalEditorView(goal: nil, carryInitial: req.carry, carrySourceGoalId: req.sourceGoalId)
                .environmentObject(store)
        }
    }

    // MARK: - v2.3.2 Deep links (widget / shortcut)
    // savingledger://home
    // savingledger://add?mode=save | mode=out | mode=expense
    // savingledger://stats?section=save | section=expense

    private func handleDeepLink(_ url: URL) {
        guard url.scheme?.lowercased() == "savingledger" else { return }
        let host = (url.host ?? "").lowercased()
        let comps = URLComponents(url: url, resolvingAgainstBaseURL: false)
        let items = comps?.queryItems ?? []
        func query(_ name: String) -> String? {
            items.first(where: { $0.name == name })?.value?.lowercased()
        }
        switch host {
        case "add":
            // 先关掉盖在上面的 sheet，否则草稿在 sheet 背后被清、落不到记账卡
            store.completingGoal = nil
            store.presentAdjust = nil
            store.newGoalCarry = nil
            router.tab = .home
            // 深链是「新记一笔」：草稿日期回到今天、清掉上次没提交的金额/备注，
            // 避免跨天常驻或补记旧日期后从小组件进来记错日期/金额拼接
            store.draft.date = Date()
            store.draft.amount = ""
            store.draft.note = ""
            store.expenseDraft.date = Date()
            store.expenseDraft.amount = ""
            store.expenseDraft.note = ""
            switch query("mode") ?? "save" {
            case "expense", "spend":
                store.setRecordMode("expense")
            case "out", "withdraw":
                store.setRecordMode("out")
            default:
                store.setRecordMode("in")
            }
            router.recordFocusTick += 1
        case "stats":
            router.tab = .stats
            let section = query("section") ?? query("tab") ?? "save"
            router.statsSection = section == "expense" ? "expense" : "save"
        default:
            router.tab = .home
        }
    }
}

// MARK: - iPhone: bottom tab bar

/// v2.4.0：iPhone 根视图。
/// - iOS 26+：系统原生 `TabView(selection:)` + `Tab(...)`，由系统渲染真正的 GPU 原生悬浮液态玻璃胶囊 TabBar
///   （光学折射、水滴滑块、物理回弹、120fps 零卡顿），不再隐藏 tabBar，也不再自绘 FloatingTabBar。
/// - iOS 16–25：保留 v2.3.5 的按需单页挂载 ZStack + 悬浮 FloatingTabBar 回退。
struct CompactRootView: View {
    @Binding var tab: AppTab

    var body: some View {
        if #available(iOS 26.0, *) {
            LiquidGlassTabRoot(tab: $tab)
        } else {
            LegacyCompactRootView(tab: $tab)
        }
    }
}

/// v2.4.0：iOS 26+ 原生 Liquid Glass TabView。
/// 不调用 `.toolbar(.hidden, for: .tabBar)`，系统会自动把 4 个 Tab 渲染成悬浮液态玻璃胶囊条。
@available(iOS 26.0, *)
struct LiquidGlassTabRoot: View {
    @Binding var tab: AppTab

    var body: some View {
        TabView(selection: $tab) {
            Tab(value: AppTab.home) {
                HomeTabRoot()
            } label: {
                Label(AppTab.home.title, systemImage: AppTab.home.icon)
            }
            Tab(value: AppTab.stats) {
                StatsTabRoot()
            } label: {
                Label(AppTab.stats.title, systemImage: AppTab.stats.icon)
            }
            Tab(value: AppTab.challenge) {
                ChallengeTabRoot()
            } label: {
                Label(AppTab.challenge.title, systemImage: AppTab.challenge.icon)
            }
            Tab(value: AppTab.settings) {
                SettingsTabRoot()
            } label: {
                Label(AppTab.settings.title, systemImage: AppTab.settings.icon)
            }
        }
        .tint(Theme.mint)
    }
}

// v2.4.6：4 个 Tab 内容改由无状态壳视图承载。
// 以前直接把 NavigationStack { XxxView() } 写在 Tab 内容闭包里，每次点底栏切换选中项、
// TabView 重新求值内容闭包时，4 个 NavigationStack 都可能被重新构建；
// 换成无属性壳后，选中项之外的分支结构完全相同，SwiftUI 可以直接跳过，不再带着
// 挑战页 365 格 / 我的页 8 张卡一起重算，切页更跟手。
private struct HomeTabRoot: View {
    var body: some View {
        NavigationStack {
            HomeView()
                .toolbarBackground(.hidden, for: .navigationBar)
        }
    }
}

private struct StatsTabRoot: View {
    var body: some View {
        NavigationStack {
            StatsView()
        }
    }
}

private struct ChallengeTabRoot: View {
    var body: some View {
        NavigationStack {
            ChallengeView()
        }
    }
}

private struct SettingsTabRoot: View {
    var body: some View {
        NavigationStack {
            SettingsView()
        }
    }
}

/// v2.3.5：不再用 TabView 把 4 个页面常驻挂载。
/// iOS 16–25 回退分支：ZStack 里只按需挂载当前 Tab 那一页，底部悬浮栏用 safeAreaInset 固定在下方。
struct LegacyCompactRootView: View {
    @Binding var tab: AppTab

    var body: some View {
        ZStack {
            switch tab {
            case .home:
                NavigationStack {
                    HomeView()
                        .toolbarBackground(.hidden, for: .navigationBar)
                }
            case .stats:
                NavigationStack {
                    StatsView()
                }
            case .challenge:
                NavigationStack {
                    ChallengeView()
                }
            case .settings:
                NavigationStack {
                    SettingsView()
                }
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            FloatingTabBar(tab: $tab)
                .padding(.horizontal, 12)
                .padding(.top, 4)
                .padding(.bottom, 6)
        }
    }
}

// MARK: - v2.3.4 / v2.4.0 Floating capsule tab bar (iPhone, iOS 16–25 fallback)
// v2.4.0：iOS 26+ 已改用系统原生 Liquid Glass TabView，这个自绘底栏只服务 iOS 16–25。
// 去掉 matchedGeometryEffect 滑块身份证，改用轻量条件胶囊高亮，点击零延迟切换。

struct FloatingTabBar: View {
    @Binding var tab: AppTab

    private func tint(_ t: AppTab) -> Color {
        switch t {
        case .home: return Theme.mint
        case .stats: return Theme.sky
        case .challenge: return Theme.gold
        case .settings: return Theme.violet
        }
    }

    var body: some View {
        HStack(spacing: 2) {
            ForEach(AppTab.allCases) { t in
                let on = tab == t
                let c = tint(t)
                Button {
                    guard tab != t else { return }
                    Haptics.selection()
                    tab = t
                } label: {
                    VStack(spacing: 3) {
                        Image(systemName: t.icon)
                            .font(.system(size: 18, weight: .semibold))
                        Text(t.title)
                            .font(.system(size: 10.5, weight: on ? .bold : .medium))
                    }
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .foregroundStyle(on ? c : Theme.subtext)
                    .background(
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: on ? [c.opacity(0.26), c.opacity(0.12)] : [Color.clear, Color.clear],
                                    startPoint: .topLeading, endPoint: .bottomTrailing
                                )
                            )
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .stroke(c.opacity(on ? 0.35 : 0), lineWidth: 1)
                    )
                    .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(t.title)
                .accessibilityAddTraits(on ? AccessibilityTraits.isSelected : AccessibilityTraits())
            }
        }
        .padding(6)
        .background(
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Theme.tabBarTop.opacity(0.97), Theme.tabBarBottom.opacity(0.96)],
                        startPoint: .top, endPoint: .bottom
                    )
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .strokeBorder(
                    LinearGradient(colors: [Color.white.opacity(0.40), Theme.cardStroke],
                                   startPoint: .topLeading, endPoint: .bottomTrailing),
                    lineWidth: 1
                )
        )
        .shadow(color: Theme.shadowColor, radius: 8, x: 0, y: 3)
    }
}

// MARK: - iPad: sidebar + detail

struct RegularRootView: View {
    @Binding var tab: AppTab

    var body: some View {
        ZStack {
            BackgroundView()
            HStack(spacing: 0) {
                SidebarView(tab: $tab)
                    .frame(width: 252)
                Rectangle()
                    .fill(Theme.stroke)
                    .frame(width: 1)
                NavigationStack {
                    detailView
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }

    @ViewBuilder
    private var detailView: some View {
        switch tab {
        case .home: HomeView()
        case .stats: StatsView()
        case .challenge: ChallengeView()
        case .settings: SettingsView()
        }
    }
}

struct SidebarView: View {
    @EnvironmentObject private var store: Store
    @Binding var tab: AppTab

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 3) {
                Text("存钱小账本")
                    .font(.title2.weight(.heavy))
                    .foregroundStyle(Theme.text)
                Text(store.appVersionText + " · iPhone + iPad 通用")
                    .font(.caption)
                    .foregroundStyle(Theme.subtext)
            }

            VStack(alignment: .leading, spacing: 4) {
                Text("全部目标加起来")
                    .font(.caption)
                    .foregroundStyle(Theme.subtext)
                Text(Money.s(store.totalActiveSaved))
                    .font(.system(size: 28, weight: .heavy, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(Theme.mint)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                HStack(spacing: 6) {
                    Text("本月 " + Money.signed(store.monthNetNow))
                        .font(.caption.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(store.monthNetNow < 0 ? Theme.out : Theme.mint.opacity(0.9))
                    if store.streakDays > 0 {
                        Text("🔥 \(store.streakDays) 天")
                            .font(.caption)
                            .foregroundStyle(Theme.gold)
                    }
                }
            }
            .card(padding: 14)

            VStack(spacing: 4) {
                ForEach(AppTab.allCases) { t in
                    Button {
                        tab = t
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: t.icon)
                                .font(.subheadline)
                                .frame(width: 22)
                            Text(t.title)
                                .font(.subheadline.weight(.medium))
                            Spacer()
                        }
                        .padding(.horizontal, 12)
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .background(tab == t ? Theme.mint.opacity(0.16) : Color.clear, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .stroke(tab == t ? Theme.mint.opacity(0.45) : Color.clear, lineWidth: 1)
                        )
                        .foregroundStyle(tab == t ? Theme.mint : Theme.text.opacity(0.85))
                        .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .buttonStyle(PressButtonStyle(scale: 0.97))
                }
            }

            Spacer()

            Text("数据只存在这台设备 · 换设备前请先导出 JSON 备份")
                .font(.caption2)
                .foregroundStyle(Theme.subtext)
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

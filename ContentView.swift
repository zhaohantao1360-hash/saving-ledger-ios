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
}

struct ContentView: View {
    @StateObject private var store = Store()
    @StateObject private var router = AppRouter()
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
        .onAppear { store.endExpiredPauses() }
        .onChange(of: scenePhase) { phase in
            if phase == .active { store.endExpiredPauses() }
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
            GoalEditorView(goal: nil, carryInitial: req.carry)
                .environmentObject(store)
        }
    }
}

// MARK: - iPhone: bottom tab bar

struct CompactRootView: View {
    @Binding var tab: AppTab

    var body: some View {
        TabView(selection: $tab) {
            NavigationStack { HomeView() }
                .tabItem { Label(AppTab.home.title, systemImage: AppTab.home.icon) }
                .tag(AppTab.home)
            NavigationStack { StatsView() }
                .tabItem { Label(AppTab.stats.title, systemImage: AppTab.stats.icon) }
                .tag(AppTab.stats)
            NavigationStack { ChallengeView() }
                .tabItem { Label(AppTab.challenge.title, systemImage: AppTab.challenge.icon) }
                .tag(AppTab.challenge)
            NavigationStack { SettingsView() }
                .tabItem { Label(AppTab.settings.title, systemImage: AppTab.settings.icon) }
                .tag(AppTab.settings)
        }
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
                Text("v2.3.1 · iPhone + iPad 通用")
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
                        .padding(.vertical, 10)
                        .background(tab == t ? Theme.mint.opacity(0.16) : Color.clear, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .stroke(tab == t ? Theme.mint.opacity(0.45) : Color.clear, lineWidth: 1)
                        )
                        .foregroundStyle(tab == t ? Theme.mint : Theme.text.opacity(0.85))
                    }
                    .buttonStyle(.plain)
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

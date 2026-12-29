import Foundation

// MARK: - v2.3.2 Widget snapshot (shared by the app and the WidgetKit extension)

/// 轻量 JSON 快照：主 App 每次数据 / 外观变化时写入 App Group 容器，桌面小组件读取渲染。
/// 这个文件同时被 SavingLedger 主 App 和 SavingLedgerWidget 扩展两个 target 编译，
/// 只依赖 Foundation，不引用 App 里的其他类型。
struct WidgetSnapshot: Codable, Equatable {
    struct GoalInfo: Codable, Equatable {
        var name: String
        var emoji: String
        var accent: String        // mint | sky | amber | violet | coral
        var saved: Double
        var target: Double
        var percent: Double       // 0...1（已夹紧）
        var statusText: String    // 节奏刚好 / 轻松休息中 …
        var statusKind: String    // ok | rest | soft
    }

    var goal: GoalInfo?
    var totalSaved: Double
    var activeGoalCount: Int
    var monthSpent: Double
    var monthBudget: Double?
    var streakDays: Int
    var themeMode: String         // system | light | dark
    var updatedAt: Double         // 秒级 Unix 时间戳
    var hasAnyGoal: Bool
}

extension WidgetSnapshot {
    /// 占位 / 预览用的示例数据（也是 App Group 读不到数据时小组件背后的淡色占位图）。
    static let sample = WidgetSnapshot(
        goal: GoalInfo(name: "旅行基金", emoji: "✈️", accent: "sky", saved: 4200, target: 10000, percent: 0.42, statusText: "节奏刚好", statusKind: "ok"),
        totalSaved: 4200,
        activeGoalCount: 1,
        monthSpent: 186.5,
        monthBudget: 3000,
        streakDays: 5,
        themeMode: "system",
        updatedAt: 0,
        hasAnyGoal: true
    )

    static let empty = WidgetSnapshot(
        goal: nil,
        totalSaved: 0,
        activeGoalCount: 0,
        monthSpent: 0,
        monthBudget: nil,
        streakDays: 0,
        themeMode: "system",
        updatedAt: 0,
        hasAnyGoal: false
    )
}

/// App Group 容器读写。容器 / UserDefaults(suiteName:) 为 nil 时安静地失败，绝不崩溃。
enum WidgetSharedStore {
    static let appGroupID = "group.com.zhaohantao.savingledger"
    static let snapshotKey = "widget-snapshot"
    static let snapshotFileName = "widget-snapshot.json"

    static func containerURL() -> URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroupID)
    }

    static func snapshotURL() -> URL? {
        containerURL()?.appendingPathComponent(snapshotFileName)
    }

    /// 文件与 UserDefaults 双写双读，取 updatedAt 更新的一份：
    /// 某次文件写失败时，旧文件不能长期盖住 UserDefaults 里的新快照。
    static func load() -> WidgetSnapshot? {
        var candidates: [WidgetSnapshot] = []
        if let url = snapshotURL(), let data = try? Data(contentsOf: url),
           let snap = try? JSONDecoder().decode(WidgetSnapshot.self, from: data) {
            candidates.append(snap)
        }
        if let defaults = UserDefaults(suiteName: appGroupID),
           let data = defaults.data(forKey: snapshotKey),
           let snap = try? JSONDecoder().decode(WidgetSnapshot.self, from: data) {
            candidates.append(snap)
        }
        // 时钟拨快时写的未来时间戳不能长期盖住新快照，比较时钳到现在附近
        let cap = Date().timeIntervalSince1970 + 300
        return candidates.max(by: { min($0.updatedAt, cap) < min($1.updatedAt, cap) })
    }

    /// 同时写容器文件和 UserDefaults，任何一边可用就行；两边都不可用时返回 false。
    @discardableResult
    static func save(_ snapshot: WidgetSnapshot) -> Bool {
        guard let data = try? JSONEncoder().encode(snapshot) else { return false }
        var wrote = false
        if let url = snapshotURL() {
            do {
                try data.write(to: url, options: .atomic)
                wrote = true
            } catch {}
        }
        if let defaults = UserDefaults(suiteName: appGroupID) {
            defaults.set(data, forKey: snapshotKey)
            wrote = true
        }
        return wrote
    }
}

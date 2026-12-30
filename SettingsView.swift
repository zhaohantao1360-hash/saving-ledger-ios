import SwiftUI
import UniformTypeIdentifiers

struct TextFileDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json, .commaSeparatedText, .plainText] }

    var data: Data

    init(data: Data) {
        self.data = data
    }

    init(configuration: ReadConfiguration) throws {
        data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

enum ClearStep {
    case first
    case second
}

struct SettingsView: View {
    @EnvironmentObject private var store: Store
    @Environment(\.horizontalSizeClass) private var hSize
    @AppStorage("saving-ledger-theme") private var themeSetting = "system"

    // v2.4.6：nil = 还没改动过，直接展示 store 里的快捷金额；不再在 onAppear 回写 @State
    // 触发切入「我的」首帧的二次整页重绘（8 张卡一起重排导致卡顿）
    @State private var quickDraft: [String]? = nil
    @FocusState private var focusIdx: Int?
    @State private var showAboutHistory = false

    @State private var showNewGoal = false
    @State private var showWeekly = false
    @State private var showBudgetEditor = false
    @State private var editGoal: Goal?
    @State private var deleteTarget: Goal?
    @State private var showDeleteAlert = false

    @State private var clearStep: ClearStep?
    @State private var pendingRestoreKey: String?
    @State private var pendingRestoreTitle = ""

    @State private var showExporter = false
    @State private var showImporter = false
    @State private var exportDoc: TextFileDocument?
    @State private var exportName = "saving-ledger-backup"
    @State private var exportType: UTType = .json
    @State private var exportToastText = "备份已导出"

    private var isRegular: Bool { hSize == .regular }

    private var quickTexts: [String] {
        quickDraft ?? store.state.settings.quick.map { Money.plain($0) }
    }

    private var sortedGoals: [Goal] {
        store.state.goals.sorted { a, b in
            let aa = a.archived ? 1 : 0
            let bb = b.archived ? 1 : 0
            if aa != bb { return aa < bb }
            return a.createdAt < b.createdAt
        }
    }

    var body: some View {
        ScrollView {
            Group {
                if isRegular {
                    HStack(alignment: .top, spacing: 18) {
                        VStack(spacing: 14) {
                            themeCard
                            weeklyReviewCard
                            quickCard
                            goalCard
                            budgetCard
                        }
                        .frame(maxWidth: .infinity, alignment: .top)
                        VStack(spacing: 14) {
                            backupCard
                            dataCard
                            aboutCard
                        }
                        .frame(maxWidth: .infinity, alignment: .top)
                    }
                } else {
                    VStack(spacing: 14) {
                        themeCard
                        weeklyReviewCard
                        quickCard
                        goalCard
                        budgetCard
                        backupCard
                        dataCard
                        aboutCard
                    }
                }
            }
            .frame(maxWidth: 1120)
            .frame(maxWidth: .infinity)
            .padding(16)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(BackgroundView())
        .navigationTitle("我的")
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("完成") { focusIdx = nil }
            }
        }
        .sheet(item: $store.pendingImport) { pending in
            ImportConfirmView(pending: pending)
        }
    }

    // MARK: Appearance (v2.3.1)

    private var themeMode: AppThemeMode {
        AppThemeMode(rawValue: themeSetting) ?? .system
    }

    private func cycleTheme() {
        let modes = AppThemeMode.allCases
        let idx = modes.firstIndex(of: themeMode) ?? 0
        themeSetting = modes[(idx + 1) % modes.count].rawValue
    }

    private var themeCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("外观")
                    .font(.headline)
                    .foregroundStyle(Theme.text)
                Spacer()
                Button {
                    cycleTheme()
                } label: {
                    Label(themeMode.label, systemImage: themeMode.icon)
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 12)
                        .frame(minHeight: 44)
                        .foregroundStyle(Theme.mint)
                        .ledgerGlassChip(tint: Theme.mint, shape: .capsule)
                        .contentShape(Capsule())
                }
                .buttonStyle(GlassChipButtonStyle(scale: 0.96))
                .accessibilityLabel("切换外观，当前" + themeMode.label)
                .accessibilityHint("点按循环切换跟随系统、白天、夜间")
            }
            Text("跟随系统会使用 iPhone / iPad 的白天或夜间设置，也可以在这里固定为白天或夜间。")
                .font(.footnote)
                .foregroundStyle(Theme.subtext)
                .fixedSize(horizontal: false, vertical: true)
            Picker("外观模式", selection: $themeSetting) {
                ForEach(AppThemeMode.allCases) { mode in
                    Text(mode.label).tag(mode.rawValue)
                }
            }
            .pickerStyle(.segmented)
            .accessibilityLabel("外观模式")
        }
        .card()
    }

    // MARK: Quick presets

    private func saveQuick() {
        focusIdx = nil
        let vals = quickTexts.compactMap { Double($0.trimmingCharacters(in: .whitespaces)) }
            .filter { $0.isFinite && $0 > 0 }
        store.saveQuickAmounts(vals)
        if !vals.isEmpty {
            // 保存成功（store 会夹到 6 个并规整小数），丢弃草稿直接跟随 store 的值
            quickDraft = nil
        }
    }

    private func removeQuick(at index: Int) {
        var arr = quickTexts
        guard arr.indices.contains(index), arr.count > 1 else { return }
        arr.remove(at: index)
        quickDraft = arr
    }

    private var quickCard: some View {
        let texts = quickTexts
        return VStack(alignment: .leading, spacing: 12) {
            Text("快捷金额")
                .font(.headline)
                .foregroundStyle(Theme.text)
            Text("总览页的快捷按钮，换成你最常用的数（最多 6 个）。")
                .font(.footnote)
                .foregroundStyle(Theme.subtext)

            ForEach(texts.indices, id: \.self) { i in
                HStack(spacing: 8) {
                    Text("\(i + 1)")
                        .font(.caption)
                        .foregroundStyle(Theme.subtext)
                        .frame(width: 16)
                    Text("¥").foregroundStyle(Theme.subtext)
                    TextField("金额", text: quickBinding(i, texts: texts))
                        .keyboardType(.decimalPad)
                        .focused($focusIdx, equals: i)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        .background(Theme.inputFill, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .foregroundStyle(Theme.text)
                    if texts.count > 1 {
                        Button {
                            removeQuick(at: i)
                        } label: {
                            Image(systemName: "minus.circle")
                                .foregroundStyle(Theme.subtext)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            if texts.count < 6 {
                Button {
                    var arr = texts
                    arr.append("")
                    quickDraft = arr
                } label: {
                    Text("＋ 添加一个快捷金额")
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(Theme.mint)
                }
                .buttonStyle(.plain)
            }

            Button {
                saveQuick()
            } label: {
                Text("保存快捷金额")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(Theme.controlFillStrong, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(Theme.stroke, lineWidth: 1)
                    )
                    .foregroundStyle(Theme.text)
            }
            .buttonStyle(.plain)
        }
        .card()
    }

    private func quickBinding(_ i: Int, texts: [String]) -> Binding<String> {
        Binding(
            get: { i < texts.count ? texts[i] : "" },
            set: { newValue in
                var arr = quickDraft ?? texts
                guard arr.indices.contains(i) else { return }
                arr[i] = newValue
                quickDraft = arr
            }
        )
    }

    // MARK: Goal management

    private var weeklyReviewCard: some View {
        let wr = store.state.weeklyReview
        let cur = store.currentWeekKey
        var status = "本周还没回顾"
        if wr.lastWeek == cur {
            if wr.lastAnswer == "skipped" { status = "本周已回顾（已跳过）" }
            else if wr.lastAnswer == "easy" { status = "本周已回顾 · 很轻松" }
            else if wr.lastAnswer == "hard" { status = "本周已回顾 · 有点吃力" }
            else if wr.lastAnswer == "missed" { status = "本周已回顾 · 没顾上" }
        }
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("本周回顾")
                    .font(.headline)
                    .foregroundStyle(Theme.text)
                Spacer()
                Button {
                    showWeekly = true
                } label: {
                    Text("打开本周回顾 ›")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Theme.violetText)
                }
                .buttonStyle(.plain)
            }
            Text("每周最多出现一次，可跳过。" + status + "。答完会给一个可一键生效的小建议。")
                .font(.footnote)
                .foregroundStyle(Theme.subtext)
                .fixedSize(horizontal: false, vertical: true)
        }
        .card()
        .sheet(isPresented: $showWeekly) {
            WeeklyReviewSheet()
                .environmentObject(store)
        }
    }

    private var goalCard: some View {
        // v2.4.6：目标列表只排序一次，再干净地分成进行中 / 已完成暂停两组
        let all = sortedGoals
        let rest = all.filter { $0.status != "active" || RhythmEngine.isPausedNow($0) }
        let restIds = Set(rest.map { $0.id })
        let main = all.filter { !restIds.contains($0.id) }
        let activeCount = all.filter { !$0.archived }.count
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("目标管理")
                    .font(.headline)
                    .foregroundStyle(Theme.text)
                Spacer()
                Text("\(activeCount) 个进行中")
                    .font(.caption2)
                    .foregroundStyle(Theme.subtext)
            }

            if all.isEmpty {
                Text("还没有目标，点下面新建一个。")
                    .font(.footnote)
                    .foregroundStyle(Theme.subtext)
            } else {
                ForEach(main) { g in
                    goalRowView(g)
                    if g.id != main.last?.id {
                        Rectangle().fill(Theme.stroke).frame(height: 1)
                    }
                }
                if !rest.isEmpty {
                    Text("已完成 / 暂停的目标")
                        .font(.caption)
                        .foregroundStyle(Theme.subtext)
                        .padding(.top, 4)
                    ForEach(rest) { g in
                        goalRowView(g)
                        if g.id != rest.last?.id {
                            Rectangle().fill(Theme.stroke).frame(height: 1)
                        }
                    }
                }
            }

            Button {
                showNewGoal = true
            } label: {
                Text("＋ 新建目标")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(Theme.controlFillStrong, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(Theme.stroke, lineWidth: 1)
                    )
                    .foregroundStyle(Theme.text)
            }
            .buttonStyle(.plain)
        }
        .card()
        .sheet(isPresented: $showNewGoal) {
            GoalEditorView(goal: nil)
        }
        .sheet(item: $editGoal) { g in
            GoalEditorView(goal: g)
        }
        .alert("删除目标", isPresented: $showDeleteAlert, presenting: deleteTarget) { g in
            Button("取消", role: .cancel) {}
            Button("归档") { store.archiveGoal(g.id) }
            Button("删除", role: .destructive) { store.deleteGoal(g.id) }
        } message: { g in
            Text("「\(g.name)」和它的 \(store.recordCount(forGoal: g.id)) 条记录会一起删除，无法恢复。只想收起来的话，归档更合适。")
        }
    }

    private func goalRowView(_ g: Goal) -> some View {
        GoalRowView(goal: g,
                    isCurrent: g.id == store.state.activeGoalId,
                    onEdit: { editGoal = g },
                    onArchiveToggle: {
                        if g.archived {
                            store.unarchiveGoal(g.id)
                        } else {
                            store.archiveGoal(g.id)
                        }
                    },
                    onDelete: {
                        deleteTarget = g
                        showDeleteAlert = true
                    })
    }

    // MARK: Monthly expense budget (v2.2)

    private var budgetCard: some View {
        let budget = store.state.monthlyExpenseBudget ?? 0
        // v2.4.6：复用 Store 的当月已花（周期区间已在 ExpenseAnalytics 按天缓存）
        let spent = store.monthExpenseNow
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("每月支出预算")
                    .font(.headline)
                    .foregroundStyle(Theme.text)
                Spacer()
                Button {
                    showBudgetEditor = true
                } label: {
                    Text(budget > 0 ? "修改预算 ›" : "设置预算 ›")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Theme.coral)
                }
                .buttonStyle(.plain)
            }
            Text(budgetHintText(budget))
                .font(.footnote)
                .foregroundStyle(Theme.subtext)
                .fixedSize(horizontal: false, vertical: true)
            kvRow("本月已花", Money.s(spent))
            kvRow("每月预算", budget > 0 ? Money.s(budget) : "未设置")
        }
        .card()
        .sheet(isPresented: $showBudgetEditor) {
            BudgetEditorView()
        }
    }

    private func budgetHintText(_ budget: Double) -> String {
        if budget > 0 {
            return "每月支出预算 \(Money.s(budget))，在「统计 → 花钱」里看本月进度和剩余额度。"
        }
        return "还没设置每月支出预算。设一个数，花钱统计里就能看到进度条和剩余额度；不设也不影响记账。"
    }

    // MARK: Backup & export

    private var backupCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("备份与导出")
                .font(.headline)
                .foregroundStyle(Theme.text)
            Text("数据只存在这台设备里，换手机/iPad 或删 App 前先导出一份。")
                .font(.footnote)
                .foregroundStyle(Theme.subtext)

            backupRow(title: "导出 JSON 备份",
                      subtitle: "目标、流水、挑战、定投计划、冷静池、日常支出和 v2.3 节奏设置全都在里面，和网页版 v2.3 格式互通",
                      action: exportJSON)
            backupRow(title: "导入 JSON 备份",
                      subtitle: "支持本 App、网页版 v2.3 / v2.2 / v2.1 / v2 和旧版 v1 备份；先校验，再让你确认覆盖",
                      action: { showImporter = true })
            backupRow(title: "导出 CSV 表格",
                      subtitle: "存钱流水，带 UTF-8 BOM，Excel 打开中文不乱码",
                      action: exportCSV)
            backupRow(title: "导出支出 CSV 表格",
                      subtitle: "日期、分类、属性、金额、备注",
                      action: exportExpenseCSV)
        }
        .card()
        // v2.4.6：系统文件选择 / 导出弹窗挂在备份卡自身，根视图不再叠 8 个弹窗修饰符
        .fileExporter(isPresented: $showExporter,
                      document: exportDoc,
                      contentType: exportType,
                      defaultFilename: exportName) { result in
            switch result {
            case .success:
                store.showToast(exportToastText)
            case .failure:
                store.showToast("导出没有成功")
            }
        }
        .fileImporter(isPresented: $showImporter, allowedContentTypes: [.json, .plainText]) { result in
            switch result {
            case .success(let url):
                handleImport(url)
            case .failure:
                store.showToast("没有选到文件")
            }
        }
    }

    private func backupRow(title: String, subtitle: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(Theme.text)
                    Text(subtitle)
                        .font(.caption2)
                        .foregroundStyle(Theme.subtext)
                        .multilineTextAlignment(.leading)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption)
                    .foregroundStyle(Theme.subtext)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.controlFill, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(Theme.stroke, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }

    private func exportJSON() {
        focusIdx = nil
        guard let data = store.makeExportJSON() else {
            store.showToast("导出失败，请重试")
            return
        }
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyyMMdd"
        exportDoc = TextFileDocument(data: data)
        exportType = .json
        exportName = "saving-ledger-backup-" + f.string(from: Date())
        exportToastText = "备份已导出"
        showExporter = true
    }

    private func exportCorrupt() {
        focusIdx = nil
        guard let data = UserDefaults.standard.data(forKey: Store.corruptKey) else {
            store.showToast("没有损坏数据副本")
            return
        }
        exportDoc = TextFileDocument(data: data)
        exportType = .json
        exportName = "saving-ledger-corrupt-backup"
        exportToastText = "损坏数据副本已导出"
        showExporter = true
    }

    private func exportCSV() {
        focusIdx = nil
        let csv = store.makeCSV()
        exportDoc = TextFileDocument(data: Data(csv.utf8))
        exportType = .commaSeparatedText
        exportName = "saving-ledger-" + DayDate.todayStr()
        exportToastText = "CSV 已导出"
        showExporter = true
    }

    private func exportExpenseCSV() {
        focusIdx = nil
        let csv = store.makeExpenseCSV()
        exportDoc = TextFileDocument(data: Data(csv.utf8))
        exportType = .commaSeparatedText
        exportName = "saving-ledger-expenses-" + DayDate.todayStr()
        exportToastText = "支出 CSV 已导出"
        showExporter = true
    }

    private func handleImport(_ url: URL) {
        let scoped = url.startAccessingSecurityScopedResource()
        defer {
            if scoped { url.stopAccessingSecurityScopedResource() }
        }
        guard let data = try? Data(contentsOf: url) else {
            store.showToast("文件读取失败")
            return
        }
        switch store.parseImport(data: data) {
        case .success(let st):
            store.pendingImport = PendingImport(state: st)
        case .failure(let err):
            switch err {
            case .invalidJSON:
                store.showToast("这不是有效的 JSON 文件")
            case .badFormat:
                store.showToast("备份格式不对：缺少 goals 或 records")
            case .empty:
                store.showToast("这份备份是空的")
            case .unreadable:
                store.showToast("备份内容损坏，没能导入")
            }
        }
    }

    // MARK: Data & clear

    private var clearAlertTitle: String {
        clearStep == .second ? "再确认一次" : "清除所有数据"
    }

    private var clearAlertMessage: String {
        if clearStep == .second {
            return "真的要清空吗？现在有 \(store.state.records.count) 条记录、\(store.state.goals.count) 个目标。清空前会在本机留一份快照。"
        }
        return "会删掉全部目标、流水和挑战进度，无法恢复。建议先导出一份 JSON 备份。"
    }

    private var clearAlertBinding: Binding<Bool> {
        Binding(
            get: { clearStep != nil },
            set: { presented in
                if !presented { clearStep = nil }
            }
        )
    }

    private var dataCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("数据")
                .font(.headline)
                .foregroundStyle(Theme.text)
            kvRow("版本", store.appVersionText)
            kvRow("存储位置", "本机（UserDefaults）")
            kvRow("内容", "\(store.state.records.count) 笔记录 · \(store.state.goals.count) 个目标 · \(store.state.recurringPlans.count) 个定投 · \(store.state.expenses.count) 笔支出")
            kvRow("最早记录", store.firstRecordDateText)

            if store.hasCorruptData {
                Button {
                    exportCorrupt()
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("导出损坏数据副本").font(.subheadline.weight(.medium))
                        Text("启动时读不出来的账本原文，先导出留底再导入备份恢复")
                            .font(.caption2)
                            .foregroundStyle(Theme.subtext)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
                    .background(Theme.want.opacity(0.10), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(Theme.want.opacity(0.4), lineWidth: 1)
                    )
                }
                .buttonStyle(.plain)
                .foregroundStyle(Theme.want)
                .padding(.top, 4)
            }

            if store.hasPreimportSnapshot {
                Button {
                    pendingRestoreTitle = "恢复导入前的快照"
                    pendingRestoreKey = Store.preimportKey
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("恢复导入前的快照").font(.subheadline.weight(.medium))
                        Text("上次导入前自动留的本机备份；恢复前会把当前数据写回快照位，可再点一次换回来")
                            .font(.caption2)
                            .foregroundStyle(Theme.subtext)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
                    .background(Theme.mint.opacity(0.10), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(Theme.mint.opacity(0.4), lineWidth: 1)
                    )
                }
                .buttonStyle(.plain)
                .foregroundStyle(Theme.mint)
                .padding(.top, 4)
            }

            if store.hasBeforeClearSnapshot {
                Button {
                    pendingRestoreTitle = "恢复清空前的快照"
                    pendingRestoreKey = Store.beforeClearKey
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("恢复清空前的快照").font(.subheadline.weight(.medium))
                        Text("上次清空前自动留的本机备份；恢复前会把当前数据写回快照位，可再点一次换回来")
                            .font(.caption2)
                            .foregroundStyle(Theme.subtext)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
                    .background(Theme.mint.opacity(0.10), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(Theme.mint.opacity(0.4), lineWidth: 1)
                    )
                }
                .buttonStyle(.plain)
                .foregroundStyle(Theme.mint)
                .padding(.top, 4)
            }

            Button {
                clearStep = .first
            } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text("清除所有数据").font(.subheadline.weight(.medium))
                    Text("需要连续确认两次，清空前会自动留一份本机快照")
                        .font(.caption2)
                        .foregroundStyle(Theme.subtext)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(12)
                .background(Theme.out.opacity(0.10), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(Theme.out.opacity(0.4), lineWidth: 1)
                )
            }
            .buttonStyle(.plain)
            .foregroundStyle(Theme.out)
            .padding(.top, 4)
        }
        .card()
        .alert(clearAlertTitle, isPresented: clearAlertBinding) {
            if clearStep == .second {
                Button("取消", role: .cancel) { clearStep = nil }
                Button("确认清空", role: .destructive) {
                    clearStep = nil
                    store.clearAllData()
                }
            } else {
                Button("取消", role: .cancel) { clearStep = nil }
                Button("继续", role: .destructive) { clearStep = .second }
            }
        } message: {
            Text(clearAlertMessage)
        }
        .confirmationDialog(pendingRestoreTitle,
                            isPresented: Binding(get: { pendingRestoreKey != nil },
                                                 set: { if !$0 { pendingRestoreKey = nil } }),
                            titleVisibility: .visible) {
            Button("恢复快照", role: .destructive) {
                if let key = pendingRestoreKey {
                    store.restoreSnapshot(key: key)
                }
                pendingRestoreKey = nil
            }
            Button("取消", role: .cancel) { pendingRestoreKey = nil }
        } message: {
            Text("会用快照覆盖当前 \(store.state.records.count) 笔记录；当前数据会写回快照位，恢复错了可以再点一次换回来。")
        }
    }

    private func kvRow(_ key: String, _ value: String) -> some View {
        HStack(alignment: .top) {
            Text(key)
                .font(.caption)
                .foregroundStyle(Theme.subtext)
            Spacer()
            Text(value)
                .font(.caption.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(Theme.text)
                .multilineTextAlignment(.trailing)
        }
    }

    // MARK: About / sideloading

    private var aboutCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("关于与侧载说明")
                .font(.headline)
                .foregroundStyle(Theme.text)
            kvRow("版本", "存钱小账本 " + store.appVersionText)
            kvRow("设备", "iPhone + iPad 通用 · iOS 16.0+")
            Text("这是未签名的侧载包（SavingLedger.ipa），需要用自己的签名工具（轻松签、AltStore、SideStore 等）签名后安装到 iPhone / iPad。首次打开如提示「未受信任的开发者」，到 设置 → 通用 → VPN 与设备管理 里信任证书即可。\n\nv2.4.9 新增（奶油鼠尾草 × 深松绿视觉升级 + 表盘刻度圆环）：白天换成奶油鼠尾草画布 #F6F7F4 + 纯白圆角卡片 + 深松绿 #0F3D31/#0E7C5A 主色与暖橘 #EE7B3C 点缀，夜间保留深曜石松绿 #08100E 画布 + #101B18 卡片 + 翡翠松绿 + 柔和暖铜琥珀；目标圆环改为 60 根表盘刻度 + 平滑进度弧 + 发光圆角端点，居中显示大号等宽百分比与目标读数；主卡总额、本月花出、圆环百分比与还差金额等关键数字加入原生数值滚动过渡（.contentTransition(.numericText())）与统一弹性曲线；选中胶囊改为实心深松绿 + 白字，次级胶囊为轻透鼠尾草灰；修复点「记一笔」/小组件深链弹出键盘后内容撞进状态栏时间与灵动岛的问题（滚动或键盘弹出时淡入与画布同色的安全区柔边遮罩，静止在顶部完全透明无缝）。\n\n保留 v2.4.8（目标卡标题独占整宽、铅笔编辑按钮、「还剩 N 天」）、v2.4.7（编辑记录余额校验 + CSV 公式注入边界）及更早全部修复。\n\n数据只存在这台设备本地（UserDefaults），不会自动同步到 iCloud；换设备或删除 App 前请先导出 JSON 备份。旧版 v1 的数据首次打开会自动搬进 v2，v1 原数据会保留，不会丢失。")
                .font(.caption)
                .foregroundStyle(Theme.subtext)
                .fixedSize(horizontal: false, vertical: true)

            // v2.4.6：长历史更新日志默认折叠——以前每次切到「我的」/ 输入快捷金额都要整段重排
            Button {
                showAboutHistory.toggle()
            } label: {
                HStack(spacing: 4) {
                    Text(showAboutHistory ? "收起历史版本更新" : "查看历史版本更新（v2.4.8 及更早）")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Theme.mint)
                    Image(systemName: showAboutHistory ? "chevron.up" : "chevron.down")
                        .font(.caption2)
                        .foregroundStyle(Theme.mint)
                }
                .frame(minHeight: 36)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if showAboutHistory {
                Text(historyNote)
                    .font(.caption)
                    .foregroundStyle(Theme.subtext)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .card()
    }

    /// v2.4.9：v2.4.8 及更早的更新日志，折叠后才求值排版。
    private var historyNote: String {
        "v2.4.8 新增：目标卡标题行独占整宽（图标 + 名称 / 日期），编辑按钮改为铅笔图标胶囊，修复名称与日期被截断；日期改为「还剩 N 天」。\n\nv2.4.7 新增：编辑记录时检查目标余额（会让余额变负则拒绝保存并在编辑页提示）；CSV 导出防公式注入（= + - @、全角符号、Tab / 换行开头或前导空白后接公式标记都加文本前缀）。\n\nv2.4.6 新增（「挑战 → 我的」切页流畅补丁）：从「挑战」切到「我的」不再卡顿——「我的」首帧只渲染一帧（快捷金额改为直接读取数据，不再在出现时回写触发 8 张卡整页重绘）；数据卡的损坏副本 / 导入前快照 / 清空前快照状态改用 Store 缓存布尔值，渲染时零 UserDefaults 同步读取；本月已花复用 Store 当月统计（周期区间按天缓存）、目标列表只排一次序；关于页长更新日志默认收起。挑战页 365 格与 52 周改为每帧一次预算（以前 365 格每格都会调用一次日期格式化，还反复排序扫描）；iOS 26+ 底栏四个 Tab 内容改由无属性壳视图承载。\n\nv2.4.5 新增（合入 PR #1 全量审计修复）：进后台落盘/小组件同步竞态、损坏数据不再被空状态覆盖、超大金额防溢出、导入/清空快照可在「我的 → 数据」恢复；语音「5万块」等金额与显式日期解析修正；目标接力结转不再重复计入总额；已归档目标不再被记入；定投改周期本期不重复到期；支出编辑不覆盖手动属性；小组件跨月归零并应用固定外观；语音强制端侧识别；复核追加语音长链金额解析、损坏数据提示与副本导出、快照恢复二次确认、小组件跨天/跨月归零。\n\nv2.4.5 同时保留原 v2.4.4 的夜间精修——夜间模式质感精修 + 顶部双卡严格等高——「全部目标加起来」主卡夜间改为深邃暗翡翠-松绿渐变（#0F5A45 → #0B3632 → #0D232A），配柔和薄荷细高光描边、亮白数字与黑底薄荷绿胶囊，不再刺眼；「本月花出」夜间微调为暖铜琥珀渐变（#38231B → #24191D → #171822），配暖铜橙描边与 #FDBA74 主数字，左右两卡明暗体量 1:1 平衡；卡片底色夜间统一为干净的 #131B29，4 格指标条微提亮到 white 0.065，暗色「轻松休息中」蓝色胶囊加深蓝底 + 冰蓝文字更清晰；小组件夜间背景同步收敛。左右 Hero 卡片严格等高（HStack fixedSize + 双卡撑满高度），「本月 +¥X」与「🔥 连续 N 天」胶囊严格单行不折行（ViewThatFits 三档紧凑字号 + 缩放兜底），底部元素对齐底边。白天模式维持原样。\n\nv2.4.3 新增：抹掉顶部状态栏下方那条横白条——之前顶部遮罩先铺了一块不透明硬边纯色矩形，和下方薄荷 / 天蓝径向渐变之间有一道明显的水平色块接缝（还会盖住「总览」大标题）。现在 iOS 26+ 改用系统原生软边缘滚动效果（.scrollEdgeEffectStyle(.soft, for: .top)），静止在顶部时完全透明、与渐变背景浑然一体，向上滚动时内容在时间 / 灵动岛下方自然柔和渐隐；iOS 16–25 回退为与背景顶部主色一致、0.92 → 0 的平滑透明渐变（覆盖顶部安全区 + 28pt），不再是纯白硬条。\n\nv2.4.2 新增：真机录屏实测后的帧率根治与顶部遮罩修复——彻底去掉所有卡片（常规卡 / 目标主题卡 / 统计卡 / 入口卡）与 24+ 个胶囊锌片的 .glassEffect 玻璃嵌套（它让 GPU 每帧重复多层折射采样，全站掉到 ~29fps），改为零 GPU 离屏开销的干净高质感纯色卡片（白天白 0.92 / 夜间 #141C2B，极轻 1px 描边）与轻量微透 Capsule 胶囊 + 即时按压反馈（opacity + scale 0.97），只保留系统原生 Liquid Glass TabView 底栏；修复隐藏导航栏后向上滚动内容撞进时间 / 灵动岛的问题（HomeView 加顶部安全区遮罩；统计 / 挑战 / 我的改回系统导航栏背景）；核实挑战页 52 周 / 365 天网格均为轻量 LazyVGrid 纯色格子。\n\nv2.4.1 新增：真机截图精修——iOS 26+ 的玻璃卡片去掉多余手写描边（Hero 与本月花出卡改为极克制的白色柔高光边），让原生液态玻璃边缘单独呈现；修复目标圆环 0% 起点圆帽与光晕被裁切、圆环与刻度点同心内缩 8pt；圆环下方 4 格指标条改为清亮微透白玻璃底；目标日期收紧为一行「2027/12/31 · 367 天」，「编辑」按钮改为紧凑胶囊；隐藏系统大标题导航栏并把「总览」放进滚动内容顶部，收紧首屏上方留白。\n\nv2.4.0 新增：原生 Liquid Glass 液态玻璃版（iOS 26+ 启用，基于 Xcode 26 / iOS 26.5 SDK 编译，仍兼容 iOS 16.0+）——iPhone 底部导航换回系统原生 TabView，由系统渲染 GPU 原生悬浮液态玻璃胶囊 TabBar（光学折射、水滴滑块、物理回弹）；快捷金额、「按计划 / 零钱凑整」、分类胶囊、模式切换、目标切换、编辑 / 语音记账 / 调整计划 / 歇一会儿等按钮全部换成原生 .glassEffect(.regular.tint(...).interactive()) 玻璃胶囊，点击自带原生按压高光与回弹；常规卡片、统计卡、Toast、定投入口卡改用 .glassEffect 玻璃面板 + GlassEffectContainer（保留翡翠-薄荷「全部目标加起来」与桃橙「本月花出」渐变主卡）；iOS 16–25 自动回退到原来的渐变 + 描边样式。\n\nv2.3.5 新增：根治 iOS 滑动与记账卡顿——iPhone 底栏改成按需单页挂载（只保留当前 Tab，不再用 TabView 常驻 4 页，Swift Charts 与 365 天网格不再跟着重算），导航栏背景隐藏；滚动列表里的卡片、统计卡、花钱卡、提交按钮、流水图标、圆环弧线全部去掉离屏阴影，改用渐变卡面 + 高光细描边，全屏只留 Hero 主卡与悬浮底栏两处轻阴影，圆环整体栅格化且不包文字；记账表单改为独立状态，输入金额备注、切分类不再带动 Hero / 圆环 / 流水整页重算；流水与支出明细首屏只建 30 条 + 「展开更多」；去抖落盘在后台队列执行，主线程不再同步编码。\n\nv2.3.4 新增：流畅度专项优化——悬浮底栏去掉实时 .ultraThinMaterial 模糊，改为高不透明度渐变底 + 轻阴影 + matchedGeometryEffect 弹簧滑块，切 Tab 更跟手；全局卡片投影收紧、背景渐变一次性栅格化；写盘与小组件快照改为 200ms 去抖异步（进后台立即落盘），触觉反馈发生器复用，按钮反馈动画收紧到 0.07s，日期计算统一复用缓存 Calendar 与单次 eta 计算。\n\nv2.3.3 新增：视觉与质感全面翻新——翡翠-薄荷渐变「全部目标加起来」主卡、跟随目标主题色的柔和渐变圆环卡（加粗双色渐变进度弧 + 发光端点圆点）、桃橙-珊瑚渐变「本月花出」卡与预算微进度条、语义淡色渐变入口（定投计划暖琥珀 / 冷静池冰蓝 / 本周回顾淡紫↔翡翠）、彩色渐变图标徽章与分类小图标、双色渐变 + 彩色投影主按钮、iPhone 悬浮胶囊底栏、白天 #F5F7FC / 夜间 #080D18 背景与柔影玻璃卡、桌面小组件主题渐变底与更饱满的渐变进度环。\n\nv2.3.2 新增：桌面小组件（小号进度环 + 中号本月花出 / 全部已存 / 连签天数，可一键记存钱或记花钱）、锁屏进度环小组件；总览「全部目标加起来 / 本月花出」双卡片、存入|取出|花钱与统计页存钱|花钱切换栏改成整块可点的 44pt 热区，金额框点任意位置都能弹出数字键盘。用付费证书签名时，请同时勾选/保留主 App 与小组件的 App Group：group.com.zhaohantao.savingledger，否则小组件会提示「打开 App 同步数据」。\n\nv2.3.1：跟随系统 / 白天 / 夜间外观模式；暂停到期自动恢复；免打扰截止日口径统一；圆环读屏标签补全当前数值。之前 v2.2 已支持日常支出记账、语音记账与本地自然语言解析、每周每月花钱统计、可花可省分析和每月支出预算。"
    }
}

// MARK: - Goal row

struct GoalRowView: View {
    @EnvironmentObject private var store: Store
    let goal: Goal
    let isCurrent: Bool
    let onEdit: () -> Void
    let onArchiveToggle: () -> Void
    let onDelete: () -> Void

    private var saved: Double { store.saved(for: goal) }
    private var pct: Double { goal.target > 0 ? max(0, min(1, saved / goal.target)) : 0 }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 10) {
                Text(goal.emoji).font(.title3)
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text(goal.name)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Theme.text)
                            .lineLimit(1)
                        if isCurrent {
                            Text("当前")
                                .font(.caption2.weight(.semibold))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Theme.mint.opacity(0.2), in: Capsule())
                                .foregroundStyle(Theme.mint)
                        }
                        if goal.archived {
                            Text("已归档")
                                .font(.caption2)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Theme.controlFillStrong, in: Capsule())
                                .foregroundStyle(Theme.subtext)
                        }
                        if goal.role == "emergency" {
                            Text("备用金")
                                .font(.caption2.weight(.semibold))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Theme.need.opacity(0.18), in: Capsule())
                                .foregroundStyle(Theme.needText)
                        }
                        if goal.status == "completed" {
                            Text("已完成")
                                .font(.caption2)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Theme.controlFillStrong, in: Capsule())
                                .foregroundStyle(Theme.subtext)
                        } else if RhythmEngine.isPausedNow(goal) {
                            Text("休息中")
                                .font(.caption2.weight(.semibold))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Theme.need.opacity(0.18), in: Capsule())
                                .foregroundStyle(Theme.needText)
                        }
                    }
                    Text(Money.s(saved) + " / " + Money.s(goal.target))
                        .font(.caption)
                        .monospacedDigit()
                        .foregroundStyle(Theme.subtext)
                    ProgressBar(progress: pct, height: 6)
                }
                Spacer(minLength: 4)
            }
            HStack(spacing: 8) {
                if goal.status != "active" || RhythmEngine.isPausedNow(goal) {
                    miniButton("启用", tint: Theme.mint) { store.resumeGoal(goal.id) }
                }
                miniButton("编辑", action: onEdit)
                miniButton(goal.archived ? "恢复" : "归档", action: onArchiveToggle)
                miniButton("删除", tint: Theme.out, action: onDelete)
                Spacer()
            }
        }
        .padding(.vertical, 4)
        .opacity(goal.archived ? 0.78 : 1)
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

// MARK: - Import confirmation sheet

struct ImportConfirmView: View {
    @EnvironmentObject private var store: Store
    @Environment(\.dismiss) private var dismiss
    let pending: PendingImport

    private var st: LedgerStateV2 { pending.state }

    private var totalSaved: Double {
        Money.round2(st.goals.reduce(0) { $0 + LedgerStateV2.saved(of: $1, in: st.records) })
    }

    private var dateRange: String {
        let dates = st.records.map { $0.date }.filter { !$0.isEmpty }.sorted()
        guard let first = dates.first, let last = dates.last else { return "—" }
        return first + " ~ " + last
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text("文件校验通过。确认后会用它覆盖当前数据。")
                        .font(.subheadline)
                        .foregroundStyle(Theme.text)

                    VStack(spacing: 10) {
                        kv("目标", "\(st.goals.count) 个")
                        kv("记录", "\(st.records.count) 笔")
                        kv("合计已存", Money.s(totalSaved))
                        kv("时间范围", dateRange)
                        kv("挑战打卡", "52 周 \(st.challenges.w52.done.count) 项 · 365 天 \(st.challenges.d365.done.count) 项")
                        if !st.recurringPlans.isEmpty {
                            kv("定投计划", "\(st.recurringPlans.count) 个")
                        }
                        if !st.cooldownItems.isEmpty {
                            kv("冷静池", "\(st.cooldownItems.count) 条")
                        }
                    }
                    .card()

                    Text("导入前会把当前数据另存为本机快照（saving-ledger-v2-preimport），万一导错还能找回。")
                        .font(.caption)
                        .foregroundStyle(Theme.subtext)

                    HStack(spacing: 10) {
                        Button {
                            store.pendingImport = nil
                            dismiss()
                        } label: {
                            Text("取消")
                                .font(.subheadline.weight(.semibold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                                .background(Theme.controlFillStrong, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                .foregroundStyle(Theme.text)
                        }
                        .buttonStyle(.plain)

                        Button {
                            store.confirmImport(st)
                            dismiss()
                        } label: {
                            Text("覆盖导入")
                                .font(.subheadline.weight(.bold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                                .background(Theme.mint, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                .foregroundStyle(Theme.onAccent)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(18)
            }
            .background(BackgroundView())
            .navigationTitle("导入备份")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") {
                        store.pendingImport = nil
                        dismiss()
                    }
                }
            }
        }
        .appTheme()
    }

    private func kv(_ k: String, _ v: String) -> some View {
        HStack(alignment: .top) {
            Text(k)
                .font(.footnote)
                .foregroundStyle(Theme.subtext)
            Spacer()
            Text(v)
                .font(.footnote.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(Theme.text)
                .multilineTextAlignment(.trailing)
        }
    }
}

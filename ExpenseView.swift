import SwiftUI
import Charts
import AVFoundation
import Speech

// MARK: - VoiceRecorder (Apple Speech + AVAudioEngine, zero third-party dependencies)

final class VoiceRecorder: NSObject, ObservableObject {
    @Published var isListening = false
    @Published var isStarting = false
    @Published var transcript = ""
    @Published var statusText = ""
    @Published var errorText: String? = nil

    private let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "zh-CN"))
    private let audioEngine = AVAudioEngine()
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private var finished = false
    /// 会话代次：取消/重开后，上一会话迟到的授权与识别回调一律作废，防止串话
    private var sessionID = 0
    var onFinal: ((String) -> Void)?

    var isSupported: Bool { recognizer != nil }

    func toggle() {
        if isListening { stopAndFinish() } else if !isStarting { start() }
    }

    func start() {
        stop()
        sessionID += 1
        let sid = sessionID
        finished = false
        isStarting = true
        errorText = nil
        transcript = ""
        statusText = ""
        guard let recognizer = recognizer else {
            isStarting = false
            errorText = "这台设备暂时不支持中文语音识别，请直接在下面输入一句话点「解析」。"
            return
        }
        guard recognizer.isAvailable else {
            isStarting = false
            errorText = "中文语音识别暂时不可用，请稍后再试，或直接输入一句话点「解析」。"
            return
        }
        SFSpeechRecognizer.requestAuthorization { [weak self] auth in
            DispatchQueue.main.async {
                guard let self = self, self.sessionID == sid else { return }
                if auth == .authorized {
                    self.requestMic(sid)
                } else {
                    self.isStarting = false
                    self.errorText = "没有语音识别权限。请到 设置 → 隐私 → 语音识别 里允许「存钱」；也可以直接输入一句话点「解析」。"
                }
            }
        }
    }

    private func requestMic(_ sid: Int) {
        AVAudioSession.sharedInstance().requestRecordPermission { [weak self] granted in
            DispatchQueue.main.async {
                guard let self = self, self.sessionID == sid else { return }
                if granted {
                    self.beginRecording(sid)
                } else {
                    self.isStarting = false
                    self.errorText = "没有麦克风权限。请到 设置 → 隐私 → 麦克风 里允许「存钱」；也可以直接输入一句话点「解析」。"
                }
            }
        }
    }

    private func beginRecording(_ sid: Int) {
        guard sessionID == sid, let recognizer = recognizer else { return }
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.record, mode: .measurement, options: .duckOthers)
            try session.setActive(true, options: .notifyOthersOnDeactivation)

            // 界面承诺「不上传语音」：只用端侧识别，不支持就明确报错走打字
            guard recognizer.supportsOnDeviceRecognition else {
                errorText = "这台设备不支持本地语音识别，请直接在下面输入一句话点「解析」。"
                stop()
                return
            }
            let req = SFSpeechAudioBufferRecognitionRequest()
            req.shouldReportPartialResults = true
            req.requiresOnDeviceRecognition = true
            request = req

            let inputNode = audioEngine.inputNode
            let format = inputNode.outputFormat(forBus: 0)
            // 异常路由下格式可能为 0，installTap 会抛 ObjC 异常直接崩溃，先挡住
            guard format.sampleRate > 0, format.channelCount > 0 else {
                errorText = "麦克风暂时不可用，请检查是否被占用，或直接输入一句话点「解析」。"
                stop()
                return
            }
            inputNode.removeTap(onBus: 0)
            inputNode.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
                req.append(buffer)
            }
            audioEngine.prepare()
            try audioEngine.start()

            isStarting = false
            isListening = true
            statusText = "正在听，请说一句话…"
            task = recognizer.recognitionTask(with: req) { [weak self] result, error in
                DispatchQueue.main.async {
                    guard let self = self, self.sessionID == sid else { return }
                    if let result = result {
                        let text = result.bestTranscription.formattedString
                        if !text.isEmpty {
                            self.transcript = text
                            self.statusText = "“" + text + "”"
                        }
                        if result.isFinal {
                            self.finish(with: text)
                        }
                    } else if error != nil {
                        let partial = self.transcript
                        if !partial.isEmpty {
                            self.finish(with: partial)
                        } else {
                            self.errorText = "没听清楚，再说一次试试，或直接输入一句话点「解析」。"
                            self.stop()
                        }
                    }
                }
            }
        } catch {
            errorText = "语音识别启动失败：请检查麦克风是否被占用，或直接输入一句话点「解析」。"
            stop()
        }
    }

    func stopAndFinish() {
        let t = transcript.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.isEmpty {
            stop()
            statusText = "已停止识别"
        } else {
            finish(with: t)
        }
    }

    private func finish(with text: String) {
        // cancel 后识别回调可能再进来，防 onFinal 重复触发
        guard !finished else { return }
        finished = true
        let finalText = text.trimmingCharacters(in: .whitespacesAndNewlines)
        stop()
        if !finalText.isEmpty {
            transcript = finalText
            statusText = "“" + finalText + "”"
            onFinal?(finalText)
        }
    }

    func stop() {
        // 取消后已排队的识别回调不能再 finish（start 里会在 stop 后重置 finished）
        finished = true
        isStarting = false
        if audioEngine.isRunning {
            audioEngine.stop()
        }
        audioEngine.inputNode.removeTap(onBus: 0)
        request?.endAudio()
        task?.cancel()
        task = nil
        request = nil
        isListening = false
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
}

// MARK: - Voice bookkeeping sheet (speech -> transcript -> local parse -> preview + confirm)

struct VoiceRecordView: View {
    @EnvironmentObject private var store: Store
    @Environment(\.dismiss) private var dismiss
    @StateObject private var recorder = VoiceRecorder()
    @State private var text = ""
    @State private var parseError: String? = nil

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text("说一句或打一句，自动识别金额、分类和日期，先给你预览再确认记账。")
                        .font(.footnote)
                        .foregroundStyle(Theme.subtext)
                    Text("例如：「喝奶茶花了35」「昨天打车花28」「前天交房租2800」「存了500工资」「取了200」")
                        .font(.caption2)
                        .foregroundStyle(Theme.subtext.opacity(0.85))
                        .fixedSize(horizontal: false, vertical: true)

                    if recorder.isSupported {
                        Button {
                            recorder.onFinal = { final in handleFinal(final) }
                            recorder.toggle()
                        } label: {
                            Text(recorder.isListening ? "🎙 正在听…" : "🎤 开始说话")
                                .font(.headline)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 16)
                                .background(
                                    (recorder.isListening ? Theme.want.opacity(0.18) : Theme.coral.opacity(0.14)),
                                    in: RoundedRectangle(cornerRadius: 16, style: .continuous)
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                                        .stroke(recorder.isListening ? Theme.want.opacity(0.6) : Theme.coral.opacity(0.45), lineWidth: 1)
                                )
                                .foregroundStyle(recorder.isListening ? Theme.want : Theme.coral)
                        }
                        .buttonStyle(.plain)
                        if recorder.isListening {
                            Button {
                                recorder.stopAndFinish()
                            } label: {
                                Text("停止识别")
                                    .font(.subheadline.weight(.semibold))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 12)
                                    .background(Theme.controlFill, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                                            .stroke(Theme.stroke, lineWidth: 1)
                                    )
                                    .foregroundStyle(Theme.text)
                            }
                            .buttonStyle(.plain)
                        }
                    } else {
                        Text("这台设备暂不支持中文语音识别。可以在系统键盘上用听写麦克风输入，或直接在下面打一句「奶茶 35」点「解析」，效果一样。")
                            .font(.caption)
                            .foregroundStyle(Theme.subtext)
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Theme.gold.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .stroke(Theme.gold.opacity(0.35), lineWidth: 1)
                            )
                    }

                    if !recorder.statusText.isEmpty {
                        Text(recorder.statusText)
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(Theme.coral)
                            .frame(maxWidth: .infinity, alignment: .center)
                            .multilineTextAlignment(.center)
                    }
                    if let err = recorder.errorText {
                        Text(err)
                            .font(.caption)
                            .foregroundStyle(Theme.want)
                            .padding(11)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Theme.want.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        Text("不方便说话？直接打一句也行")
                            .font(.caption)
                            .foregroundStyle(Theme.subtext)
                        HStack(spacing: 8) {
                            TextField("例如：喝奶茶花了35", text: $text)
                                .padding(10)
                                .background(Theme.inputFill, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                                .foregroundStyle(Theme.text)
                            Button {
                                parseText()
                            } label: {
                                Text("解析")
                                    .font(.footnote.weight(.bold))
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 10)
                                    .background(Theme.mint, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                                    .foregroundStyle(Theme.onAccent)
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    if let pe = parseError {
                        Text(pe)
                            .font(.footnote)
                            .foregroundStyle(Theme.want)
                    }

                    Text("纯本地规则解析，不上传语音或文字。识别后可先预览、修改，再点「确认记账」。")
                        .font(.caption2)
                        .foregroundStyle(Theme.subtext)
                }
                .padding(16)
            }
            .background(BackgroundView())
            .navigationTitle("🎤 语音记账")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") {
                        recorder.stop()
                        dismiss()
                    }
                    .foregroundStyle(Theme.mint)
                }
            }
        }
        .appTheme()
        .onDisappear { recorder.stop() }
    }

    private func handleFinal(_ finalText: String) {
        let res = VoiceLedgerParser.parse(finalText)
        if res.ok {
            store.applyVoiceResult(res)
            dismiss()
        } else {
            text = finalText
            parseError = res.error ?? "没听出金额，请加上数字"
        }
    }

    private func parseText() {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.isEmpty {
            parseError = "先说一句或打一句，例如「喝奶茶花了35」"
            return
        }
        let res = VoiceLedgerParser.parse(t)
        if res.ok {
            store.applyVoiceResult(res)
            dismiss()
        } else {
            parseError = res.error ?? "没听出金额，请加上数字"
        }
    }
}

// MARK: - 花钱统计（StatsView 的「花钱」子标签内容）

struct ExpenseStatsView: View {
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var router: AppRouter
    @Environment(\.horizontalSizeClass) private var hSize

    @State private var mode = "week"       // "week" | "month"
    @State private var range = "current"   // "current" | "recent"
    @State private var listScope = "month" // "week" | "month" | "all"
    @State private var editingExpense: Expense?
    @State private var showBudgetEditor = false
    @State private var showTransferDialog = false
    // v2.3.5：支出明细首屏只建 30 条，底部「展开更多」逐页追加
    @State private var expenseVisibleLimit = ExpenseStatsView.expensePageSize
    private static let expensePageSize = 30

    private var isRegular: Bool { hSize == .regular }

    private var period: ExpensePeriodRange { ExpenseAnalytics.period(scope: mode) }
    private var buckets: [ExpenseBucket] { ExpenseAnalytics.buckets(expenses: store.state.expenses, mode: mode, count: 6) }
    private var analysis: ExpenseAnalysis {
        ExpenseAnalytics.analysis(expenses: store.state.expenses, records: store.state.records, goal: store.currentGoal, scope: mode)
    }
    private var periodWord: String { mode == "week" ? "本周" : "本月" }
    private var prevWord: String { mode == "week" ? "上周" : "上月" }
    private var unitName: String { mode == "week" ? "周" : "月" }

    private var curList: [Expense] { ExpenseAnalytics.inRange(store.state.expenses, start: period.start, end: period.end) }
    private var curTotal: Double { ExpenseAnalytics.sum(curList) }
    private var curCount: Int { curList.count }
    private var dailyAvg: Double { Money.round2(curTotal / Double(max(1, period.elapsedDays))) }
    private var prevTotal: Double { ExpenseAnalytics.sum(ExpenseAnalytics.inRange(store.state.expenses, start: period.prevStart, end: period.prevEnd)) }

    private var monthSpent: Double {
        let mp = ExpenseAnalytics.period(scope: "month")
        return ExpenseAnalytics.sum(ExpenseAnalytics.inRange(store.state.expenses, start: mp.start, end: mp.end))
    }

    var body: some View {
        VStack(spacing: 14) {
            controls
            statsGrid
            chartCard
            categoryCard
            necessityCard
            analysisCard
            expenseListCard
        }
        .sheet(item: $editingExpense) { e in
            ExpenseEditorView(expense: e)
        }
        .sheet(isPresented: $showBudgetEditor) {
            BudgetEditorView()
        }
        .confirmationDialog("把省下的转存目标", isPresented: $showTransferDialog, titleVisibility: .visible) {
            let a = analysis
            Button("转一半 " + Money.s(a.half)) { store.transferSavings(a.half) }
            Button("全转 " + Money.s(a.all)) { store.transferSavings(a.all) }
            Button("取消", role: .cancel) {}
        } message: {
            Text(transferDialogMessage)
        }
    }

    /// v2.4.0：改用字符串插值并拆出计算属性，避开 Xcode 26.6 对 ViewBuilder 内长表达式的类型检查超时。
    private var transferDialogMessage: String {
        let gName = store.currentGoal?.name ?? "当前目标"
        return "把\(periodWord)可省项的一半或全部，记一笔存入到「\(gName)」（分类：省下消费）。"
    }

    // MARK: Controls

    private var controls: some View {
        VStack(spacing: 8) {
            // v2.4.2：统一轻量纯色胶囊分段，去掉 iOS 26 玻璃套玻璃
            modeRow
                .padding(4)
                .background(Theme.controlFillSoft, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(Theme.stroke, lineWidth: 1)
                )

            HStack(spacing: 8) {
                rangeChip(periodWord, on: range == "current") { range = "current" }
                rangeChip("近 6 " + unitName, on: range == "recent") { range = "recent" }
                Spacer(minLength: 0)
            }
        }
    }

    @ViewBuilder
    private var modeRow: some View {
        HStack(spacing: 0) {
            modeButton("按周", on: mode == "week") { mode = "week" }
            modeButton("按月", on: mode == "month") { mode = "month" }
        }
    }

    private func modeButton(_ title: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.footnote.weight(.semibold))
                .frame(maxWidth: .infinity, minHeight: 44)
                .foregroundStyle(on ? Theme.onPine : Theme.subtext)
                .ledgerGlassChip(tint: Theme.coral, isSelected: on, shape: .capsule, selectedFill: Theme.coralFill)
                .contentShape(Capsule())
        }
        .buttonStyle(GlassChipButtonStyle(scale: 0.96))
    }

    private func rangeChip(_ title: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.footnote.weight(.semibold))
                .padding(.horizontal, 14)
                .frame(minHeight: 44)
                .foregroundStyle(on ? Theme.onPine : Theme.subtext)
                .ledgerGlassChip(tint: Theme.coral, isSelected: on, shape: .capsule, selectedFill: Theme.coralFill)
                .contentShape(Capsule())
        }
        .buttonStyle(GlassChipButtonStyle(scale: 0.96))
    }

    // MARK: Stats grid

    private var cmpInfo: (diff: Double, pct: Double?, hasPrev: Bool) { compare(cur: curTotal, prev: prevTotal) }
    private var periodSavingsNet: Double { savingsNet(period.start, period.end) }
    private var recentMaxBucket: ExpenseBucket? { buckets.max { $0.total < $1.total } }
    private var recentWithData: Int { buckets.filter { $0.total > 0 }.count }
    private var recentTotalExpense: Double { Money.round2(buckets.reduce(0) { $0 + $1.total }) }
    private var recentCountExpense: Int { buckets.reduce(0) { $0 + $1.count } }
    private var recentAvgExpense: Double { Money.round2(recentTotalExpense / Double(max(1, buckets.count))) }
    private var diffNetExpense: Double { Money.round2(periodSavingsNet - curTotal) }

    private var statsGrid: some View {
        VStack(spacing: 12) {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                if range == "current" {
                    StatCard(title: periodWord + "支出",
                             value: Money.s(curTotal),
                             caption: "共 \(curCount) 笔 · 日均 " + Money.s(dailyAvg))
                    StatCard(title: "较" + prevWord,
                             value: cmpInfo.hasPrev ? ((cmpInfo.diff > 0 ? "+" : "") + Money.s(cmpInfo.diff)) : "—",
                             caption: cmpCaption(cmpInfo))
                    StatCard(title: "同期存钱净额",
                             value: Money.s(periodSavingsNet),
                             caption: "花出 " + Money.s(curTotal) + " · " + (diffNetExpense >= 0 ? "存多于花 " : "花多于存 ") + Money.s(abs(diffNetExpense)))
                    StatCard(title: "支出笔数",
                             value: "\(curCount) 笔",
                             caption: periodWord + "累计" + (analysis.hasData ? " · 可省 " + Money.s(analysis.wantAmount) : ""))
                } else {
                    StatCard(title: "近 6 " + unitName + "支出",
                             value: Money.s(recentTotalExpense),
                             caption: "共 \(recentCountExpense) 笔 · " + unitName + "均 " + Money.s(recentAvgExpense))
                    StatCard(title: "最高一" + unitName,
                             value: Money.s(recentMaxBucket?.total ?? 0),
                             caption: (recentMaxBucket?.label ?? "—") + ((recentMaxBucket?.isCurrent ?? false) ? " · 本" + unitName : ""))
                    StatCard(title: "有支出的" + unitName + "数",
                             value: "\(recentWithData) / \(buckets.count)",
                             caption: "近 6 " + unitName + "里")
                    StatCard(title: periodWord + "支出",
                             value: Money.s(curTotal),
                             caption: "共 \(curCount) 笔 · 日均 " + Money.s(dailyAvg))
                }
            }
            budgetCard
        }
    }

    private func compare(cur: Double, prev: Double) -> (diff: Double, pct: Double?, hasPrev: Bool) {
        let diff = Money.round2(cur - prev)
        let pct: Double? = prev > 0 ? ((diff / prev) * 1000).rounded() / 10 : nil
        return (diff, pct, prev > 0)
    }

    private func cmpCaption(_ cmp: (diff: Double, pct: Double?, hasPrev: Bool)) -> String {
        if !cmp.hasPrev { return prevWord + "没有记录" }
        if cmp.diff == 0 { return "和" + prevWord + "持平" }
        let pct = abs(cmp.pct ?? 0)
        return (cmp.diff > 0 ? "多花 " : "少花 ") + pctText(pct) + " · " + prevWord + " " + Money.s(prevTotal)
    }

    private func pctText(_ p: Double) -> String {
        let v = p.isFinite ? min(99999, max(-99999, p)) : 0
        let r = (v * 10).rounded() / 10
        if r == r.rounded() { return String(Int(r)) + "%" }
        return String(format: "%.1f%%", r)
    }

    private func savingsNet(_ start: String, _ end: String) -> Double {
        let cappedEnd = min(end, DayDate.todayStr())
        var s = 0.0
        for r in store.state.records where r.date >= start && r.date <= cappedEnd {
            s += r.isOut ? -r.amount : r.amount
        }
        return Money.round2(s)
    }

    private var budgetCard: some View {
        let budget = store.state.monthlyExpenseBudget ?? 0
        return VStack(alignment: .leading, spacing: 8) {
            Text("本月支出预算")
                .font(.caption)
                .foregroundStyle(Theme.subtext)
            if budget > 0 {
                let over = monthSpent > budget
                let pct = monthSpent / budget * 100
                Text(Money.s(monthSpent) + " / " + Money.s(budget))
                    .font(.system(size: 20, weight: .heavy, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(Theme.coral)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                ProgressBar(progress: min(1, max(0, pct / 100)), height: 8,
                            colors: over ? [Theme.danger, Theme.want] : [Theme.coral2, Theme.coral])
                Text(budgetStatusText(over: over, budget: budget, pct: pct))
                    .font(.caption2)
                    .foregroundStyle(over ? Theme.want : Theme.subtext)
            } else {
                Text("未设置")
                    .font(.system(size: 20, weight: .heavy, design: .rounded))
                    .foregroundStyle(Theme.text)
                Text("设一个月度预算，随时看进度和剩余额度")
                    .font(.caption2)
                    .foregroundStyle(Theme.subtext)
            }
            Button {
                showBudgetEditor = true
            } label: {
                Text(budget > 0 ? "修改预算 ›" : "设置每月预算 ›")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.coral)
            }
            .buttonStyle(.plain)
        }
        .tintedCard(tint: Theme.coral, padding: 14, strength: 0.22)
    }

    private func budgetStatusText(over: Bool, budget: Double, pct: Double) -> String {
        let head = over ? "已超支 " : "剩余 "
        let amount = over ? monthSpent - budget : budget - monthSpent
        return "\(head)\(Money.s(amount)) · 已用 \(pctText(pct))"
    }

    // MARK: Chart

    private var chartCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("近 6 " + unitName + "支出").font(.headline).foregroundStyle(Theme.text)
                Spacer()
                HStack(spacing: 5) {
                    Circle().fill(Theme.coral).frame(width: 8, height: 8)
                    Text("支出").font(.caption2).foregroundStyle(Theme.subtext)
                }
            }
            if buckets.contains(where: { $0.total > 0 }) {
                ExpenseBarChartView(buckets: buckets)
            } else {
                Text("记下第一笔花钱，这里就会长出柱子。")
                    .font(.footnote)
                    .foregroundStyle(Theme.subtext)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 60)
            }
        }
        .card()
    }

    // MARK: Category breakdown

    private var categoryCard: some View {
        let rows = ExpenseAnalytics.categoryStats(curList).rows
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("花到哪去了").font(.headline).foregroundStyle(Theme.text)
                Spacer()
                Text(periodWord + "分类占比").font(.caption2).foregroundStyle(Theme.subtext)
            }
            if rows.isEmpty {
                Text(periodWord + "还没有支出记录。")
                    .font(.footnote)
                    .foregroundStyle(Theme.subtext)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 18)
            } else {
                ExpenseCategoryView(rows: rows, total: curTotal, count: curCount)
            }
        }
        .card()
    }

    // MARK: Necessity breakdown

    private var necessityCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("刚需 / 弹性 / 可省").font(.headline).foregroundStyle(Theme.text)
                Spacer()
                Text(periodWord).font(.caption2).foregroundStyle(Theme.subtext)
            }
            if !analysis.hasData {
                Text(periodWord + "还没有支出记录。")
                    .font(.footnote)
                    .foregroundStyle(Theme.subtext)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 18)
            } else {
                NecessityBreakdownView(analysis: analysis)
            }
        }
        .card()
    }

    // MARK: Analysis card

    private var analysisCard: some View {
        let a = analysis
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("哪笔钱可以花，哪笔钱可以省").font(.headline).foregroundStyle(Theme.text)
                Spacer()
                Text(periodWord + " · 本地分析").font(.caption2).foregroundStyle(Theme.subtext)
            }
            if !a.hasData {
                VStack(alignment: .leading, spacing: 10) {
                    Text("💡").font(.title2)
                    Text(periodWord + "还没有支出记录。记几笔花钱，我来帮你分出刚需、弹性和可省。")
                        .font(.footnote)
                        .foregroundStyle(Theme.subtext)
                    Text("记花钱时给每笔选一个属性：必花 · 刚需（房租、医疗、育儿）、弹性 · 可控（吃饭、交通、购物）、可省 · 想要（订阅、娱乐、零食）。")
                        .font(.caption2)
                        .foregroundStyle(Theme.subtext)
                    Button {
                        store.setRecordMode("expense")
                        store.resetExpenseDraft(keepCategory: false)
                        router.tab = .home
                    } label: {
                        Text("记第一笔花钱")
                            .font(.subheadline.weight(.bold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(Theme.coral, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .foregroundStyle(Theme.onCoralAccent)
                    }
                    .buttonStyle(.plain)
                }
            } else {
                analysisBlock(
                    title: "✅ 可放心花的 · 刚需必花",
                    tint: Theme.need,
                    amount: a.needAmount,
                    pct: a.needPct,
                    description: needDescription(a)
                )
                analysisBlock(
                    title: "🟡 可适当控的 · 弹性可选",
                    tint: Theme.flex,
                    amount: a.flexAmount,
                    pct: a.flexPct,
                    description: flexDescription(a)
                )
                VStack(alignment: .leading, spacing: 6) {
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text("🔴 建议优先省的 · 非刚需")
                            .font(.footnote.weight(.bold))
                            .foregroundStyle(Theme.want)
                        Spacer(minLength: 6)
                        Text(Money.s(a.wantAmount))
                            .font(.headline.weight(.heavy))
                            .monospacedDigit()
                            .foregroundStyle(Theme.text)
                        Text(pctText(a.wantPct))
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(Theme.subtext)
                    }
                    if a.wantItems.isEmpty {
                        Text("这个周期没有非刚需支出，保持得不错 👍")
                            .font(.caption)
                            .foregroundStyle(Theme.subtext)
                    } else {
                        ForEach(a.wantItems) { it in
                            HStack {
                                Text(it.displayLabel)
                                    .font(.caption)
                                    .foregroundStyle(Theme.subtext)
                                    .lineLimit(1)
                                Spacer()
                                Text(Money.s(it.amount))
                                    .font(.caption.weight(.bold))
                                    .monospacedDigit()
                                    .foregroundStyle(Theme.want)
                            }
                        }
                    }
                }
                .padding(.leading, 15)
                .padding(.vertical, 12)
                .padding(.trailing, 12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    LinearGradient(colors: [Theme.want.opacity(0.10), Theme.surface2.opacity(0.30)], startPoint: .leading, endPoint: .trailing),
                    in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                )
                .overlay(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 2, style: .continuous)
                        .fill(Theme.want)
                        .frame(width: 3)
                        .padding(.vertical, 10)
                        .padding(.leading, 4)
                }
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(Theme.stroke, lineWidth: 1)
                )

                if a.wantAmount > 0 {
                    savePotentialText(a)
                    HStack(spacing: 8) {
                        if let top = a.wantItems.first {
                            Button {
                                store.analysisCoolDown(expenseId: top.id, fallback: top)
                            } label: {
                                Text("🧊 放进冷静池")
                                    .font(.footnote.weight(.bold))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 11)
                                    .foregroundStyle(Theme.sky)
                                    .ledgerGlassChip(tint: Theme.sky, shape: .capsule, alwaysTint: true)
                            }
                            .buttonStyle(GlassChipButtonStyle(scale: 0.97))
                        }
                        Button {
                            showTransferDialog = true
                        } label: {
                            Text("把省下的转存目标")
                                .font(.footnote.weight(.bold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 11)
                                .background(Theme.mint, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                .foregroundStyle(Theme.onAccent)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .tintedCard(tint: Theme.coral, padding: 18, strength: 0.20)
    }

    private func analysisBlock(title: String, tint: Color, amount: Double, pct: Double, description: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(title)
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(tint)
                Spacer(minLength: 6)
                Text(Money.s(amount))
                    .font(.headline.weight(.heavy))
                    .monospacedDigit()
                    .foregroundStyle(Theme.text)
                Text(pctText(pct))
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(Theme.subtext)
            }
            Text(description)
                .font(.caption)
                .foregroundStyle(Theme.subtext)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.leading, 15)
        .padding(.vertical, 12)
        .padding(.trailing, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            LinearGradient(colors: [tint.opacity(0.10), Theme.surface2.opacity(0.30)], startPoint: .leading, endPoint: .trailing),
            in: RoundedRectangle(cornerRadius: 14, style: .continuous)
        )
        .overlay(alignment: .leading) {
            RoundedRectangle(cornerRadius: 2, style: .continuous)
                .fill(tint)
                .frame(width: 3)
                .padding(.vertical, 10)
                .padding(.leading, 4)
        }
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(Theme.stroke, lineWidth: 1)
        )
    }

    private func needDescription(_ a: ExpenseAnalysis) -> String {
        if a.needAmount <= 0 { return "这个周期没有刚需支出。" }
        var parts: [String] = []
        for c in a.needCats.prefix(3) {
            let amountText = Money.s(c.amount)
            parts.append(c.name + " " + amountText)
        }
        return "属于硬性支出，保持稳定就好。主要花在：" + parts.joined(separator: "、") + "。"
    }

    private func flexDescription(_ a: ExpenseAnalysis) -> String {
        if a.flexAmount <= 0 { return "这个周期没有弹性支出。" }
        var parts: [String] = []
        for c in a.flexCats.prefix(2) {
            let amountText = Money.s(c.amount)
            let pctString = pctText(c.pct)
            parts.append(c.name + " " + amountText + "（" + pctString + "）")
        }
        var text = "占比最高：" + parts.joined(separator: "、") + "。"
        if !a.flexFrequent.isEmpty {
            let freqParts: [String] = a.flexFrequent.map { f -> String in
                let name: String = f.isNote ? "「" + f.name + "」" : f.name
                let countText = String(f.count)
                let totalText = Money.s(f.total)
                return name + "记了 " + countText + " 次，共 " + totalText
            }
            text += " 高频：" + freqParts.joined(separator: "；") + "，可以考虑按周定额或换更省的替代。"
        }
        return text
    }

    private func savePotentialText(_ a: ExpenseAnalysis) -> some View {
        var text = "💡 若把可省项砍掉一半 / 全部，" + periodWord + "可多存 "
        text += a.half == a.all ? Money.s(a.half) : (Money.s(a.half) + " ～ " + Money.s(a.all))
        if a.etaDaysB > 0, let g = store.currentGoal {
            let times: String
            if a.etaDaysA <= 0 {
                times = "最多约 \(a.etaDaysB) 天"
            } else if a.etaDaysA == a.etaDaysB {
                times = "约 \(a.etaDaysB) 天"
            } else {
                times = "约 \(a.etaDaysA) ～ \(a.etaDaysB) 天"
            }
            text += "，按当前存钱节奏还能提前" + times + "达成「" + g.name + "」"
        }
        text += "。"
        return Text(text)
            .font(.footnote)
            .foregroundStyle(Theme.text)
            .fixedSize(horizontal: false, vertical: true)
            .padding(11)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.mint.opacity(0.08), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .stroke(Theme.mint.opacity(0.27), lineWidth: 1)
            )
    }

    // MARK: Expense list (week / month / all)

    private var listExpenses: [Expense] {
        if listScope == "week" {
            let p = ExpenseAnalytics.period(scope: "week")
            return ExpenseAnalytics.inRange(store.state.expenses, start: p.start, end: p.end)
        }
        if listScope == "month" {
            let p = ExpenseAnalytics.period(scope: "month")
            return ExpenseAnalytics.inRange(store.state.expenses, start: p.start, end: p.end)
        }
        return store.state.expenses
    }

    private var groupedExpenses: [(date: String, items: [Expense])] {
        let sorted = listExpenses.sorted { a, b in
            a.date != b.date ? a.date > b.date : a.createdAt > b.createdAt
        }
        var order: [String] = []
        var map: [String: [Expense]] = [:]
        for e in sorted {
            if map[e.date] == nil { order.append(e.date) }
            map[e.date, default: []].append(e)
        }
        return order.map { (date: $0, items: map[$0] ?? []) }
    }

    private func listTitle() -> String {
        if listScope == "week" { return "本周支出明细" }
        if listScope == "month" { return "本月支出明细" }
        return "全部支出明细"
    }

    private func sliceGroups(_ all: [(date: String, items: [Expense])], limit: Int) -> (groups: [(date: String, items: [Expense])], total: Int, shown: Int) {
        let total = all.reduce(0) { $0 + $1.items.count }
        var remaining = limit
        var out: [(date: String, items: [Expense])] = []
        for g in all {
            if remaining <= 0 { break }
            let items = g.items.count > remaining ? Array(g.items.prefix(remaining)) : g.items
            out.append((date: g.date, items: items))
            remaining -= items.count
        }
        let shownCount = out.reduce(0) { $0 + $1.items.count }
        return (out, total, shownCount)
    }

    private var expenseListCard: some View {
        let sliced = sliceGroups(groupedExpenses, limit: expenseVisibleLimit)
        let shown = sliced.groups
        let totalCount = sliced.total
        let shownCount = sliced.shown
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("支出明细").font(.headline).foregroundStyle(Theme.text)
                Spacer()
                Button {
                    store.resetExpenseDraft(keepCategory: false)
                    store.setRecordMode("expense")
                    router.tab = .home
                    router.recordFocusTick += 1
                } label: {
                    Text("＋ 记一笔花钱")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Theme.coral)
                }
                .buttonStyle(.plain)
            }
            HStack(spacing: 8) {
                listScopeChip("week", "本周")
                listScopeChip("month", "本月")
                listScopeChip("all", "全部")
                Spacer(minLength: 0)
            }
            if listExpenses.isEmpty {
                VStack(spacing: 6) {
                    Text("🧾").font(.title2)
                    Text(listTitle().replacingOccurrences(of: "明细", with: "没有记录"))
                        .font(.footnote)
                        .foregroundStyle(Theme.subtext)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 18)
            } else {
                LazyVStack(alignment: .leading, spacing: 4) {
                    ForEach(shown, id: \.date) { group in
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(groupHeader(group.date))
                                    .font(.caption)
                                    .foregroundStyle(Theme.subtext)
                                Spacer()
                                Text("−" + Money.s(ExpenseAnalytics.sum(group.items)))
                                    .font(.caption.weight(.semibold))
                                    .monospacedDigit()
                                    .foregroundStyle(Theme.coral)
                            }
                            .padding(.top, 4)
                            ForEach(group.items) { e in
                                Button {
                                    editingExpense = e
                                } label: {
                                    expenseRow(e)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    if totalCount > shownCount {
                        Button {
                            expenseVisibleLimit += Self.expensePageSize
                        } label: {
                            Text("展开更多（还有 \(totalCount - shownCount) 条）")
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(Theme.coral)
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
            Text("点任意一笔可以编辑或删除（删除后 5 秒内可在底部点「撤回」恢复）。")
                .font(.caption2)
                .foregroundStyle(Theme.subtext)
        }
        .card()
        .onChange(of: listScope) { _ in expenseVisibleLimit = Self.expensePageSize }
    }

    private func listScopeChip(_ scope: String, _ title: String) -> some View {
        let on = listScope == scope
        return Button {
            listScope = scope
        } label: {
            Text(title)
                .font(.caption.weight(on ? .semibold : .regular))
                .padding(.horizontal, 12)
                .frame(minHeight: 44)
                .foregroundStyle(on ? Theme.onPine : Theme.subtext)
                .ledgerGlassChip(tint: Theme.coral, isSelected: on, shape: .capsule, selectedFill: Theme.coralFill)
                .contentShape(Capsule())
        }
        .buttonStyle(GlassChipButtonStyle(scale: 0.96))
    }

    private func groupHeader(_ date: String) -> String {
        let cal = DayDate.calendar
        var text = DayDate.mdLabel(date)
        if let d = DayDate.parse(date) {
            let names = ["周日", "周一", "周二", "周三", "周四", "周五", "周六"]
            let wd = cal.component(.weekday, from: d)
            if wd >= 1 && wd <= 7 { text += " · " + names[wd - 1] }
        }
        return text
    }

    private func expenseRow(_ e: Expense) -> some View {
        HStack(spacing: 10) {
            Text(LedgerExpenseCats.icon(e.category))
                .font(.system(size: 15, weight: .bold))
                .frame(width: 34, height: 34)
                .background(
                    LinearGradient(colors: [Color(lightHex: 0xFBF0E2, darkHex: 0x3A2619), Color(lightHex: 0xF6E7DD, darkHex: 0x2E1F1B)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing),
                    in: RoundedRectangle(cornerRadius: 11, style: .continuous)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .stroke(Theme.coral.opacity(0.24), lineWidth: 1)
                )
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 5) {
                    Text(e.note.isEmpty ? e.category : e.note)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Theme.text)
                        .lineLimit(1)
                    Text(LedgerExpenseCats.necessityShort(e.necessity))
                        .font(.system(size: 9.5, weight: .bold))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Theme.necessityColor(e.necessity).opacity(0.14), in: Capsule())
                        .overlay(Capsule().stroke(Theme.necessityColor(e.necessity).opacity(0.3), lineWidth: 1))
                        .foregroundStyle(Theme.necessityColor(e.necessity))
                }
                Text(e.category + " · " + DayDate.mdLabel(e.date))
                    .font(.caption2)
                    .foregroundStyle(Theme.subtext)
                    .lineLimit(1)
            }
            Spacer(minLength: 4)
            Text("−" + Money.s(e.amount))
                .font(.footnote.weight(.bold))
                .monospacedDigit()
                .foregroundStyle(Theme.coral)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 9)
        .background(Theme.controlFillSoft, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .stroke(Theme.controlFill, lineWidth: 1)
        )
    }
}

// MARK: - 6-period expense bar chart (Swift Charts)

struct ExpenseBarChartView: View {
    let buckets: [ExpenseBucket]

    private var labels: [String] { buckets.map { $0.label } }

    private var yHigh: Double {
        let high = buckets.map { $0.total }.max() ?? 0
        return high > 0 ? high : 1
    }

    var body: some View {
        Chart {
            ForEach(buckets) { b in
                BarMark(x: .value("周期", b.label), y: .value("支出", b.total))
                    .foregroundStyle(b.isCurrent ? Theme.coral : Theme.coral2.opacity(0.6))
                    .cornerRadius(4)
            }
        }
        .chartXScale(domain: labels)
        .chartYScale(domain: 0...yHigh)
        .chartXAxis {
            AxisMarks(values: .automatic) { value in
                AxisValueLabel {
                    if let s = value.as(String.self) {
                        Text(s)
                            .font(.caption2)
                            .foregroundStyle(s == labels.last ? Theme.coral : Theme.subtext)
                    }
                }
            }
        }
        .chartYAxis {
            AxisMarks(position: .leading, values: .automatic(desiredCount: 4)) { value in
                AxisGridLine().foregroundStyle(Theme.chartGrid)
                AxisValueLabel {
                    if let v = value.as(Double.self) {
                        Text(Money.shortNum(v)).font(.caption2).foregroundStyle(Theme.subtext)
                    }
                }
            }
        }
        .frame(height: 190)
    }
}

// MARK: - Category breakdown (expense)

struct ExpenseCategoryView: View {
    let rows: [ExpenseCategoryStat]
    let total: Double
    let count: Int

    private let colors: [Color] = [
        Theme.coral, Theme.gold, Theme.sky,
        Theme.chartRose, Theme.chartLavender,
        Theme.chartSage, Theme.chartPeach
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(rows.indices, id: \.self) { idx in
                let row = rows[idx]
                VStack(alignment: .leading, spacing: 5) {
                    HStack {
                        Text(LedgerExpenseCats.icon(row.name) + " " + row.name)
                            .font(.footnote.weight(.medium))
                            .foregroundStyle(Theme.text)
                        Spacer()
                        Text(Money.s(row.amount) + " · " + pctText(row.pct))
                            .font(.caption2)
                            .monospacedDigit()
                            .foregroundStyle(Theme.subtext)
                    }
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Theme.barTrack)
                            Capsule()
                                .fill(colors[idx % colors.count])
                                .frame(width: (row.pct.isFinite ? max(0, min(1, row.pct / 100)) : 0) * geo.size.width)
                        }
                    }
                    .frame(height: 8)
                }
            }
            Text("支出合计 " + Money.s(total) + " · 共 \(count) 笔")
                .font(.caption2)
                .foregroundStyle(Theme.subtext)
        }
    }

    private func pctText(_ p: Double) -> String {
        let safe = p.isFinite ? min(99999, max(-99999, p)) : 0
        let r = (safe * 10).rounded() / 10
        if r == r.rounded() { return String(Int(r)) + "%" }
        return String(format: "%.1f%%", r)
    }
}

// MARK: - Necessity stacked bar + lines

struct NecessityBreakdownView: View {
    let analysis: ExpenseAnalysis

    private var items: [(key: String, label: String, color: Color)] {
        [
            ("need", LedgerExpenseCats.necessityLabel("need"), Theme.need),
            ("flex", LedgerExpenseCats.necessityLabel("flex"), Theme.flex),
            ("want", LedgerExpenseCats.necessityLabel("want"), Theme.want)
        ]
    }

    private func amount(_ key: String) -> Double {
        key == "need" ? analysis.needAmount : (key == "flex" ? analysis.flexAmount : analysis.wantAmount)
    }

    private func pct(_ key: String) -> Double {
        key == "need" ? analysis.needPct : (key == "flex" ? analysis.flexPct : analysis.wantPct)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            GeometryReader { geo in
                HStack(spacing: 0) {
                    ForEach(items, id: \.key) { it in
                        let rawP = pct(it.key)
                        let p = rawP.isFinite ? max(0, min(100, rawP)) : 0
                        Rectangle()
                            .fill(it.color)
                            .frame(width: geo.size.width * CGFloat(p / 100))
                    }
                }
                .background(Theme.barTrack)
                .clipShape(Capsule())
            }
            .frame(height: 12)

            VStack(spacing: 9) {
                ForEach(items, id: \.key) { it in
                    HStack(spacing: 8) {
                        Circle().fill(it.color).frame(width: 9, height: 9)
                        Text(it.label)
                            .font(.caption)
                            .foregroundStyle(Theme.subtext)
                        Spacer()
                        Text(Money.s(amount(it.key)))
                            .font(.caption.weight(.bold))
                            .monospacedDigit()
                            .foregroundStyle(Theme.text)
                        Text(pctText(pct(it.key)))
                            .font(.caption2)
                            .monospacedDigit()
                            .foregroundStyle(Theme.subtext)
                            .frame(width: 46, alignment: .trailing)
                    }
                }
            }
        }
    }

    private func pctText(_ p: Double) -> String {
        let safe = p.isFinite ? min(99999, max(-99999, p)) : 0
        let r = (safe * 10).rounded() / 10
        if r == r.rounded() { return String(Int(r)) + "%" }
        return String(format: "%.1f%%", r)
    }
}

// MARK: - Expense editor sheet

struct ExpenseEditorView: View {
    @EnvironmentObject private var store: Store
    @Environment(\.dismiss) private var dismiss
    let expense: Expense

    @State private var amountText = ""
    @State private var category = "其他"
    @State private var necessity = "flex"
    @State private var date = Date()
    @State private var note = ""
    @State private var loaded = false
    @State private var isLoading = false
    @State private var showDeleteConfirm = false

    var body: some View {
        NavigationStack {
            Form {
                Section("支出") {
                    TextField("金额", text: $amountText)
                        .keyboardType(.decimalPad)
                    Picker("分类", selection: $category) {
                        ForEach(LedgerExpenseCats.categories, id: \.self) { c in
                            Text(c).tag(c)
                        }
                    }
                    .onChange(of: category) { newValue in
                        // load() 回填分类时不要把手动设置的属性覆盖成默认值
                        guard !isLoading else { return }
                        necessity = LedgerExpenseCats.defaultNecessity(newValue)
                    }
                    Picker("属性", selection: $necessity) {
                        ForEach(LedgerExpenseCats.necessityKeys, id: \.self) { k in
                            Text(LedgerExpenseCats.necessityLabel(k)).tag(k)
                        }
                    }
                    DatePicker("日期", selection: $date, in: ...Date(), displayedComponents: .date)
                        .environment(\.locale, Locale(identifier: "zh_CN"))
                    TextField("备注", text: $note)
                        .onChange(of: note) { newValue in
                            if newValue.count > 30 { note = String(newValue.prefix(30)) }
                        }
                }
                Section {
                    Button("删除这笔支出", role: .destructive) {
                        showDeleteConfirm = true
                    }
                } footer: {
                    Text("换分类会自动带出默认属性，仍可手动改选。删除后 5 秒内可在底部点「撤回」恢复。")
                }
            }
            .navigationTitle("编辑支出")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                        .foregroundStyle(Theme.mint)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") { save() }
                        .foregroundStyle(Theme.mint)
                }
            }
            .onAppear { load() }
            .confirmationDialog("删除这笔支出？", isPresented: $showDeleteConfirm, titleVisibility: .visible) {
                Button("删除", role: .destructive) {
                    store.deleteExpense(expense.id)
                    dismiss()
                }
                Button("取消", role: .cancel) {}
            } message: {
                Text("删除后 5 秒内可以在底部点「撤回」恢复。")
            }
        }
        .appTheme()
    }

    private func load() {
        guard !loaded else { return }
        loaded = true
        isLoading = true
        amountText = Money.plain(expense.amount)
        category = expense.category
        necessity = expense.necessity
        date = DayDate.parse(expense.date) ?? Date()
        note = expense.note
        DispatchQueue.main.async { isLoading = false }
    }

    private func save() {
        let amt = Double(amountText.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0
        guard amt.isFinite, amt >= 0.01, amt <= Money.maxAmount else {
            store.showToast("金额要在 ¥0.01 到一万亿之间")
            return
        }
        var e = expense
        e.amount = Money.round2(amt)
        e.category = category
        e.necessity = necessity
        e.date = DayDate.string(from: date)
        e.note = String(note.trimmingCharacters(in: .whitespacesAndNewlines).prefix(30))
        store.updateExpense(e)
        dismiss()
    }
}

// MARK: - Monthly budget editor sheet

struct BudgetEditorView: View {
    @EnvironmentObject private var store: Store
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var loaded = false

    var body: some View {
        NavigationStack {
            Form {
                Section("每月支出预算（元）") {
                    TextField("例如：5000", text: $text)
                        .keyboardType(.decimalPad)
                }
                Section {
                    Text("只用来在「统计 → 花钱」里显示进度和剩余额度，不会限制你记账；留空保存就是取消预算。")
                        .font(.caption)
                        .foregroundStyle(Theme.subtext)
                }
            }
            .navigationTitle("每月支出预算")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                        .foregroundStyle(Theme.mint)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") { save() }
                        .foregroundStyle(Theme.mint)
                }
            }
            .onAppear {
                guard !loaded else { return }
                loaded = true
                if let b = store.state.monthlyExpenseBudget, b > 0 {
                    text = Money.plain(b)
                }
            }
        }
        .appTheme()
    }

    private func save() {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.isEmpty {
            store.setMonthlyExpenseBudget(nil)
            dismiss()
            return
        }
        guard let v = Double(t), v.isFinite, v >= 0.01, v <= Money.maxAmount else {
            store.showToast("预算要在 ¥0.01 到一万亿之间")
            return
        }
        store.setMonthlyExpenseBudget(v)
        dismiss()
    }
}

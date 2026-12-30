# 存钱小账本（iOS / iPadOS v2.4.9）

SwiftUI + Swift Charts 写的存钱小账本，iPhone 与 iPad 通用（iOS 16.0 及以上），零第三方依赖。

## v2.4.9 新增（奶油鼠尾草 × 深松绿视觉升级 + 表盘刻度圆环 + 键盘弹出顶部遮挡修复）

参考用户挑选的「深松绿刻度圆环」UI 风格做的双端视觉升级，功能与数据格式不变，不回退 v2.4.8 / v2.4.7 / v2.4.6 / v2.4.5 / v2.4.4 / v2.4.3 / v2.4.2 任何修复、流畅度优化与审计修复；`.github/workflows/ios.yml` 与 `sim-test.yml` 未改动。

- **克制的奶油鼠尾草 × 深松绿 × 暖橘配色**：白天画布改 `#F6F7F4`（底部 `#EDF0EA`），卡片纯白 `#FFFFFF` + 1px 极细深松绿描边（`#0F3D31` 7%），主色 `#0F3D31` / `#0E7C5A`，暖橘 `#EE7B3C` 作花钱与点缀；夜间保留深曜石松绿画布 `#08100E`（底部 `#0B1512`）、卡片 `#101B18`、翡翠松绿主色与柔和暖铜琥珀花钱色，不刺眼、不霓虹。背景微光收敛为两层克制的鼠尾草绿 / 暖橘径向渐变。
- **「全部目标加起来」主卡**：白天改深松绿渐变（`#0F3D31 → #0E4E3E → #0E6349 → #0E7C5A`）+ 克制的白色柔高光边；夜间深翡翠松绿渐变，与右侧花钱卡保持 1:1 明暗体量。
- **「本月花出」卡**：白天从桃橙渐变改为纯白卡片 + 极淡暖橘微光 + 暖橘数字与细橘边；夜间暖铜琥珀深卡（`#241B16 → #1B1614 → #101B18`）。
- **表盘刻度圆环（`GoalRingView` 重写）**：外圈 60 根刻度（每 5 根一根加长主刻度，已走过部分随进度染成目标强调色），圆环进度弧 9pt 圆帽平滑填充 + 发光圆角端点圆点（白描边 + 柔光晕），居中显示大号等宽粗体百分比 + 「已存 ¥x」+「/ ¥目标」目标读数（仍可点圆环切换已存 / 还差 / 预计达成）。全部用 `Canvas` + 少量形状，一次栅格化，零阴影模糊堆砌。
- **原生数值滚动过渡**：主卡总额、本月花出、本周花出、圆环百分比 / 已存 / 还差、目标「还差 ¥x」、里程碑差额、每日 / 每周 / 每月 / 预计达成四格、统计卡数字等关键数字加 `.contentTransition(.numericText())` + 统一弹性曲线（`.spring(response: 0.34, dampingFraction: 0.86)`，iOS 16 自动回退）；圆环弧与端点用 `.spring(response: 0.6, dampingFraction: 0.86)`。
- **触感胶囊与控件**：选中的分段 / 标签 / 快捷金额 / 目标切换胶囊改为实心深松绿（花钱语境为实心暖橘）+ 白色图标文字；次级胶囊改为轻透鼠尾草灰底 + 1px 细描边；`alwaysTint` 语义胶囊（按计划 / 零钱凑整 / 语音记账 / 放进冷静池）为柔和语义色；主按钮改为深松绿实心渐变（取出暖棕、花钱暖橘）；Milestone 完成圆点、确认按钮等白字对比度同步修正（`onAccent` 日间白 / 夜间深墨动态）。系统原生 Liquid Glass 底栏保持不变（仅全局 tint 改成新深松绿），iOS 16–25 悬浮底栏与 iPad 侧边栏选中项同步为深松绿实心胶囊。
- **修复键盘弹出后内容撞状态栏 / 灵动岛**：点「记一笔」或小组件深链自动聚焦金额框、键盘把 ScrollView 顶上去时，iOS 26 的 `.scrollEdgeEffectStyle(.soft)` 不激活，圆环与文字直接盖在时间与灵动岛上（v2.4.7 / v2.4.8 模拟器截图 `06-add-save.png` 可见）。新增 `HomeTopScrim`：通过滚动偏移哨兵 + 键盘通知判断「已滚过顶部或键盘弹出」时淡入一层与画布同色（白天 `#F6F7F4` / 夜间 `#08100E`）的安全区柔边遮罩，静止在顶部时完全透明无缝（不会再出现 v2.4.2 的硬边白条）。
- **小组件**：保持现有结构，主题色与夜间卡面底同步到新配色。
- **版本与发布**：主 App 与 `SavingLedgerWidget` 均升至 `MARKETING_VERSION = 2.4.9`、`CURRENT_PROJECT_VERSION = 20`；`Store.appVersionText` 兜底、「我的 → 关于」说明与本 README 同步更新；自动发布 Release `v2.4.9`。

## v2.4.8 新增（目标卡标题行整宽 + 铅笔编辑按钮 + 「还剩 N 天」）

- 目标卡标题行（图标 + 名称 / 日期）独占整卡宽度，编辑改为紧凑的铅笔图标胶囊按钮，修复目标名称与日期被截断；日期改为「2027/06/30 · 还剩 182 天」。
- **版本与发布**：主 App 与 `SavingLedgerWidget` 升至 `MARKETING_VERSION = 2.4.8`、`CURRENT_PROJECT_VERSION = 19`；Release `v2.4.8`。

## v2.4.7 新增（合入 PR #2 CSV 导出公式注入边界 + PR #3 编辑记录余额校验）

合入外部 AI 提的两份 PR（PR #2、PR #3），功能与数据格式不变，不回退 v2.4.6 / v2.4.5 / v2.4.4 / v2.4.3 / v2.4.2 任何修复与视觉改动；`.github/workflows/ios.yml` 未改动。

- **编辑记录时检查目标余额（PR #3）**：`Store.updateRecord` 改为返回 `Bool`（`@discardableResult`）。把存入改成取出、把金额改大、或把记录换到另一个目标时，若改完后原目标或新目标的余额变成负数且比改之前更负，就拒绝保存并提示「改完后「…」会变成负数，请先调整金额或类型」；已经为负的旧数据照常可编辑（口径与 `addRecord` 的取出限制一致）。`RecordEditorView.save()` 只在保存成功时才 `dismiss()`；因为编辑页是独立 sheet，根视图的 Toast 会被盖住，拒绝原因改为直接显示在编辑页表单里（金额超范围也一样）。
- **CSV 导出防公式注入边界（PR #2）**：抽出 `CSVSanitizer.swift`（加入 `project.yml` 主 App target，并附 `ci/CSVSanitizerTests.swift` 可 `swiftc` 跑的轻量单测；未改 workflow，单测不在 Actions 里跑，本地验证命令：`swiftc CSVSanitizer.swift ci/CSVSanitizerTests.swift -o /tmp/csv-test && /tmp/csv-test`），`Store.csvCell` 委托 `CSVSanitizer.cell`。以 `=` `+` `-` `@`、全角 `＝` `＋` `－` `＠`、Tab / CR / LF 开头，以及前导空白后接公式标记的单元格，都会先加 `'` 文本前缀，再做逗号 / 引号 / 换行的 CSV 转义。
- **版本与发布**：主 App 与 `SavingLedgerWidget` 均升至 `MARKETING_VERSION = 2.4.7`、`CURRENT_PROJECT_VERSION = 18`；`Store.appVersionText` 兜底、「我的 → 关于」说明与本 README 同步更新；自动发布 Release `v2.4.7`。网页端无需改动。

## v2.4.6 新增（「挑战 → 我的」切页流畅补丁）

按 iPhone 真机反馈「挑战点到我的，系统卡顿」做的极小精准流畅度补丁，功能与数据格式不变，不回退 v2.4.5 / v2.4.4 / v2.4.3 / v2.4.2 任何修复与视觉改动。

- **「我的」首帧不再二次整页重绘（核心根因）**：`SettingsView` 原先 `.onAppear { loadQuick() }` 会在切入「我的」的第一帧把 `@State quickTexts` 回写一遍，触发 8 张卡片整体二次重排，恰好撞上底栏液态玻璃切换动画。现在快捷金额改为 `quickDraft: [String]?`（`nil` 时直接读 `store.state.settings.quick` 派生展示），首次出现零 State 写入，只有用户真正编辑 / 添加 / 删除时才有本地草稿，保存成功后清空草稿跟随 store。
- **数据卡零 UserDefaults 同步读取**：`dataCard` 原先每次 `body` 求值都同步调 `UserDefaults.standard.object(forKey: corruptKey)` 与 `store.hasSnapshot(preimportKey / beforeClearKey)`。现在 `Store` 新增 `@Published private(set) var hasCorruptData / hasPreimportSnapshot / hasBeforeClearSnapshot` 三个轻量布尔缓存，只在启动、确认导入、清空、恢复快照时由 `refreshSnapshotFlags()` 刷新，渲染路径直接读布尔值。`firstRecordDateText` 也由整表排序改为 `.min()`。
- **本月支出预算复用 Store 统计 + 周期区间按天缓存**：`budgetCard` 不再每次 `body` 自己跑 `ExpenseAnalytics.period(scope: "month")` + `inRange` + `sum`，改读 `store.monthExpenseNow`；`ExpenseAnalytics.period(scope:now:)` 增加按 `scope + 当天日期` 的线程安全缓存（最多 32 条），切页 / 输入时不再反复跑 DateFormatter 与日历计算。
- **目标列表只排序一次**：`mainGoals` / `restGoals` 原先在 `goalCard` 内反复调用 `sortedGoals`（一次求值里排序 5～6 次），现在 `goalCard` 局部一次取 `all = sortedGoals` 再分成进行中 / 已完成暂停两组；「N 个进行中」直接用同一份数据计数。
- **关于页长更新日志默认折叠**：`aboutCard` 之前把 v2.4.5 → v2.3.1 约 4 千多字的更新日志放在一段常显 `Text` 里，每次切页 / 输入快捷金额都要整段重排。现在只常显侧载说明、数据提示与 v2.4.6 短说明，历史更新收进「查看历史版本更新（v2.4.5 及更早）」按钮，展开才求值排版。
- **弹窗修饰符就近挂载**：5 个 `.sheet`、`.fileExporter` / `.fileImporter`、`.confirmationDialog`、删除告警原先全部叠在 `SettingsView` 根 ScrollView 上；现在分别挂到对应的 `weeklyReviewCard` / `goalCard` / `budgetCard` / `backupCard` / `dataCard`（导入确认 `pendingImport` 留在根部），根视图挂载负担更轻，iOS 16+ 弹窗能力不变。
- **挑战页 365 格 / 52 周每帧一次预算（核心根因）**：`ChallengeView.day365Card` 原先每个格子都调 `store.isDayDone(n)`（3 次）与 `store.todayPick`（每次内部 `DayDate.todayStr()` 都跑一遍 `DateFormatter`，365 格一帧就是 365 次日期格式化），`store.daysDone` / `weeksDone` 也被统计、进度条、重置提示反复 map + sort。现在 `day365Card` / `week52Card` 各自一次算好 `Set<Int>` 完成集合、总额、剩余与当日抽中数（`todayPick` 一帧只查一次），365/52 个格子、无障碍标签与进度条直接读这些局部值；空状态 `syncRangeTexts()` 值没变就不写 `@State`，不再触发多余二次渲染。
- **iOS 26+ 底栏切换不重建 4 棵 NavigationStack**：`LiquidGlassTabRoot` 的 4 个 `Tab` 内容改由无属性壳视图 `HomeTabRoot / StatsTabRoot / ChallengeTabRoot / SettingsTabRoot` 承载，TabView 因选中项变化重新求值内容闭包时，非当前 Tab 的结构完全相同可直接跳过；不给 `NavigationStack` 叠额外 `.background` 或重复 `.toolbar` 修饰符（仅 `HomeTabRoot` 保留 Home 原有的 `.toolbarBackground(.hidden, for: .navigationBar)`）。
- **容器样式核实**：`.card()` 走 `LedgerGlassPanelModifier`（纯色/半透填充 + 1px 描边，无阴影、无模糊、无 `.glassEffect`），无需再改。
- **版本与发布**：主 App 与 `SavingLedgerWidget` 均升至 `MARKETING_VERSION = 2.4.6`、`CURRENT_PROJECT_VERSION = 17`；`Store.appVersionText` 兜底、「我的 → 关于」说明与本 README 同步更新；自动发布 Release `v2.4.6`。网页端无需改动。

## v2.4.5 新增（合入 PR #1 全量审计修复 + v2.4.4 夜间精修与双卡等高）

把 PR #1（`fix/audit-v2.4.2`）的审计修复无损并入 v2.4.4 的夜间精修，两边改动全部保留。

### 审计修复（原 PR #1）

- **数据安全**：进后台落盘与小组件快照改为走串行队列同步写完，修复旧快照覆盖新账、小组件停留在旧账的竞态；损坏/语义无效的 v2 数据不再在启动时被空状态覆盖；超大金额（1e308 等）不再溢出成 inf 导致静默落盘失败与空备份，金额统一夹到一万亿以内；导入/清空前快照在「我的 → 数据」里可直接恢复，导入只有记录没有目标时自动建目标收养。
- **记账正确性**：语音「5万块 / 5万5千块 / 2.5万块 / 一点五万」金额解析修正；显式日期支持年份、未来日期自动回退去年、无效日期不再把数字当金额；目标接力结转在新目标创建时才从旧目标扣溢出，不再重复计入总额；已归档目标不能再被定投/冷静池/记账记入；定投改周期后本期不再重复到期；支出编辑器不再覆盖手动设置的属性；未来日期记录不计入本周/本月与节奏 ETA。
- **其他**：目标编辑可取消截止日期、普通编辑不清免打扰；深链记账清旧草稿并在 iOS 16–25/iPad 正确聚焦金额框；365 天格子改为可访问按钮；小组件跨月自动归零本月花出、应用固定外观；语音识别强制端侧（与「不上传语音」文案一致）并防回调重复；CSV 防公式注入；CI 增加 pull_request 触发，PR 先编译验证再合并。
- **复核追加**：语音长链金额（「5万5千5百块」）整段解析、未来日期统计口径补齐、损坏数据启动提示与副本导出、快照恢复二次确认、小组件内容未变不重复刷新且跨天/跨月自动归零、深链聚焦不再回总览弹键盘、语音取消后回调不串话。

### 夜间精修 + 顶部双卡严格等高（原 v2.4.4）

按 iPhone 真机暗色截图做的两处精准修复，功能与数据格式不变（白天模式维持原样）：

- **左右两张 Hero 卡片严格等高 + 「本月 +¥X」不折行**：`HomeView` 的两处双卡 `HStack` 加 `.fixedSize(horizontal: false, vertical: true)`，左右两张卡都加 `.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)` 并让渐变背景撑满高度，任何字号 / 数字长度下左右底边严格齐平；卡片内部底部元素用 `Spacer(minLength: 6)` 对齐底边。主卡底部的 `本月 +¥X` 与 `🔥 连续 N 天` 胶囊改为 `ViewThatFits` 三档单行布局（标准字号 → 紧凑字号 → 10pt 极紧凑 + `minimumScaleFactor(0.75)` 兜底），全部 `.lineLimit(1)` + `.fixedSize(horizontal: true, vertical: false)`，彻底根绝「本月」/「+¥213」上下折两行的丑样。
- **夜间模式质感精修（仅调 dark 分支）**：
  - 左卡「全部目标加起来」夜间从偏亮的薄荷绿改为深邃暗翡翠-松绿渐变 `#0F5A45 → #0B3632 → #0D232A`，配柔和薄荷绿细高光描边 `#34D399` 0.32、大数字 `#F4FFF9`、标题柔薄荷 `#A7F3D0`、胶囊底色 `black 0.28` + 薄荷浅绿文字；顶部径向高光收敛为 `#34D399` 0.12，保留翡翠主角辨识度又不再刺眼。
  - 右卡「本月花出」夜间微调为更暖的铜琥珀渐变 `#38231B → #24191D → #171822`，描边 `#FB923C` 0.28，主数字 `#FDBA74`、入口 `#FB923C`，与左卡明暗体量 1:1 平衡。
  - 目标卡与卡片底夜间统一为干净的 `#131B29` 搭配 `white 0.08` 细腻白边；4 格指标条 `metricStripFill` 夜间微提亮至 `white 0.065`；小组件夜间背景同步收敛到 `#131B29` 底。
  - 「轻松休息中」蓝色胶囊夜间改用更实的蓝底（`#60A5FA` 0.24）+ 更亮的冰蓝文字 `#BFDBFE` + 更清晰的蓝色描边（0.55），一眼看清；其它暗色小胶囊与本周回顾卡保持清爽柔和的低对比描边。
- **版本与发布**：主 App 与 `SavingLedgerWidget` 均升至 `MARKETING_VERSION = 2.4.5`、`CURRENT_PROJECT_VERSION = 16`；`Store.appVersionText` 兜底、「我的 → 关于」说明与本 README 同步更新；自动发布 Release `v2.4.5`。网页端无需改动。

## v2.4.3 新增（去顶部白条）

按 iPhone 真机截图（iOS 27.3.1）做的极小精准补丁，功能与数据格式不变：

- **抹掉状态栏下方那条横白条**：v2.4.2 的 `TopSafeAreaMask` 先在状态栏下方铺了一块**不透明、硬边**的 `Theme.bgTop` 纯色矩形（62pt 高），而 `BackgroundView` 顶部是带薄荷 / 天蓝径向渐变的底色——两者之间出现一道明显的水平色块接缝，静止在顶部时也会盖住「总览」大标题。
- **iOS 26+ 改用系统原生软边缘效果**：`HomeView` 的 `ScrollView` 改用 `.scrollEdgeEffectStyle(.soft, for: .top)`（并 `.scrollEdgeEffectHidden(false, for: .top)`）——静止在顶部时 100% 透明、状态栏与渐变背景浑然一体；向上滚动时内容滚到时间 / 灵动岛下方由系统自然柔和模糊渐隐。不再挂任何自绘遮罩。
- **iOS 16–25 回退为平滑透明渐变**：`TopSafeAreaMask` 重写为一条与 `BackgroundView` 顶部主色完全一致（`Theme.bgTop`）的 `LinearGradient`，从屏幕最顶端 `opacity(0.92)` 丝滑衰减到 `opacity(0)`（中途 0.58 处 0.52），高度 = 顶部安全区 + 28pt，向上平移安全区高度以从状态栏背后就开始衰减，`.allowsHitTesting(false)`，不再使用纯白硬边矩形。
- **其它页面不动**：`StatsView`、`ChallengeView`、`SettingsView` 仍走系统导航栏背景，未改动。
- **版本与发布**：主 App 与 `SavingLedgerWidget` 均升至 `MARKETING_VERSION = 2.4.3`、`CURRENT_PROJECT_VERSION = 14`；`Store.appVersionText` 兜底、「我的 → 关于」说明与 `README` 同步更新；自动发布 Release `v2.4.3`。网页端无需改动。

## v2.4.2 新增（满帧根治 + 顶部状态栏遮罩修复）

根据 iPhone（iOS 27.3.1）真机 92 秒录屏实测（平均 29.1fps）做的帧率根治与显示 Bug 修复，功能与数据格式不变：

- **彻底去掉「玻璃套玻璃」的 .glassEffect 离屏开销（核心根因）**：「记一笔花钱」一屏曾同时存在玻璃大卡片 + 24+ 个实时折射的 `.glassEffect(.regular.interactive())` 胶囊，GPU 每帧重复多层玻璃采样，全站 29fps 发粘、滑动掉帧。v2.4.2 起**只保留系统原生 Liquid Glass `TabView` 底栏**（`LiquidGlassTabRoot` 不动），让它继续保持 iOS 26/27 最丝滑的原生玻璃；`LedgerGlassPanelModifier`、`CardModifier`、`TintedCardModifier`、`StatCard` 等所有卡片全部去掉 `.glassEffect()`，改为零 GPU 离屏开销的干净高质感半透 / 实色卡片——白天 `Color.white 0.92`、夜间 `#141C2B`，配 1px 极轻描边（白天黑 0.06 / 夜间白 0.08），带主题色的卡片叠一层很轻的语义色渐变；`LedgerGlassChipModifier`、`GlassChipButtonStyle` 全部胶囊 / 按钮去掉 `.glassEffect` 与 `GlassEffectContainer`，改为轻量微透 `Capsule()` 填充 + 1px 描边，按压即时 `opacity(0.84)` / 极轻 `scale(0.96)`（0.05s，点击延迟为零）；`GlassGroup` 退化为透传分组；`ToastHost` 改用轻薄实色胶囊。保留翡翠-薄荷 Hero「全部目标加起来」与桃橙「本月花出」两张渐变主卡。
- **修复顶部内容滚动撞进时间 / 灵动岛**：v2.4.1 隐藏导航栏后，向上滚动的内容会直接穿到状态栏下面与时间 / 灵动岛叠在一起。现在 `HomeView` 的 `ScrollView` 顶部加一层随浅色 / 深色主题变化的 `TopSafeAreaMask`（盖住状态栏安全区 + 12pt 柔和淡出，纯色零离屏开销），滚上去的卡片干净地收进遮罩；`StatsView` / `ChallengeView` / `SettingsView` 去掉 `.toolbarBackground(.hidden)`，滚到顶部时由系统原生导航栏提供背景，不再与标题撞车。
- **挑战页网格轻量化核实**：52 周与 365 天网格均为 `LazyVGrid`，每格保持最轻量的纯色 `RoundedRectangle` + `Text`（无阴影 / 无模糊），切到挑战页零顿挫。
- **流水筛选菜单与「记一笔」表单**：`Menu` 保持系统原生样式（无自绘大阴影）；`RecordFormCard` 继续只观察独立的 `RecordFormState`，点金额输入 / 快捷金额 / 分类不触发 `HomeView` 其它区块重绘。
- **版本与发布**：主 App 与 `SavingLedgerWidget` 均升至 `MARKETING_VERSION = 2.4.2`、`CURRENT_PROJECT_VERSION = 13`；`Store.appVersionText` 兜底、「我的 → 关于」说明与 `README` 同步更新；自动发布 Release `v2.4.2`。网页端无需改动。

## v2.4.1 新增（真机截图玻璃精修）

按 iPhone 真机截图（iOS 27.3.1）做的 4 处视觉精修，功能与数据格式不变：

- **玻璃卡片去掉多余描边**：`LedgerGlassPanelModifier`、`CardModifier`、`TintedCardModifier`、`StatCard` 等走 `.glassEffect()` 的卡片不再叠加任何手写 `.overlay(...stroke...)` 描边，让原生液态玻璃的高光 / 折射边缘单独呈现；「全部目标加起来」翡翠 Hero 与「本月花出」桃橙卡在 iOS 26+ 也去掉原本的彩色硬描边，改为极克制的 `Color.white.opacity(0.28)` 柔高光边（低版本回退保留原样）。
- **目标圆环修复裁切 + 指标条提亮**：`GoalRingView` 的轨道圆与进度圆按 `r = size/2 - 8` 内缩 8pt，与 25/50/75/100 刻度点、光晕端点同心；圆环 ZStack 四周各留 8pt（栅格画布 138 → 154pt）再 `.drawingGroup()`，0% 时正上方（12 点）的进度起点圆帽不再被 half-cut；圆环下方 4 格指标条（每天 / 每周 / 每月 / 预计达成）底改为 `Theme.metricStripFill`（白天 `white 0.55`、夜间 `white 0.06`）清亮微透白玻璃感。
- **目标卡排版精简**：日期一行显示为 `2027/12/31 · 367 天`（`.lineLimit(1)` + `.minimumScaleFactor(0.85)`）；「编辑」按钮改为 13pt semibold、横向 12、最小高 36 的紧凑胶囊。
- **首屏上方留白收紧**：`HomeView` 隐藏系统大标题导航栏（`.toolbar(.hidden, for: .navigationBar)`），把「总览」大标题放进 ScrollView 内容顶部（`.largeTitle.bold`，仍遵守顶部安全区，不贴撞灵动岛 / 刘海），首屏可多露出下方卡片。
- **版本与发布**：主 App 与 `SavingLedgerWidget` 均升至 `MARKETING_VERSION = 2.4.1`、`CURRENT_PROJECT_VERSION = 12`；`Store.appVersionText` 兜底、「我的 → 关于」说明与 `README` 同步更新；自动发布 Release `v2.4.1`。网页端无需改动。

## v2.4.0 新增（原生 Liquid Glass 液态玻璃版）

基于 Xcode 26 / iOS 26.5 SDK 编译（GitHub Actions `macos-26`），仍保持 `MinimumOSVersion = 16.0`；所有 Liquid Glass API 均用 `if #available(iOS 26.0, *)` 保护，iOS 16–25 自动回退到原有样式。

- **iPhone 底部导航换回系统原生 Liquid Glass `TabView`**：iOS 26+ 直接用 `TabView(selection:)` + `Tab(value:content:label:)`（总览 / 统计 / 挑战 / 我的，`Label(title, systemImage:)`），不隐藏系统 tabBar、不再自绘 `FloatingTabBar`；由系统渲染真正的 GPU 原生悬浮液态玻璃胶囊 TabBar（光学折射、水滴滑块、物理回弹、120fps）。底部安全区与 TabBar 留白交给系统 `TabView` 自己管理；`ToastHost` 仍留出 88pt 底部间距浮在 TabBar 上方。iOS 16–25 回退分支保留 `ZStack { switch tab }` 按需单页挂载 + `FloatingTabBar`，并去掉 `matchedGeometryEffect` 滑块，改为轻量条件胶囊高亮。
- **玻璃胶囊芯片（`.ledgerGlassChip`）**：新增 `LedgerGlassChipModifier`（`Theme.swift`）。iOS 26+ 用 `.glassEffect(.regular.tint(...).interactive(), in: Capsule())`，未选中为通透 `.regular.interactive()`、选中态带轻盈主题色 tint，自带 iOS 26/27 原生按压波纹高光与回弹；低版本回退到轻渐变 + 细边胶囊。已应用到：快捷金额（¥10 / ¥50 / ¥100 / ¥500 及花钱快捷金额）、「按计划 / 零钱凑整」、分类胶囊、存入/取出/花钱三段切换、统计页存钱/花钱子标签、挑战页挑战/定投计划/冷静池切换、花钱统计按周/按月与周期胶囊、目标切换 chips 与「＋ 新目标」、目标卡「编辑 / 调整计划 / 歇一会儿 / 开始节奏 / 重新启程」、语音记账按钮、本周回顾选项与建议按钮、冷静池小时按钮与「还是买了」/删除按钮、外观切换按钮。
- **零卡顿点击**：新增 `GlassChipButtonStyle`，iOS 26+ 交给 `.interactive()` 玻璃自带原生按压反馈，不再叠加自定义缩放动画；低版本保持 0.07s 轻弹。点击快捷金额直接写 `form.draft.amount` / `form.expenseDraft.amount`，无额外动画阻塞。
- **原生玻璃卡片层次（克制）**：保留 v2.3.3 翡翠-薄荷「全部目标加起来」Hero 主卡与桃橙「本月花出」渐变主卡作为视觉锚点；常规卡片（`CardModifier`）、跟随主题色的目标卡 / 周回顾 / 温和恢复 / 到期计划卡（`TintedCardModifier`）、统计卡（`StatCard`）、`ToastHost`、定投计划 / 冷静池入口卡在 iOS 26+ 改用 `.glassEffect(.regular, in: RoundedRectangle(cornerRadius: 22, style: .continuous))`（带轻 tint 的辅助卡用 `.regular.tint(...)`）；相邻玻璃元素（快捷按钮行、分段切换、目标 chips、目标卡操作行、入口卡、本周回顾选项等）用 `GlassGroup`（`GlassEffectContainer`）打包共享采样。白天通透清澈、夜间深邃微光，全部为系统 GPU 原生材质，未手写 `.ultraThinMaterial` 或大半径 `.shadow`。
- **版本与小组件**：主 App 与 `SavingLedgerWidget` 均升至 `MARKETING_VERSION = 2.4.0`、`CURRENT_PROJECT_VERSION = 11`；小组件保持现有 `WidgetBackdrop` 主题渐变 + 进度环（WidgetKit 对 `.glassEffect` 支持有限，优先保证编译与显示稳定）。`SidebarView` / 「我的」关于说明 / `README` 同步更新。
- **Xcode 26 编译兼容**：修正 `ExpenseView.swift` 确认弹窗文案在 Xcode 26.6 下类型检查超时的问题（拆出 `transferDialogMessage` 等字符串计算属性）。
- 数据格式、深链 `savingledger://`、App Group 快照、44pt 热区与所有既有功能保持不变。

## v2.3.5 新增（根治滑动与记账卡顿）

- **按需单页挂载**：`CompactRootView` 不再用 `TabView` 常驻 4 页（Home / Stats 的 Swift Charts / Challenge 的 365 天网格 / Settings 四棵树同时在内存里），改成 `ZStack { switch tab }` 只挂载当前显示的那一页；底栏仍用 `.safeAreaInset(edge: .bottom)` + `FloatingTabBar`。各页加 `.toolbarBackground(.hidden, for: .navigationBar)`。
- **滚动列表去离屏阴影**：`CardModifier` / `TintedCardModifier` / `StatCard` / `ToastHost` 以及花钱卡、目标 emoji、两个提交按钮、流水行图标、定投/冷静池入口卡、圆环进度弧与端点全部去掉 `.shadow`；层次改用更清晰的渐变卡面 + 高光/彩色细描边（`cardStroke`、`cardHighlight` 提亮）。全屏只保留 Hero 主卡与 `FloatingTabBar` 两处轻阴影。`GoalRingView` 的装饰圆环加 `.drawingGroup(opaque: false)`（只包圆环不含中心文字）。
- **记账表单状态隔离**：新增 `RecordFormState: ObservableObject`（`recordMode` / `draft` / `expenseDraft`），`Store` 改为通过计算属性读写同一份数据；`RecordFormCard` 只观察 `form`，敲金额、写备注、点快捷金额/分类/属性时只有这张表单卡重算，不再带动 Hero、目标圆环、里程碑、流水列表。Store 方法签名不变。
- **列表分页**：`LedgerCardView` 与 `ExpenseStatsView.expenseListCard` 改用 `LazyVStack` + 首屏 30 条 + 「展开更多（还有 N 条）」，搜索/筛选切换时回到 30 条。
- **落盘不阻塞主线程**：去抖到点后的 `flushPendingSync()` 改为投递到 `Store.ioQueue` 后台串行队列写盘；只有进后台 / 失活时传 `blocking: true` 同步写完。`Haptics` 确认复用静态发生器、无每次 `.prepare()`。
- **手势排查**：全仓没有挂在 `ScrollView` 上的收键盘 `onTapGesture`；仅剩金额输入框容器与 365 天格子上的局部 `onTapGesture`，不包裹任何 Button，不构成双击等待竞争。

## v2.3.4 新增（流畅度专项）

- **悬浮底栏去实时模糊**：iPhone 底部胶囊栏去掉 `.ultraThinMaterial` 与 `radius: 18` 大阴影，改用高不透明度渐变底（白天 / 夜间各一套）+ `radius: 8 / y: 3` 轻阴影；选中项改用 `matchedGeometryEffect` 胶囊滑块 + `.spring(response: 0.22, dampingFraction: 0.86)`，点击零延迟切换，触觉反馈照旧。
- **全局阴影收紧**：`CardModifier` / `TintedCardModifier` / `StatCard` / `ToastHost` 与主卡、提交按钮、消费图标等重阴影统一收到 `radius: 6~8 / y: 3~4`，夜间阴影透明度从 0.42 降到 0.30；保留 v2.3.3 的彩色渐变卡面与细描边层次。
- **背景静态化**：`BackgroundView` 五层渐变加 `.drawingGroup(opaque: true)`，滚动 / 切页不再逐帧重绘。
- **写盘与小组件快照异步去抖**：`Store.state` 变化后合并 200ms 再在后台串行队列（`ioQueue`）做 `JSONEncoder` + `UserDefaults` 写入；App 进后台 / 失活时 `flushPendingSync()` 立即同步落盘。`syncWidgetSnapshot()` 改为 0.5s 尾去抖 + 后台队列写 App Group 快照并 `WidgetCenter.shared.reloadAllTimelines()`。
- **触觉反馈复用**：`Haptics` 改为静态复用的 `UIImpactFeedbackGenerator` / `UINotificationFeedbackGenerator` / `UISelectionFeedbackGenerator`，不再每次点击新建。
- **按压反馈更干脆**：`PressButtonStyle` 动画收紧到 0.07s / opacity 0.86。
- **渲染减负**：`DayDate.calendar` 共享给 `Store` / `StatsView` / `ExpenseView` / `ISODate`，不再每次渲染新建 `Calendar`；目标卡每帧只算一次 `etaText`；统计页三张卡各自只算一次数据；流水分组只算一次；小组件金额 `NumberFormatter` 静态缓存。
- 数据格式、深链 `savingledger://`、App Group 快照、44pt 热区与所有既有功能保持不变。

## v2.3.3 新增

- **视觉与质感翻新（与网页版 v2.3.3 同一套方向）**：
  - **彩色渐变主角卡**：「全部目标加起来」主卡改为翡翠-薄荷渐变，白字高对比，带径向高光与柔和彩色投影；「本月花出」卡片改为暖桃橙-珊瑚渐变卡面（夜间为暖色深蓝灰玻璃），数字用鲜明珊瑚橙强调，有月度预算时显示微进度条。
  - **跟随主题色的圆环卡**：目标卡换成 `tintedCard` 主题色柔和渐变铺底与光晕；圆环轨道加粗到 11pt，进度弧改为双色渐变 Stroke，端点加发光圆点 + 光晕，中心数字更大、百分比做成小胶囊。
  - **去硬边、用淡色块和阴影拉出层次**：白天底色 `#F5F7FC` + 纯白卡片柔和大圆角投影；夜间底色 `#080D18` + `#131C2E` / `#111827` 深蓝灰玻璃卡 + 顶部微高光边框；统计卡、分析卡、到期卡、温和恢复卡、周回顾卡都升级为对应语义色的渐变铺底。
  - **语义入口卡**：定投计划（暖琥珀淡底）、冷静池（冰蓝淡底）、本周回顾（淡紫↔翡翠柔和渐变）并带彩色图标小徽章。
  - **彩色圆角图标徽章**：流水行（存入薄荷渐变 / 取出珊瑚渐变）、消费记录图标、目标切换芯片、分类胶囊都换成彩色淡底 / 渐变圆角小徽章与小图标。
  - **更有立体感的主按钮**：存入 / 取出 / 记下花钱提交按钮改为主题双色渐变 + 柔和彩色投影，按下轻缩放回弹（`PressButtonStyle`）。
  - **悬浮磨砂玻璃胶囊底栏（iPhone）**：`CompactRootView` 隐藏系统 TabBar，改用 `.safeAreaInset(edge: .bottom)` + `.ultraThinMaterial` 悬浮胶囊栏，选中项带淡色胶囊高亮与彩色图标；iPad 保持侧边栏布局。
  - **桌面小组件同步提亮**：`SavingLedgerWidget` 小号 / 中号背景改为跟随目标 `accent` 的柔和主题渐变（浅色主题淡色、深色深蓝灰玻璃）与径向高光，进度环加粗并改用双色渐变 Stroke + 发光端点圆点。
- 数据格式、深链 `savingledger://`、App Group 快照、44pt 热区与所有既有功能保持不变。

## v2.3.2 新增

- **桌面小组件（WidgetKit）**：新增扩展目标 `SavingLedgerWidget`（Bundle ID `com.zhaohantao.savingledger.widget`，中文名「存钱小组件」）。
  - **小号（systemSmall）**：当前目标进度圆环 + 百分比 + 已存金额 + 目标名 / emoji + 状态文字（节奏刚好 / 轻松休息中），主题色点缀，点整块打开 App。
  - **中号（systemMedium）**：左侧当前目标进度环与名称，右侧「本月花出」（有预算时带进度条）、「全部已存」与「🔥 连续存钱天数」，底部两个胶囊按钮「＋ 记存钱」「－ 记花钱」（iOS 17+ 用 `Link` 直达，iOS 16 整块打开 App）。
  - **锁屏小组件（iOS 16+）**：`accessoryCircular` 进度环与 `accessoryRectangular` 目标名 + 已存 / 目标 + 状态。
  - 适配 iOS 16 / 17+：`.containerBackground(for: .widget)` 用 `#available(iOS 17.0, *)` 条件包裹，iOS 16 退回 `.background` 并自加 14pt 内边距；支持浅色 / 深色，并跟随 App 内「跟随系统 / 白天 / 夜间」设置。
- **共享数据快照（App Group `group.com.zhaohantao.savingledger`）**：主 App 在每次 `store.state` 变化（`persist()`：存钱 / 取出 / 花钱、切目标、改目标、导入、清空）、进入前台与切换外观时，把当前目标名 / emoji / 主题色 / 已存 / 目标 / 百分比 / 状态文字、全部已存、本月花出、本月预算、连续存钱天数、外观模式、更新时间戳写成 `widget-snapshot.json`（同时写进 App Group 容器文件与 `UserDefaults(suiteName:)`），并调用 `WidgetCenter.shared.reloadAllTimelines()`。
- **健壮兜底**：容器或 `UserDefaults(suiteName:)` 为 `nil` 时 `WidgetSharedStore.save/load` 安静失败，主 App 不崩溃；小组件读不到快照时显示占位进度环 + 「打开 App 同步数据」（中号还会提示检查 App Group）。若 App Group 没开，重签时个把「打开 App 同步数据」或小组件不刷新属于预期现象。
- **深链直达**：主 App `Info.plist` 注册 URL Scheme `savingledger`，`ContentView.onOpenURL` 接住：`savingledger://home`、`savingledger://add?mode=save`（也支持 `out` / `expense`）、`savingledger://stats?section=save|expense`；`add` 会切回总览、切到对应记账模式并自动聚焦金额框。
- **点击热区修复（双端）**：总览「全部目标加起来」与「本月花出」两张卡片整块改为 `Button` + `contentShape(RoundedRectangle)`（点卡片任意位置进对应统计页）；「存入 | 取出 | 花钱」三段切换、统计页「💰 存钱 | 💸 花钱」子标签、「按周 / 按月」、语音 / 快捷金额 / 分类胶囊、必要度三档、提交按钮、金额输入框与备注框全部补上 `.contentShape(Rectangle())` 与 `frame(minHeight: 44)`（提交 52pt），并换成带轻按压反馈的 `PressButtonStyle`；金额框整行可点即聚焦数字键盘。

### 付费证书 / 轻松签签名提示（App Group）

- 两个 target 都带了 `.entitlements`：`SavingLedger.entitlements` 与 `SavingLedgerWidget/SavingLedgerWidget.entitlements`，均声明 `com.apple.security.application-groups = [group.com.zhaohantao.savingledger]`。
- 用轻松签 / 付费个人或企业证书签名时，请保留或重新勾选 **App Group**，并确认主 App 与小组件两个 App ID（`com.zhaohantao.savingledger` 与 `com.zhaohantao.savingledger.widget`）使用同一个 App Group `group.com.zhaohantao.savingledger`；小组件扩展必须存在，否则主 App 里的小组件不会出现在桌面选择列表。
- 免费 Apple ID 自签（AltStore / SideStore）：多一个扩展占 1 个 App ID，且可能拿不到 App Group；能装上时小组件会显示「打开 App 同步数据」，但不影响主 App 功能。
- GitHub Actions 的 `CODE_SIGNING_ALLOWED=NO` 不签名也不会执行授权文件处理，`CODE_SIGN_ENTITLEMENTS` 只是写进工程。

## v2.3.1 新增

- **外观模式**：新增「跟随系统 / 白天 / 夜间」三档外观（存到 `@AppStorage` 的 `saving-ledger-theme`，默认跟随系统）；「我的」页顶部有三段选择器和轻量的太阳 / 月亮循环切换按钮。整套界面颜色改为动态语义色，白天模式为浅灰白底 + 纯白卡片 + 深石板文字，5 种目标主题色也各自适配高对比浅色版本。
- **暂停到期自动恢复**：加载、进入前台和渲染前自动把已过期的 `paused` / `pausedUntil` 恢复为 `active`，并清理过期的 `snoozeUntil`，不再一直卡在「轻松休息中」。
- **口径统一**：免打扰截止日改为 `>=`（与暂停一致），截止日当天仍保持免打扰。
- **圆环无障碍**：圆环按钮的 VoiceOver 标签动态拼入当前显示的「已存 / 还差 / 预计达成」数值，并补充切换提示。

## v2.3 新增

- **存钱节奏与目标罐**：每个目标支持 `rhythm`（`weekly` 按周 / `payday` 发薪日 / `flexible` 随缘灵活）、`rhythmAmount`、`status`（`active` / `paused` / `completed`）、`pausedUntil`、`snoozeUntil`、`role`（`goal` / `emergency` 备用金）、`accent`（薄荷 / 天蓝 / 琥珀 / 紫罗兰 / 珊瑚 5 种主题色）。目标编辑页可选主题色、存钱节奏、每次计划存多少、目标金额快捷下调（−10% / −20%）、「暂时歇一会儿」暂停开关。
- **圆环 Hero 卡（Apple Fitness 风格）**：当前目标卡改为圆弧进度环 + 进度光点 + 25% / 50% / 75% / 100% 刻度点，点击圆环在「已存 / 还差 / 预计达成」间切换；进度变化带 spring 动画与触觉反馈；主题色注入卡片光晕。每天 / 每周 / 每月 / 预计达成收拢为一行指标条。下方保留小里程碑。节奏状态胶囊（「节奏刚好」「轻松休息中」「随时能接上」「备用金守护中」），暂停或完成后卡片柔和不刺眼。
- **温和恢复（Gentler Streak 式）**：灵活计划 >14 天、按周 >10 天、发薪日 >35 天没存入，或有逾期定投未确认时，总览出现柔和天蓝小卡「最近忙也没关系，随时能接上。」，三个轻按钮「调整计划 / 下周再开始 / 这次先跳过」；跳过静默 7 天，暂停期间不催。
- **可跳过的轻量周回顾**：每周最多出现一次（`weeklyReview.lastWeek` 记录 ISO 周），显示本周存入几笔、花出多少，问一句「这周存钱感觉怎么样？」（😌 很轻松 / 😮‍💨 有点吃力 / 🫠 没顾上），答完给出可一键生效的建议（保持现状 / 调低 15% 或 20% / 滑块微调 / 下周再开始 / 暂停一周）并直接写回目标计划。右上角可跳过；「我的」页也可手动打开本周回顾。
- **达标 100% 出口**：目标达成后庆祝并弹出三个出口：「留作备用金」（`role: emergency`）、「接力新目标」（多存零头结转到新目标初始金额，旧目标标记完成）、「先歇会儿」（`status: completed`，收起进度压力）。
- **调计划滑块**：拖动圆角滑块实时调整目标金额或节奏金额，实时显示新目标金额与新预计达成日、每周轻松 / 多存多少；「我的」页可查看已完成 / 暂停的目标并重新启用。
- **2 秒快记**：记账卡在快捷金额旁新增「按计划 ¥X」（当前目标设了节奏金额时）与「零钱凑整」一键填入胶囊。
- **触觉反馈**：存入成功、切换圆环视图、切换节奏或滑块档位、达成 100%、保存新计划均有 `UIImpactFeedbackGenerator` / `UINotificationFeedbackGenerator` 轻触觉。
- **数据兼容**：`saving-ledger-v2` 目标新增上述可选 / 带默认值字段，顶层新增 `weeklyReview`；与 `saving-ledger-web` v2.3 备份逐字互通，读取 v2.2 / v2.1 / v2.0 老数据或导入老备份时自动补默认值。

## v2.2 新增

- **日常支出记账**：总览记账卡片改为「存入 | 取出 | 花钱」三段切换。花钱表单支持快捷金额（¥20 / ¥50 / ¥100 / ¥200）、9 个内置分类（餐饮、房租/房贷、通勤/交通、日常购物、育儿/家庭、订阅/娱乐、医疗/健康、社交/人情、其他）、属性三档（必花·刚需 / 弹性·可控 / 可省·想要，选分类自动带出默认属性，可一键改选）、日期补记与备注。支出单独存于 `expenses`，**不混入存钱目标总额 / 净存入计算**，目标进度、挑战完全不受影响。
- **语音记账（纯原生）**：使用 Apple 原生 `Speech`（`SFSpeechRecognizer` 中文 zh-CN）+ `AVAudioEngine` + `AVAudioSession`，零第三方依赖；也提供一行文字输入兜底。本地中文自然语言解析器（`VoiceLedgerParser`）支持阿拉伯数字与中文口语数字（`三十五块五`、`一百二`、`两千八` 等）、今天/昨天/前天/N 天前/M月D日、存入/取出/支出切换、按关键词匹配分类与属性。识别完成后先显示**预览条**（如“支出 ¥35 · 餐饮 · 可省 · 今天 · 喝奶茶”）并回填表单，点「确认记账」才入账，也可点「改一改」修改后再存。拒绝授权或不支持时优雅降级为文字输入。
- **每周 / 每月花钱统计**：统计页顶部新增「存钱 | 花钱」子标签。花钱页可切换「按周 / 按月」与「本期 / 近 6 期」，显示本期支出、笔数、日均、与上期环比差额与涨跌幅、同期存钱净额对比；设置每月支出预算后显示进度条、剩余额度或超支提示；Swift Charts 近 6 周 / 近 6 个月柱状图、分类占比条形图、刚需/弹性/可省三档堆叠占比条。
- **哪笔钱可以花，哪笔钱可以省**：基于当前周期支出数据本地规则分析——刚需必花（主要分类与金额）、弹性可选（占比最高分类 + 同名备注或分类 ≥3 次的高频消费）、建议优先省（金额最高的 Top 3 单笔），并估算可省项砍一半/全部「可多存 ¥A ～ ¥B，按当前存钱节奏还能提前约 N 天达成目标」。支持「放进冷静池」（生成 24 小时冷静项）与「把省下的转存目标」（转一半 / 全转，记一笔「省下消费」存入）。无支出时有空状态引导与「记第一笔花钱」按钮。
- **支出明细**：按本周 / 本月 / 全部查看，按日期分组，点任意一笔可编辑或删除（删除后 5 秒内可在底部点「撤回」恢复）。
- **预算与导出**：我的页新增「每月支出预算」卡片；JSON 备份和导入保留 `expenses` 与 `monthlyExpenseBudget`；新增「导出支出 CSV 表格」（日期、分类、属性、金额、备注），存钱 CSV 保持原字段不变。
- **数据兼容**：`saving-ledger-v2` 顶层新增可选数组 `expenses`（每项含 `id / amount / category / necessity / date / note / createdAt`）与可选数字 `monthlyExpenseBudget`，字段名与 `saving-ledger-web` v2.2 逐字一致；读取 v2.1 / v2.0 老数据或导入老备份时缺失字段自动补齐为空数组 / 不设预算，不会丢数据。
- **权限配置**：`Info.plist` 已声明 `NSMicrophoneUsageDescription` 与 `NSSpeechRecognitionUsageDescription`（`project.yml` 的 `info.properties` 同步声明）。

## v2.1 新增

- **周期定投计划**：按「每周几」或「每月 1–28 日」设固定存钱计划，关联目标、金额和分类。到日子会在总览顶部出现待确认卡片，点「确认已存」自动记一笔存入并标记本期已完成，也可以「跳过本期」；支持新建、编辑、暂停/启用、删除，只做提醒 + 一键记账，不会自动扣款。
- **24 小时冷静池**：想买的东西填名称、价格、冷静时长（12 / 24 / 72 小时，默认 24）和转存目标，卡片实时倒计时；「忍住了，转存」生成一笔「省下消费」存入（备注 `冷静池省下：xxx`），「还是买了」只记录决定不记支出账，顶部累计「忍住已省下」总额。
- **小里程碑**：当前目标进度卡里按 10% / 25% / 50% / 75% / 100% 显示小里程碑，已达成的打勾，并提示「距离下一个小里程碑还差 ¥X」。
- **数据兼容**：`saving-ledger-v2` 顶层新增可选数组 `recurringPlans` 与 `cooldownItems`，字段名与 `saving-ledger-web` v2.1 完全一致；读取 v2.0 老数据或导入老备份时缺失的字段自动按空数组补齐，不会丢数据。

## v2 功能

- **总览**：全部目标合计、本月净存入、连续存钱天数；目标切换条、目标进度、剩余天数、每天/每周/每月需存金额、预计达成日期、小里程碑；记一笔（存入/取出、快捷金额、分类、日期补记、备注）；按月分组流水，支持搜索、按类型/目标筛选，点记录编辑，删除后 5 秒内可撤回；目标达成有庆祝动效。
- **统计**：本月净存入、本周存入、连续存钱天数、累计记录、当前目标预计达成 5 张指标卡；Swift Charts 近 6 个月「存入 vs 净存入」柱状图与累计存钱曲线；分类构成横条。
- **挑战**：52 周存钱法（¥10–¥520，共 ¥13,780）交互格子、365 天存钱法（可配置抽取范围 + 每日随机抽取 + 365 格进度）；「打卡自动记一笔存入」开关两处共用，取消打卡会同时移除关联记录；存钱方法卡片 + 今日一句。挑战页顶部可切换「挑战 / 定投计划 / 冷静池」。
- **我的**：新建/编辑/归档/恢复/删除/重置目标，自定义快捷金额（最多 6 个），JSON 备份导出/导入（支持本 App、网页版 v2.1 / v2 及 v1 旧格式，导入先校验并确认覆盖），CSV 导出（UTF-8 BOM），二次确认清空数据。
- **iPad 适配**：iPad 上自动切换为侧边栏 + 详情布局、两栏卡片（总览、统计、挑战、我的），限制最大阅读宽度；iPhone 上保持底部标签栏单列布局。Info.plist 已声明 iPad 四方向支持与文件共享。

## 数据兼容与迁移

- v1（`saving-ledger-state-v1`，UserDefaults JSON）首次启动自动迁移到 v2（`saving-ledger-v2`），目标、初始金额、每笔记录原样保留；v1 键不删除，留作退路。
- v2 数据格式与 `saving-ledger-web` v2 一致：`goals / activeGoalId / records / settings / challenges / meta`，v2.1 增加 `recurringPlans / cooldownItems`，v2.2 增加 `expenses / monthlyExpenseBudget`，v2.3 增加目标节奏 / 主题色字段与 `weeklyReview`；JSON 导出包为 `{ app, version, exportedAt, data }`，可以在网页版与 iOS 之间互相导入。
- v2.0 数据（缺少 `recurringPlans / cooldownItems`）读取时用 `decodeIfPresent` / 默认值补齐为空数组，老数据原样保留。
- v2 数据读取失败时会先把原文另存到 `saving-ledger-v2-corrupt`，再回退到 v1 或默认值，不会静默丢数据。
- 导入前会自动把当前数据另存到 `saving-ledger-v2-preimport`；清空数据前另存到 `saving-ledger-v2-last-before-clear`。

## 自动打包与发布（GitHub Actions）

推送到 `main`（或推送 `v*` 标签）后，Actions 会在 macOS 环境里用 XcodeGen + xcodebuild 编译未签名包，并：

1. 打包 `SavingLedger.ipa`，上传为 Actions 产物 `SavingLedger-ipa`（zip）；
2. 读取 `project.yml` 里的 `MARKETING_VERSION`，自动创建/更新 GitHub Release（当前版本标签 `v2.4.9`），把 `SavingLedger.ipa` 直接挂到 Releases 页面，点开即可下载。

`.github/workflows/ios.yml` 已包含 `permissions: contents: write` 与 `softprops/action-gh-release@v2`，推送 `main` 后无需手动挂载附件；`ci/ios-workflow-v2.yml` 仅为同内容参考副本。

## 安装到 iPhone / iPad

1. 打开仓库 Releases 页面，下载最新版的 `SavingLedger.ipa`（或到 Actions 运行页 Artifacts 下载 `SavingLedger-ipa` 再解压）。
2. 用你自己的签名工具（轻松签、AltStore、SideStore 等）对 ipa 签名。
3. 签名后安装到 iPhone 或 iPad。首次打开如提示「未受信任的开发者」，到「设置 → 通用 → VPN 与设备管理」里信任证书。
4. 数据只保存在本机（UserDefaults），不自动同步 iCloud；换设备或删 App 前先在「我的 → 备份与导出」导出 JSON 备份。

Bundle ID 是 `com.zhaohantao.savingledger`（小组件扩展 `com.zhaohantao.savingledger.widget`），显示名「存钱」，版本 2.4.9 (20)。

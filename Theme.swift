import SwiftUI
import UIKit

// MARK: - v2.4.3 顶部滚动边缘（柔和渐隐，不再画硬边白条）

/// v2.4.3：iOS 16–25 的顶部渐隐回退层（iOS 26+ 改用系统原生 `.scrollEdgeEffectStyle(.soft, for: .top)`，不挂这层）。
/// v2.4.2 曾在状态栏下方铺一块不透明的硬边纯色矩形，与 BackgroundView 顶部的薄荷 / 天蓝径向渐变之间
/// 出现一条明显的横白条接缝，还会盖住「总览」大标题。
/// v2.4.3 起不再画纯色矩形：只用一条与背景顶部主色（Theme.bgTop）完全一致的平滑 LinearGradient，
/// 从屏幕最顶端 opacity(0.92) 丝滑衰减到 opacity(0)，高度覆盖顶部安全区 + 28pt，静止时与背景柔和衔接，
/// 向上滚动时内容在状态栏下方自然淡出，不硬撞时间 / 灵动岛。
struct TopSafeAreaMask: View {
    var body: some View {
        GeometryReader { geo in
            let topInset = max(geo.safeAreaInsets.top, 0)
            LinearGradient(
                stops: [
                    .init(color: Theme.bgTop.opacity(0.92), location: 0.0),
                    .init(color: Theme.bgTop.opacity(0.52), location: 0.58),
                    .init(color: Theme.bgTop.opacity(0.0), location: 1.0)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(height: topInset + 28)
            .frame(maxWidth: .infinity)
            // GeometryReader 的内容从安全区顶开始排版：向上平移安全区高度，
            // 让渐变从屏幕最顶端（状态栏背后）就开始衰减，而不是在 17:55 下方才冒出来。
            .offset(y: -topInset)
        }
        .allowsHitTesting(false)
    }
}

extension View {
    /// v2.4.3：HomeView（隐藏导航栏）的顶部滚动边缘效果。
    /// - iOS 26+：系统原生 `.scrollEdgeEffectStyle(.soft, for: .top)`——静止在顶部时 100% 透明无缝，
    ///   内容滚到状态栏 / 灵动岛下方时由系统自然柔和模糊渐隐；
    /// - iOS 16–25：叠加一条平滑透明的 `TopSafeAreaMask` 渐变（不再有硬边纯色矩形）。
    @ViewBuilder
    func homeTopScrollEdgeEffect() -> some View {
        if #available(iOS 26.0, *) {
            self
                .scrollEdgeEffectStyle(.soft, for: .top)
                .scrollEdgeEffectHidden(false, for: .top)
        } else {
            self.overlay(alignment: .top) { TopSafeAreaMask() }
        }
    }
}

// MARK: - App appearance mode (v2.3.1)

enum AppThemeMode: String, CaseIterable, Identifiable {
    case system, light, dark

    var id: String { rawValue }

    var label: String {
        switch self {
        case .system: return "跟随系统"
        case .light: return "白天"
        case .dark: return "夜间"
        }
    }

    var icon: String {
        switch self {
        case .system: return "circle.lefthalf.filled"
        case .light: return "sun.max.fill"
        case .dark: return "moon.fill"
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

// MARK: - Theme (semantic light / dark palette)

enum Theme {
    private static func dyn(_ light: UInt32, _ dark: UInt32) -> Color {
        Color(UIColor { traits in
            UIColor(hex: traits.userInterfaceStyle == .dark ? dark : light, alpha: 1)
        })
    }

    private static func dyn(_ light: UInt32, _ dark: UInt32, lightAlpha: CGFloat, darkAlpha: CGFloat) -> Color {
        Color(UIColor { traits in
            let isDark = traits.userInterfaceStyle == .dark
            return UIColor(hex: isDark ? dark : light, alpha: isDark ? darkAlpha : lightAlpha)
        })
    }

    // Backgrounds & surfaces
    static let bgTop = dyn(0xF5F7FC, 0x080D18)
    static let bgBottom = dyn(0xEDF2FA, 0x0B1324)
    static let surface = dyn(0xFFFFFF, 0x111827)
    static let surface2 = dyn(0xEEF3FA, 0x131C2E)
    static let cardFill = dyn(0xFFFFFF, 0x131C2E)
    static let cardFill2 = dyn(0xFFFFFF, 0x111827)
    // v2.3.5：去掉滚动列表里所有离屏阴影后，靠更清晰的高光/描边层次衬出立体感
    static let cardStroke = dyn(0x0F172A, 0xFFFFFF, lightAlpha: 0.09, darkAlpha: 0.15)
    static let cardHighlight = dyn(0xFFFFFF, 0xFFFFFF, lightAlpha: 0.0, darkAlpha: 0.24)
    static let stroke = dyn(0x0F172A, 0xFFFFFF, lightAlpha: 0.06, darkAlpha: 0.09)
    static let barTrack = dyn(0x0F172A, 0xFFFFFF, lightAlpha: 0.07, darkAlpha: 0.09)
    static let ringTrack = dyn(0x0F172A, 0xFFFFFF, lightAlpha: 0.09, darkAlpha: 0.10)
    static let ringTick = dyn(0x0F172A, 0xFFFFFF, lightAlpha: 0.20, darkAlpha: 0.24)
    static let chartGrid = dyn(0x0F172A, 0xFFFFFF, lightAlpha: 0.14, darkAlpha: 0.10)
    // v2.3.4：柔影更克制（减少 GPU 离屏合成面积），层次主要靠渐变与细描边
    static let shadowColor = dyn(0x0F172A, 0x000000, lightAlpha: 0.10, darkAlpha: 0.30)
    // v2.3.4：悬浮底栏改用高不透明度渐变底（替代实时 .ultraThinMaterial）
    static let tabBarTop = dyn(0xFBFDFF, 0x1A2640)
    static let tabBarBottom = dyn(0xF1F6FD, 0x101A2C)

    // v2.3.3 视觉升级：渐变主卡 / 花钱卡 / 语义入口
    // v2.4.4：夜间精修（仅调 dark 分支，白天维持原样）
    // 左卡「全部目标加起来」夜间从亮薄荷改为深邃暗翡翠-松绿（#0F5A45 → #0B3632 → #0D232A），不刺眼
    static let heroA = dyn(0x064E3B, 0x0F5A45)
    static let heroB = dyn(0x047857, 0x0C473C)
    static let heroC = dyn(0x059669, 0x0B3632)
    static let heroD = dyn(0x10B981, 0x0D232A)
    // 夜间主卡顶部径向高光收敛为柔和的薄荷微光；白天仍是白色 0.30 高光
    static let heroSheen = dyn(0xFFFFFF, 0x34D399, lightAlpha: 0.30, darkAlpha: 0.12)
    static let heroTitle = dyn(0xFFFFFF, 0xA7F3D0, lightAlpha: 0.88, darkAlpha: 0.88)
    static let heroNumber = dyn(0xFFFFFF, 0xF4FFF9)
    static let heroCapsuleFill = dyn(0x032018, 0x000000, lightAlpha: 0.40, darkAlpha: 0.28)
    static let heroCapsuleStroke = dyn(0xFFFFFF, 0x34D399, lightAlpha: 0.26, darkAlpha: 0.24)
    static let heroCapsuleText = dyn(0xFFFFFF, 0xA7F3D0)
    // 右卡「本月花出」夜间微调为暖铜琥珀（#38231B → #24191D → #171822），与左卡明暗体量 1:1
    static let spendBgTop = dyn(0xFFE7CF, 0x38231B)
    static let spendBgMid = dyn(0xFFDEDA, 0x24191D)
    static let spendBgBottom = dyn(0xFFF1DE, 0x171822)
    static let spendLabel = dyn(0x9A3412, 0xFFD3B0)
    static let spendTotal = dyn(0xC2410C, 0xFDBA74)
    static let spendLink = dyn(0xB93D0C, 0xFB923C)
    static let amberCardTop = dyn(0xFFF4D8, 0x3A2C14)
    static let amberCardBottom = dyn(0xFFE7C2, 0x131C2E)
    static let iceCardTop = dyn(0xE6F3FF, 0x16293F)
    static let iceCardBottom = dyn(0xDCEBFF, 0x131C2E)
    static let violetCardTop = dyn(0xFBF8FF, 0x2B2145)
    static let violetCardBottom = dyn(0xF0FBF6, 0x131C2E)

    // Controls & translucent fills
    static let controlFill = dyn(0x0F172A, 0xFFFFFF, lightAlpha: 0.05, darkAlpha: 0.06)
    static let controlFillSoft = dyn(0x0F172A, 0xFFFFFF, lightAlpha: 0.035, darkAlpha: 0.035)
    static let controlFillStrong = dyn(0x0F172A, 0xFFFFFF, lightAlpha: 0.08, darkAlpha: 0.10)
    static let insetFill = dyn(0x0F172A, 0x000000, lightAlpha: 0.045, darkAlpha: 0.20)
    // v2.4.1：目标卡 4 格指标条改用清亮的微透白玻璃底（白天微透白 / 夜间极淡白）
    // v2.4.4：夜间微微提亮至 white 0.065，让数字块和底卡区分更明晰
    static let metricStripFill = dyn(0xFFFFFF, 0xFFFFFF, lightAlpha: 0.55, darkAlpha: 0.065)
    static let inputFill = dyn(0x0F172A, 0x000000, lightAlpha: 0.04, darkAlpha: 0.25)
    static let selectionRing = dyn(0x0F172A, 0xFFFFFF)
    static let toastBg = dyn(0xFFFFFF, 0x0A1C15, lightAlpha: 0.98, darkAlpha: 0.96)
    // v2.4.2：干净高质感卡片底与轻描边（零 GPU 离屏）：白天白 0.92 / 夜间 #141C2B
    // v2.4.4：夜间卡面统一收敛到更干净的 #131B29，配 white 0.08 细腻白边
    static let cardPanelFill = dyn(0xFFFFFF, 0x131B29, lightAlpha: 0.92, darkAlpha: 1.0)
    static let cardPanelStroke = dyn(0x000000, 0xFFFFFF, lightAlpha: 0.06, darkAlpha: 0.08)
    static let chipFill = dyn(0x0F172A, 0xFFFFFF, lightAlpha: 0.05, darkAlpha: 0.07)

    // Accents
    static let mint = dyn(0x036B4C, 0x34D399)
    static let mintHi = dyn(0x065F46, 0x6EE7B7)
    static let green = dyn(0x047857, 0x10B981)
    static let gold = dyn(0xA84B08, 0xFBBF24)
    static let goldDeep = dyn(0x92400E, 0xD97706)
    static let out = dyn(0xA8380B, 0xFB923C)
    static let sky = dyn(0x1D4ED8, 0x60A5FA)
    static let violet = dyn(0x6D28D9, 0xA78BFA)
    static let violetText = dyn(0x6D28D9, 0xC4B5FD)
    static let coral = dyn(0xA8380B, 0xFB923C)
    static let coral2 = dyn(0x9A3412, 0xF97316)
    static let need = dyn(0x1D4ED8, 0x60A5FA)
    static let needText = dyn(0x1D4ED8, 0x93C5FD)
    // v2.4.4：夜间「轻松休息中」蓝色胶囊——更亮的冰蓝文字 + 更实的蓝底 + 清晰描边，一眼看清
    static let restPillText = dyn(0x1D4ED8, 0xBFDBFE)
    static let restPillFill = dyn(0x1D4ED8, 0x60A5FA, lightAlpha: 0.12, darkAlpha: 0.24)
    static let restPillStroke = dyn(0x1D4ED8, 0x60A5FA, lightAlpha: 0.35, darkAlpha: 0.55)
    static let flex = dyn(0xA84B08, 0xFBBF24)
    static let want = dyn(0xBE123C, 0xFB7185)
    static let goldText = dyn(0xA84B08, 0xFCD34D)
    static let danger = dyn(0xBE123C, 0xF87171)
    static let chartPeach = dyn(0xB45309, 0xFFB56B)
    static let chartLavender = dyn(0x7C3AED, 0xC9A7FF)
    static let chartSage = dyn(0x15803D, 0xA8E0B0)
    static let chartRose = dyn(0xBE123C, 0xFF9F9F)

    // Text
    static let text = dyn(0x0F172A, 0xF8FAFC)
    static let subtext = dyn(0x475569, 0x94A3B8)
    static let subtext2 = dyn(0x5B6B82, 0x64748B)
    static let onAccent = Color(hex: 0x062018)
    static let onCoralAccent = Color(hex: 0x2A1204)

    static func necessityColor(_ key: String) -> Color {
        if key == "need" { return need }
        if key == "flex" { return flex }
        return want
    }
}

struct AppThemeModifier: ViewModifier {
    @AppStorage("saving-ledger-theme") private var themeSetting = "system"

    private var mode: AppThemeMode {
        AppThemeMode(rawValue: themeSetting) ?? .system
    }

    func body(content: Content) -> some View {
        content.preferredColorScheme(mode.colorScheme)
    }
}

extension View {
    func appTheme() -> some View {
        modifier(AppThemeModifier())
    }
}

extension UIColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        let r = CGFloat((hex >> 16) & 0xff) / 255.0
        let g = CGFloat((hex >> 8) & 0xff) / 255.0
        let b = CGFloat(hex & 0xff) / 255.0
        self.init(red: r, green: g, blue: b, alpha: alpha)
    }
}

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        let r = Double((hex >> 16) & 0xff) / 255.0
        let g = Double((hex >> 8) & 0xff) / 255.0
        let b = Double(hex & 0xff) / 255.0
        self.init(.sRGB, red: r, green: g, blue: b, opacity: opacity)
    }

    init(lightHex: UInt32, darkHex: UInt32, opacity: Double = 1) {
        self.init(UIColor { traits in
            UIColor(hex: traits.userInterfaceStyle == .dark ? darkHex : lightHex, alpha: CGFloat(opacity))
        })
    }
}

struct BackgroundView: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [Theme.bgTop, Theme.bgBottom], startPoint: .top, endPoint: .bottom)
            RadialGradient(colors: [Theme.mint.opacity(0.20), .clear], center: .topLeading, startRadius: 10, endRadius: 460)
            RadialGradient(colors: [Theme.need.opacity(0.11), .clear], center: .topTrailing, startRadius: 10, endRadius: 400)
            RadialGradient(colors: [Theme.violet.opacity(0.07), .clear], center: .trailing, startRadius: 10, endRadius: 360)
            RadialGradient(colors: [Theme.coral.opacity(0.09), .clear], center: .bottom, startRadius: 10, endRadius: 560)
        }
        // v2.3.4：纯装饰渐变一次性栅格化，滚动/切页时不再逐帧重绘
        .drawingGroup(opaque: true)
        .ignoresSafeArea()
    }
}

// MARK: - v2.4.2 lightweight chip / card primitives (零 GPU 离屏，满帧丝滑)
// v2.4.0 曾把卡片和 24+ 个胶囊做成 .glassEffect 液态玻璃，真机录屏实锤：
// 「玻璃套玻璃」让 GPU 每帧重复多层折射采样，全站掉到 ~29fps 发粘。
// v2.4.2 起只保留系统原生 Liquid Glass TabView 底栏，卡片与胶囊全部改为纯色 / 微透平面绘制。

/// 芯片形状（胶囊 / 圆角矩形）。
enum LedgerGlassShape {
    case capsule
    case rounded(CGFloat)

    fileprivate var anyShape: AnyShape {
        switch self {
        case .capsule:
            return AnyShape(Capsule())
        case .rounded(let radius):
            return AnyShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        }
    }
}

/// v2.4.2：统一封装可点击的胶囊芯片（快捷金额、按计划 / 零钱凑整、分类胶囊、目标切换、模式切换等）。
/// 轻量纯色 / 微透 Capsule 填充 + 1px 细描边，零 .glassEffect、零离屏渲染；
/// 按压反馈交给 GlassChipButtonStyle 的即时 opacity / 极轻 scale(0.97)。
struct LedgerGlassChipModifier: ViewModifier {
    var tint: Color
    var isSelected: Bool
    var shape: LedgerGlassShape
    var alwaysTint: Bool
    var interactive: Bool

    private var fill: Color {
        if isSelected { return tint.opacity(0.20) }
        if alwaysTint { return tint.opacity(0.13) }
        return Theme.chipFill
    }

    private var stroke: Color {
        if isSelected { return tint.opacity(0.55) }
        if alwaysTint { return tint.opacity(0.36) }
        return Theme.stroke
    }

    func body(content: Content) -> some View {
        content
            .background(fill, in: shape.anyShape)
            .overlay(shape.anyShape.stroke(stroke, lineWidth: 1))
    }
}

/// v2.4.2：卡片 / 面板（统计卡、常规卡片、入口卡等）。
/// 干净高质感实 / 半透纯色卡片：白天 Color.white 0.92、夜间 #141C2B，配 1px 极轻描边
/// （白天黑 0.06 / 夜间白 0.08），零 .glassEffect、零离屏采样；带 tint 时叠一层很轻的语义色渐变。
struct LedgerGlassPanelModifier: ViewModifier {
    var cornerRadius: CGFloat = 22
    var tint: Color? = nil
    var tintOpacity: Double = 0.20
    var legacyFills: [Color]? = nil
    var legacyStrokes: [Color]? = nil

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
    }

    func body(content: Content) -> some View {
        let corner = shape
        let strength = min(0.24, tintOpacity)
        content
            .background {
                ZStack {
                    corner.fill(Theme.cardPanelFill)
                    if let tint = tint {
                        corner.fill(
                            LinearGradient(colors: [tint.opacity(strength), tint.opacity(strength * 0.12)],
                                           startPoint: .topTrailing, endPoint: .bottomLeading)
                        )
                    }
                }
            }
            .overlay(corner.strokeBorder(Theme.cardPanelStroke, lineWidth: 1))
    }
}

/// v2.4.2：兼容旧调用点的透传分组——不再包 GlassEffectContainer（已无玻璃元素需要共享采样）。
struct GlassGroup<Content: View>: View {
    var spacing: CGFloat
    private let content: Content

    init(spacing: CGFloat = 4, @ViewBuilder content: () -> Content) {
        self.spacing = spacing
        self.content = content()
    }

    var body: some View {
        content
    }
}

/// v2.4.2：芯片按钮的按压反馈（全系统统一）：按下即时 opacity 0.84 + 极轻 scale，0.05s 回弹，无动画阻塞。
struct GlassChipButtonStyle: ButtonStyle {
    var scale: CGFloat = 0.96

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.84 : 1)
            .scaleEffect(configuration.isPressed ? scale : 1)
            .animation(.easeOut(duration: 0.05), value: configuration.isPressed)
    }
}

extension View {
    func ledgerGlassChip(tint: Color = Theme.mint,
                         isSelected: Bool = false,
                         shape: LedgerGlassShape = .capsule,
                         alwaysTint: Bool = false,
                         interactive: Bool = true) -> some View {
        modifier(LedgerGlassChipModifier(tint: tint, isSelected: isSelected, shape: shape, alwaysTint: alwaysTint, interactive: interactive))
    }

    func ledgerGlassPanel(cornerRadius: CGFloat = 22,
                          tint: Color? = nil,
                          tintOpacity: Double = 0.20,
                          legacyFills: [Color]? = nil,
                          legacyStrokes: [Color]? = nil) -> some View {
        modifier(LedgerGlassPanelModifier(cornerRadius: cornerRadius,
                                          tint: tint,
                                          tintOpacity: tintOpacity,
                                          legacyFills: legacyFills,
                                          legacyStrokes: legacyStrokes))
    }
}

struct CardModifier: ViewModifier {
    var padding: CGFloat = 18
    func body(content: Content) -> some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .ledgerGlassPanel(cornerRadius: 22)
            // v2.3.5：卡片不再投阴影（离屏合成掉帧）
            // v2.4.2：改为干净纯色卡片 + 极轻 1px 描边，彻底去掉 .glassEffect 离屏开销
    }
}

/// v2.3.3：跟随主题色的柔和渐变铺底（目标卡、周回顾、冷静池等）
/// v2.4.2：去掉 .glassEffect，改为干净纯色卡片 + 一层很轻的主题色渐变。
struct TintedCardModifier: ViewModifier {
    var tint: Color
    var padding: CGFloat = 18
    var strength: Double = 0.28

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                ZStack {
                    shape.fill(Theme.cardPanelFill)
                    shape.fill(
                        LinearGradient(colors: [tint.opacity(strength * 0.55), tint.opacity(strength * 0.10)],
                                       startPoint: .topTrailing, endPoint: .bottomLeading)
                    )
                }
            }
            .overlay(shape.strokeBorder(Theme.cardPanelStroke, lineWidth: 1))
    }
}

extension View {
    func card(padding: CGFloat = 16) -> some View {
        modifier(CardModifier(padding: padding))
    }

    func tintedCard(tint: Color, padding: CGFloat = 18, strength: Double = 0.28) -> some View {
        modifier(TintedCardModifier(tint: tint, padding: padding, strength: strength))
    }

    func readableWidth(_ width: CGFloat = 1120) -> some View {
        self.frame(maxWidth: width, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .center)
    }
}

// MARK: - Shared small components

struct ProgressBar: View {
    var progress: Double
    var height: CGFloat = 12
    var colors: [Color] = [Theme.green, Theme.mint]

    private var clamped: Double {
        guard progress.isFinite else { return 0 }
        return max(0, min(1, progress))
    }

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Theme.barTrack)
                Capsule()
                    .fill(LinearGradient(colors: colors, startPoint: .leading, endPoint: .trailing))
                    .frame(width: max(0, geo.size.width * clamped))
            }
        }
        .frame(height: height)
    }
}

struct ChipButton: View {
    let title: String
    var icon: String? = nil
    var isOn: Bool = false
    var tint: Color = Theme.mint
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                if let icon = icon {
                    Text(icon).font(.caption)
                }
                Text(title)
                    .font(.footnote.weight(.medium))
                    .lineLimit(1)
            }
            .padding(.horizontal, 12)
            .frame(minHeight: 44)
            .foregroundStyle(isOn ? tint : Theme.text.opacity(0.85))
            .ledgerGlassChip(tint: tint, isSelected: isOn, shape: .capsule)
            .contentShape(Capsule())
        }
        .buttonStyle(GlassChipButtonStyle(scale: 0.96))
    }
}

// MARK: - v2.3.2 Press feedback for custom plain buttons

/// 代替 `.buttonStyle(.plain)`：保留自定义外观，按压时轻弹反馈。
/// v2.3.4：动画收紧到 0.07s，按下即回弹，不再有拖泥带水的迟滞感。
struct PressButtonStyle: ButtonStyle {
    var scale: CGFloat = 0.97
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.86 : 1)
            .scaleEffect(configuration.isPressed ? scale : 1)
            .animation(.easeOut(duration: 0.07), value: configuration.isPressed)
    }
}

/// Simple wrapping layout for category chips.
struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        var totalWidth: CGFloat = 0
        for sub in subviews {
            let size = sub.sizeThatFits(.unspecified)
            if x > 0 && x + size.width > maxWidth {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            x += size.width + spacing
            totalWidth = max(totalWidth, x - spacing)
            rowHeight = max(rowHeight, size.height)
        }
        let height = subviews.isEmpty ? 0 : y + rowHeight
        return CGSize(width: proposal.width ?? totalWidth, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        var y = bounds.minY
        var rowHeight: CGFloat = 0
        for sub in subviews {
            let size = sub.sizeThatFits(.unspecified)
            if x > bounds.minX && x + size.width > bounds.maxX {
                x = bounds.minX
                y += rowHeight + spacing
                rowHeight = 0
            }
            sub.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}

struct StatCard: View {
    let title: String
    let value: String
    let caption: String
    var highlight: Bool = false
    var tint: Color = Theme.mint

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.caption)
                .foregroundStyle(Theme.subtext)
            Text(value)
                .font(.system(size: 22, weight: .heavy, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(highlight ? tint : Theme.text)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(caption)
                .font(.caption2)
                .foregroundStyle(Theme.subtext)
                .lineLimit(2)
                .minimumScaleFactor(0.85)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .ledgerGlassPanel(
            cornerRadius: 22,
            tint: highlight ? tint : nil,
            tintOpacity: 0.22,
            legacyFills: highlight ? [tint.opacity(0.24), Theme.cardFill2] : [Theme.cardFill, Theme.cardFill2],
            legacyStrokes: highlight ? [tint.opacity(0.38), tint.opacity(0.38)] : [Theme.stroke, Theme.stroke]
        )
    }
}

// MARK: - Toast host

struct ToastHost: View {
    @EnvironmentObject private var store: Store
    @Environment(\.horizontalSizeClass) private var hSize

    var body: some View {
        VStack {
            Spacer()
            if let toast = store.toast {
                HStack(spacing: 12) {
                    Text(toast.text)
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(Theme.text)
                        .multilineTextAlignment(.leading)
                    if let label = toast.actionLabel {
                        Button {
                            store.performToastAction()
                        } label: {
                            Text(label)
                                .font(.footnote.weight(.bold))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(Theme.mint.opacity(0.22), in: Capsule())
                                .foregroundStyle(Theme.mint)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                // v2.4.2：Toast 用轻薄实色胶囊，不要实时玻璃
                .background(Theme.toastBg, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(Theme.cardPanelStroke, lineWidth: 1)
                )
                .padding(.horizontal, 20)
                .padding(.bottom, hSize == .regular ? 22 : 88)
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .id(toast.id)
            }
        }
        .animation(.easeInOut(duration: 0.2), value: store.toast?.id)
        .allowsHitTesting(store.toast != nil)
    }
}

// MARK: - Celebration confetti overlay

struct CelebrationHost: View {
    @EnvironmentObject private var store: Store

    var body: some View {
        Group {
            if let name = store.celebrating {
                CelebrationOverlay(name: name)
                    .id(name)
            }
        }
        .allowsHitTesting(false)
    }
}

private struct ConfettiPiece: Identifiable {
    let id: Int
    let x: CGFloat
    let color: Color
    let rotation: Double
    let duration: Double
    let delay: Double
    let scale: CGFloat
}

struct CelebrationOverlay: View {
    let name: String
    @State private var animate = false

    private var palette: [Color] {
        [Theme.mint, Theme.green, Theme.gold, Theme.coral, Theme.sky, Theme.violet]
    }

    private var pieces: [ConfettiPiece] {
        var out: [ConfettiPiece] = []
        // Deterministic pseudo-random layout so the view doesn't reshuffle on redraw.
        var seed: UInt64 = 0x9E3779B97F4A7C15
        func next() -> Double {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            return Double((seed >> 33) & 0xFFFFFF) / Double(0xFFFFFF)
        }
        for i in 0..<30 {
            let x = CGFloat(0.04 + next() * 0.92)
            let color = palette[i % palette.count]
            let rot = next() * 360
            let dur = 1.3 + next() * 1.1
            let delay = next() * 0.25
            let scale = CGFloat(0.7 + next() * 0.6)
            out.append(ConfettiPiece(id: i, x: x, color: color, rotation: rot, duration: dur, delay: delay, scale: scale))
        }
        return out
    }

    var body: some View {
        ZStack {
            GeometryReader { geo in
                ZStack {
                    ForEach(pieces) { p in
                        RoundedRectangle(cornerRadius: 2)
                            .fill(p.color)
                            .frame(width: 8 * p.scale, height: 14 * p.scale)
                            .rotationEffect(.degrees(animate ? p.rotation + 540 : p.rotation))
                            .position(x: geo.size.width * p.x, y: animate ? geo.size.height * 0.92 : -30)
                            .opacity(animate ? 0 : 1)
                            .animation(.easeOut(duration: p.duration).delay(p.delay), value: animate)
                    }
                }
            }
            .ignoresSafeArea()

            VStack(spacing: 6) {
                Text("🎉")
                    .font(.system(size: 52))
                Text("「\(name)」达成啦")
                    .font(.title3.weight(.heavy))
                    .foregroundStyle(Theme.gold)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 22)
                    .padding(.vertical, 14)
                    .background(Theme.toastBg, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .stroke(Theme.gold.opacity(0.5), lineWidth: 1.5)
                    )
            }
            .opacity(animate ? 1 : 0)
            .scaleEffect(animate ? 1 : 0.8)
            .animation(.spring(response: 0.4, dampingFraction: 0.7), value: animate)
        }
        .onAppear { animate = true }
    }
}

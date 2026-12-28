import SwiftUI

// MARK: - Theme (calm deep-emerald / mint dark palette from saving-ledger-web)

enum Theme {
    static let bgTop = Color(hex: 0x0B0F14)
    static let bgBottom = Color(hex: 0x0F141B)
    static let surface = Color(hex: 0x131A22)
    static let surface2 = Color(hex: 0x1A232E)
    static let cardFill = Color(hex: 0x131A22)
    static let cardStroke = Color.white.opacity(0.07)
    static let mint = Color(hex: 0x34D399)
    static let mintHi = Color(hex: 0x6EE7B7)
    static let green = Color(hex: 0x10B981)
    static let gold = Color(hex: 0xFBBF24)
    static let goldDeep = Color(hex: 0xD97706)
    static let out = Color(hex: 0xFB923C)
    static let sky = Color(hex: 0x60A5FA)
    static let coral = Color(hex: 0xFB923C)
    static let coral2 = Color(hex: 0xF97316)
    static let need = Color(hex: 0x60A5FA)
    static let flex = Color(hex: 0xFBBF24)
    static let want = Color(hex: 0xFB7185)
    static let text = Color(hex: 0xF8FAFC)
    static let subtext = Color(hex: 0x94A3B8)
    static let subtext2 = Color(hex: 0x64748B)
    static let barTrack = Color.white.opacity(0.07)
    static let stroke = Color.white.opacity(0.07)

    static func necessityColor(_ key: String) -> Color {
        if key == "need" { return need }
        if key == "flex" { return flex }
        return want
    }
}

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        let r = Double((hex >> 16) & 0xff) / 255.0
        let g = Double((hex >> 8) & 0xff) / 255.0
        let b = Double(hex & 0xff) / 255.0
        self.init(.sRGB, red: r, green: g, blue: b, opacity: opacity)
    }
}

struct BackgroundView: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [Theme.bgTop, Theme.bgBottom], startPoint: .top, endPoint: .bottom)
            RadialGradient(colors: [Theme.mint.opacity(0.12), .clear], center: .topLeading, startRadius: 10, endRadius: 420)
            RadialGradient(colors: [Theme.need.opacity(0.07), .clear], center: .topTrailing, startRadius: 10, endRadius: 380)
            RadialGradient(colors: [Theme.coral.opacity(0.05), .clear], center: .bottom, startRadius: 10, endRadius: 520)
        }
        .ignoresSafeArea()
    }
}

struct CardModifier: ViewModifier {
    var padding: CGFloat = 18
    func body(content: Content) -> some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.cardFill, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .stroke(Theme.stroke, lineWidth: 1)
            )
            .shadow(color: Color.black.opacity(0.28), radius: 18, x: 0, y: 10)
    }
}

extension View {
    func card(padding: CGFloat = 16) -> some View {
        modifier(CardModifier(padding: padding))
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
    var isOn: Bool = false
    var tint: Color = Theme.mint
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.footnote.weight(.medium))
                .lineLimit(1)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(isOn ? tint.opacity(0.22) : Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(isOn ? tint.opacity(0.8) : Theme.stroke, lineWidth: 1)
                )
                .foregroundStyle(isOn ? tint : Theme.text.opacity(0.85))
        }
        .buttonStyle(.plain)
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

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.caption)
                .foregroundStyle(Theme.subtext)
            Text(value)
                .font(.system(size: 22, weight: .heavy, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(highlight ? Theme.gold : Theme.text)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(caption)
                .font(.caption2)
                .foregroundStyle(Theme.subtext)
                .lineLimit(2)
                .minimumScaleFactor(0.85)
                .fixedSize(horizontal: false, vertical: true)
        }
        .card(padding: 14)
    }
}

// MARK: - Toast host

struct ToastHost: View {
    @EnvironmentObject private var store: Store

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
                .background(Color(hex: 0x0a1c15).opacity(0.96), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(Theme.stroke, lineWidth: 1)
                )
                .shadow(color: Color.black.opacity(0.35), radius: 14, x: 0, y: 6)
                .padding(.horizontal, 20)
                .padding(.bottom, 22)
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

    private let palette: [Color] = [
        Theme.mint, Theme.green, Theme.gold, Color(hex: 0xffb56b), Theme.sky, Color(hex: 0xeaf6f0)
    ]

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
                    .background(Color(hex: 0x0a1c15).opacity(0.92), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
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

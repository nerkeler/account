import SwiftUI
import VaultCore

enum Theme {
    // Signature adaptive emerald-jade accent
    static let accent = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            ? NSColor(calibratedRed: 0.25, green: 0.85, blue: 0.65, alpha: 1)
            : NSColor(calibratedRed: 0.05, green: 0.56, blue: 0.44, alpha: 1)
    })
    static let accentDeep = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            ? NSColor(calibratedRed: 0.14, green: 0.68, blue: 0.52, alpha: 1)
            : NSColor(calibratedRed: 0.04, green: 0.44, blue: 0.35, alpha: 1)
    })
    static let canvas = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            ? NSColor(calibratedRed: 0.09, green: 0.10, blue: 0.11, alpha: 1)
            : NSColor(calibratedRed: 0.965, green: 0.972, blue: 0.976, alpha: 1)
    })
    static let surface = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            ? NSColor(calibratedRed: 0.135, green: 0.145, blue: 0.16, alpha: 1)
            : NSColor(calibratedRed: 1.0, green: 1.0, blue: 1.0, alpha: 1)
    })
    static let surfaceSubtle = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            ? NSColor(calibratedRed: 0.11, green: 0.12, blue: 0.135, alpha: 1)
            : NSColor(calibratedRed: 0.945, green: 0.955, blue: 0.96, alpha: 1)
    })
    static let border = Color.primary.opacity(0.08)
    static let borderStrong = Color.primary.opacity(0.14)
    static let cardBackground = surface
    static let cardBorder = border

    static let heroTop = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            ? NSColor(calibratedRed: 0.06, green: 0.13, blue: 0.12, alpha: 1)
            : NSColor(calibratedRed: 0.91, green: 0.97, blue: 0.95, alpha: 1)
    })
    static let heroBottom = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            ? NSColor(calibratedRed: 0.08, green: 0.09, blue: 0.11, alpha: 1)
            : NSColor(calibratedRed: 0.96, green: 0.98, blue: 0.99, alpha: 1)
    })

    static let springSnappy = Animation.spring(response: 0.28, dampingFraction: 0.78)
    static let springSmooth = Animation.spring(response: 0.38, dampingFraction: 0.84)

    static let iconPalettes: [(Color, Color)] = [
        (Color(red: 0.06, green: 0.65, blue: 0.51), Color(red: 0.04, green: 0.48, blue: 0.42)), // Emerald
        (Color(red: 0.22, green: 0.52, blue: 0.96), Color(red: 0.14, green: 0.36, blue: 0.82)), // Sapphire
        (Color(red: 0.52, green: 0.36, blue: 0.94), Color(red: 0.38, green: 0.24, blue: 0.78)), // Violet
        (Color(red: 0.92, green: 0.48, blue: 0.18), Color(red: 0.78, green: 0.34, blue: 0.12)), // Amber
        (Color(red: 0.88, green: 0.28, blue: 0.48), Color(red: 0.70, green: 0.18, blue: 0.38)), // Rose
        (Color(red: 0.08, green: 0.62, blue: 0.76), Color(red: 0.06, green: 0.45, blue: 0.60)), // Cyan
        (Color(red: 0.34, green: 0.44, blue: 0.58), Color(red: 0.22, green: 0.30, blue: 0.42)), // Slate
        (Color(red: 0.18, green: 0.68, blue: 0.40), Color(red: 0.10, green: 0.50, blue: 0.28))  // Forest
    ]

    static func iconGradient(for seed: String) -> LinearGradient {
        let hash = seed.unicodeScalars.reduce(5381) { (($0 << 5) &+ $0) &+ Int($1.value) }
        let pair = iconPalettes[abs(hash) % iconPalettes.count]
        return LinearGradient(colors: [pair.0, pair.1], startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    static func strength(_ password: String) -> (score: Int, label: String, color: Color) {
        let len = password.count
        let kinds = [
            password.contains(where: \.isUppercase),
            password.contains(where: \.isLowercase),
            password.contains(where: \.isNumber),
            password.contains(where: { !$0.isLetter && !$0.isNumber })
        ].filter { $0 }.count
        if len >= 18 && kinds >= 3 { return (4, "极强 · \(len) 位", accent) }
        if len >= 14 && kinds >= 3 { return (3, "强 · \(len) 位", Color(red: 0.14, green: 0.72, blue: 0.54)) }
        if len >= 10 && kinds >= 2 { return (2, "中等 · \(len) 位", .orange) }
        return (1, "偏弱 · \(len) 位", .red)
    }
}

struct ElevatedCard<Content: View>: View {
    var padding: CGFloat = 18
    var cornerRadius: CGFloat = 14
    @ViewBuilder let content: Content
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            content
        }
        .padding(padding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .fill(Theme.surface)
                .shadow(color: Color.black.opacity(scheme == .dark ? 0.24 : 0.05), radius: 10, x: 0, y: 3)
        }
        .overlay(
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .strokeBorder(
                    LinearGradient(
                        colors: [
                            scheme == .dark ? Color.white.opacity(0.11) : Color.black.opacity(0.06),
                            scheme == .dark ? Color.white.opacity(0.04) : Color.black.opacity(0.09)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 1
                )
        )
    }
}

struct PrimaryPillButtonStyle: ButtonStyle {
    var fullWidth: Bool = false
    var compact: Bool = false
    @Environment(\.isEnabled) private var isEnabled
    @State private var hovered = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(compact ? .callout.weight(.semibold) : .body.weight(.semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, compact ? 14 : 18)
            .padding(.vertical, compact ? 7 : 10)
            .frame(maxWidth: fullWidth ? .infinity : nil)
            .background {
                RoundedRectangle(cornerRadius: compact ? 9 : 10, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Theme.accent, Theme.accentDeep],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                        .opacity(isEnabled ? (hovered ? 1.0 : 0.94) : 0.42)
                    )
                    .shadow(color: Theme.accent.opacity(isEnabled ? (hovered ? 0.32 : 0.20) : 0), radius: hovered ? 10 : 6, x: 0, y: 3)
            }
            .overlay(
                RoundedRectangle(cornerRadius: compact ? 9 : 10, style: .continuous)
                    .strokeBorder(Color.white.opacity(isEnabled ? 0.22 : 0.08), lineWidth: 1)
            )
            .scaleEffect(configuration.isPressed ? 0.98 : 1.0)
            .animation(Theme.springSnappy, value: configuration.isPressed)
            .animation(.easeOut(duration: 0.16), value: hovered)
            .onHover { hovered = $0 }
    }
}

struct SecondaryPillButtonStyle: ButtonStyle {
    var fullWidth: Bool = false
    var compact: Bool = false
    var destructive: Bool = false
    @Environment(\.isEnabled) private var isEnabled
    @State private var hovered = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(compact ? .callout.weight(.medium) : .body.weight(.medium))
            .foregroundStyle(destructive ? Color.red : Color.primary)
            .padding(.horizontal, compact ? 12 : 16)
            .padding(.vertical, compact ? 6 : 9)
            .frame(maxWidth: fullWidth ? .infinity : nil)
            .background(
                (destructive
                 ? Color.red.opacity(hovered ? 0.14 : 0.08)
                 : Theme.surface.opacity(hovered ? 1.0 : 0.85)),
                in: RoundedRectangle(cornerRadius: compact ? 8 : 10, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: compact ? 8 : 10, style: .continuous)
                    .strokeBorder(
                        destructive ? Color.red.opacity(0.28) : (hovered ? Theme.borderStrong : Theme.border),
                        lineWidth: 0.9
                    )
            )
            .opacity(isEnabled ? 1.0 : 0.45)
            .scaleEffect(configuration.isPressed ? 0.975 : 1.0)
            .animation(Theme.springSnappy, value: configuration.isPressed)
            .animation(.easeOut(duration: 0.15), value: hovered)
            .onHover { hovered = $0 }
    }
}

struct IconActionButtonStyle: ButtonStyle {
    var active: Bool = false
    @State private var hovered = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(active ? Theme.accent : (hovered ? Color.primary : Color.secondary))
            .frame(width: 30, height: 30)
            .background(
                (active ? Theme.accent.opacity(0.14) : Color.primary.opacity(hovered ? 0.07 : 0)),
                in: RoundedRectangle(cornerRadius: 8, style: .continuous)
            )
            .scaleEffect(configuration.isPressed ? 0.92 : 1.0)
            .animation(Theme.springSnappy, value: configuration.isPressed)
            .animation(.easeOut(duration: 0.14), value: hovered)
            .onHover { hovered = $0 }
    }
}

struct ModernSearchField: View {
    var placeholder: String
    @Binding var text: String
    @FocusState private var isFocused: Bool

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(isFocused ? Theme.accent : .secondary)
                .animation(.easeOut(duration: 0.15), value: isFocused)
            TextField(placeholder, text: $text)
                .textFieldStyle(.plain)
                .font(.callout)
                .focused($isFocused)
            if !text.isEmpty {
                Button {
                    withAnimation(Theme.springSnappy) { text = "" }
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 13))
                        .foregroundStyle(.tertiary)
                }
                .buttonStyle(.plain)
                .transition(.scale.combined(with: .opacity))
                .help("清空搜索")
            }
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 8)
        .background {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Theme.surface)
                .shadow(color: isFocused ? Theme.accent.opacity(0.14) : Color.clear, radius: 6, x: 0, y: 2)
        }
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(isFocused ? Theme.accent.opacity(0.65) : Theme.border, lineWidth: isFocused ? 1.5 : 1)
        )
        .animation(.easeOut(duration: 0.16), value: isFocused)
    }
}

struct StrengthMeterView: View {
    let password: String
    var body: some View {
        let info = Theme.strength(password)
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 4) {
                ForEach(1...4, id: \.self) { level in
                    Capsule()
                        .fill(level <= info.score ? info.color : Color.primary.opacity(0.08))
                        .frame(height: 4)
                        .animation(Theme.springSmooth, value: info.score)
                }
            }
            HStack {
                Text("密码强度：\(info.label)")
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(info.color)
                Spacer()
            }
        }
    }
}

struct FloatingToast: View {
    let message: String
    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(Theme.accent)
                .font(.callout)
            Text(message)
                .font(.callout.weight(.medium))
                .lineLimit(1)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 9)
        .background {
            Capsule()
                .fill(.ultraThinMaterial)
                .shadow(color: Color.black.opacity(0.16), radius: 14, x: 0, y: 6)
        }
        .overlay(Capsule().strokeBorder(Theme.accent.opacity(0.28), lineWidth: 1))
    }
}

@MainActor enum IconCache {
    private static let cache: NSCache<NSString, NSImage> = {
        let c = NSCache<NSString, NSImage>()
        c.countLimit = 400
        return c
    }()
    static func image(for id: UUID, data: Data) -> NSImage? {
        let key = "\(id.uuidString)-\(data.count)-\(data.prefix(16).hashValue)" as NSString
        if let cached = cache.object(forKey: key) { return cached }
        guard let decoded = NSImage(data: data) else { return nil }
        cache.setObject(decoded, forKey: key)
        return decoded
    }
}

struct LabeledField<Content: View>: View {
    let title: String
    var hint: String? = nil
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Text(title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                if let hint {
                    Text(hint)
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct FlowLayout: Layout {
    var spacing: CGFloat = 7
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > 0 && x + size.width > maxWidth {
                x = 0; y += rowHeight + spacing; rowHeight = 0
            }
            rowHeight = max(rowHeight, size.height)
            x += size.width + spacing
        }
        return CGSize(width: min(maxWidth, x), height: y + rowHeight)
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rowHeight: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > bounds.minX && x + size.width > bounds.maxX {
                x = bounds.minX; y += rowHeight + spacing; rowHeight = 0
            }
            view.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            rowHeight = max(rowHeight, size.height)
            x += size.width + spacing
        }
    }
}


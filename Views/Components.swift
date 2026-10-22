import SwiftUI
import UIKit

enum BrandColors {
    static let evergreen = adaptive(light: (0.21, 0.14, 0.28), dark: (0.86, 0.81, 0.94))
    static let sage = adaptive(light: (0.86, 0.83, 0.92), dark: (0.26, 0.22, 0.32))
    static let ivory = adaptive(light: (0.97, 0.95, 0.93), dark: (0.12, 0.10, 0.15))
    static let softIvory = adaptive(light: (0.99, 0.97, 0.96), dark: (0.16, 0.14, 0.19))
    static let surface = adaptive(light: (1, 1, 1), dark: (0.19, 0.16, 0.23))
    static let gold = adaptive(light: (0.55, 0.40, 0.15), dark: (0.86, 0.73, 0.48))
    static let peach = adaptive(light: (1.0, 0.91, 0.82), dark: (0.30, 0.22, 0.17))
    static let orange = adaptive(light: (0.72, 0.28, 0.02), dark: (1.0, 0.67, 0.37))
    static let charcoal = adaptive(light: (0.18, 0.17, 0.21), dark: (0.94, 0.92, 0.96))
    static let violet = adaptive(light: (0.43, 0.32, 0.57), dark: (0.74, 0.64, 0.88))
    static let error = adaptive(light: (0.65, 0.16, 0.20), dark: (1.0, 0.62, 0.64))
    static let buttonFill = Color(red: 0.21, green: 0.14, blue: 0.28)
    static let accentFill = Color(red: 0.43, green: 0.32, blue: 0.57)

    private static func adaptive(light: (Double, Double, Double), dark: (Double, Double, Double)) -> Color {
        Color(uiColor: UIColor { traits in
            let value = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(red: value.0, green: value.1, blue: value.2, alpha: 1)
        })
    }
}

struct BrandBackground: View {
    var body: some View { BrandColors.ivory.ignoresSafeArea() }
}

struct VeloraMark: View {
    var size: CGFloat = 56

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.18)
                .fill(
                    LinearGradient(
                        colors: [BrandColors.violet, BrandColors.evergreen],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
            FlowingVShape()
                .stroke(
                    BrandColors.ivory,
                    style: StrokeStyle(lineWidth: size * 0.08, lineCap: .round, lineJoin: .round)
                )
                .padding(size * 0.24)
            Circle()
                .fill(BrandColors.gold)
                .frame(width: size * 0.11, height: size * 0.11)
                .offset(x: size * 0.22, y: -size * 0.18)
        }
        .frame(width: size, height: size)
        .shadow(color: BrandColors.evergreen.opacity(0.18), radius: 14, y: 8)
    }
}

private struct FlowingVShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()

        path.move(to: CGPoint(x: rect.minX + rect.width * 0.08, y: rect.minY + rect.height * 0.2))
        path.addCurve(
            to: CGPoint(x: rect.midX, y: rect.maxY - rect.height * 0.06),
            control1: CGPoint(x: rect.minX + rect.width * 0.22, y: rect.minY + rect.height * 0.42),
            control2: CGPoint(x: rect.minX + rect.width * 0.34, y: rect.maxY - rect.height * 0.02)
        )
        path.addCurve(
            to: CGPoint(x: rect.maxX - rect.width * 0.08, y: rect.minY + rect.height * 0.14),
            control1: CGPoint(x: rect.minX + rect.width * 0.64, y: rect.maxY - rect.height * 0.22),
            control2: CGPoint(x: rect.maxX - rect.width * 0.24, y: rect.minY + rect.height * 0.34)
        )

        return path
    }
}

struct SectionPanel<Content: View>: View {
    var title: String
    var subtitle: String?
    @ViewBuilder var content: Content

    init(title: String, subtitle: String? = nil, @ViewBuilder content: () -> Content) {
        self.title = title
        self.subtitle = subtitle
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(BrandColors.charcoal)

                if let subtitle {
                    Text(subtitle)
                        .font(.subheadline)
                        .lineSpacing(2)
                        .foregroundStyle(BrandColors.charcoal.opacity(0.66))
                }
            }

            content
        }
        .panelStyle()
    }
}

struct MetricRow: View {
    var label: String
    var value: String

    var body: some View {
        HStack {
            Text(label)
                .foregroundStyle(BrandColors.charcoal.opacity(0.72))
            Spacer()
            Text(value)
                .fontWeight(.semibold)
                .foregroundStyle(BrandColors.charcoal)
        }
        .font(.subheadline)
    }
}

struct StatTile: View {
    var title: String
    var value: String
    var systemImage: String

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            BrandIconBadge(systemImage: systemImage)
            VStack(alignment: .leading, spacing: 3) {
                Text(value)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(BrandColors.charcoal)
                    .fixedSize(horizontal: false, vertical: true)
                Text(title)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(BrandColors.charcoal.opacity(0.66))
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 116, alignment: .leading)
        .padding(14)
        .background(BrandColors.surface)
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(BrandColors.sage.opacity(0.4), lineWidth: 1)
        )
    }
}

struct BrandIconBadge: View {
    var systemImage: String
    var foregroundColor: Color = BrandColors.evergreen
    var backgroundColor: Color = BrandColors.sage.opacity(0.46)

    var body: some View {
        Image(systemName: systemImage)
            .font(.system(size: 16, weight: .semibold))
            .foregroundStyle(foregroundColor)
            .frame(width: 34, height: 34)
            .background(backgroundColor)
            .clipShape(Circle())
    }
}

struct ActionButton: View {
    var title: String
    var systemImage: String
    var subtitle: String? = nil
    var action: () -> Void = {}

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 14) {
                BrandIconBadge(systemImage: systemImage, backgroundColor: BrandColors.ivory)
                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(.callout.weight(.semibold))
                        .multilineTextAlignment(.leading)

                    if let subtitle {
                        Text(subtitle)
                            .font(.caption)
                            .foregroundStyle(BrandColors.charcoal.opacity(0.62))
                            .lineLimit(2)
                    }
                }
            }
            .frame(maxWidth: .infinity, minHeight: 118, alignment: .leading)
        }
        .buttonStyle(ActionButtonStyle())
    }
}

struct PrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline.weight(.semibold))
            .foregroundStyle(.white)
            .padding(.vertical, 15)
            .background(configuration.isPressed ? BrandColors.buttonFill.opacity(0.85) : BrandColors.buttonFill)
            .opacity(isEnabled ? 1 : 0.45)
            .clipShape(RoundedRectangle(cornerRadius: 8))
    }
}

struct SecondaryCapsuleButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(BrandColors.evergreen)
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(configuration.isPressed ? BrandColors.sage.opacity(0.72) : BrandColors.sage.opacity(0.44))
            .clipShape(Capsule())
    }
}

struct ActionButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(BrandColors.evergreen)
            .padding(14)
            .background(configuration.isPressed ? BrandColors.sage.opacity(0.55) : BrandColors.surface)
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(BrandColors.sage.opacity(0.55), lineWidth: 1)
            )
    }
}

struct StickyActionBar<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        VStack(spacing: 0) {
            Divider()
                .overlay(BrandColors.sage.opacity(0.38))

            content
                .padding(.horizontal, 20)
                .padding(.top, 12)
                .padding(.bottom, 10)
        }
        .background(.ultraThinMaterial)
    }
}

struct InlineStatusBanner: View {
    var title: String
    var message: String
    var systemImage: String = "checkmark.circle.fill"

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            BrandIconBadge(
                systemImage: systemImage,
                foregroundColor: .white,
                backgroundColor: BrandColors.buttonFill
            )

            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.callout.weight(.semibold))
                    .foregroundStyle(BrandColors.charcoal)
                Text(message)
                    .font(.subheadline)
                    .lineSpacing(2)
                    .foregroundStyle(BrandColors.charcoal.opacity(0.72))
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)
        }
        .padding(16)
        .background(BrandColors.surface)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(BrandColors.sage.opacity(0.58), lineWidth: 1)
        )
        .shadow(color: BrandColors.evergreen.opacity(0.08), radius: 18, y: 10)
    }
}

struct BrandInfoChip: View {
    var title: String
    var systemImage: String? = nil
    var tint: Color = BrandColors.violet

    var body: some View {
        HStack(spacing: 6) {
            if let systemImage {
                Image(systemName: systemImage)
                    .font(.caption2.weight(.bold))
            }

            Text(title)
                .font(.caption.weight(.semibold))
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(tint)
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(tint.opacity(0.12))
        .clipShape(Capsule())
    }
}

struct FlowLayout: Layout {
    var spacing: CGFloat = 8
    var rowSpacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? 0
        let rows = arrange(subviews: subviews, maxWidth: maxWidth)
        let height = rows.reduce(CGFloat.zero) { total, row in
            total + row.height
        } + CGFloat(max(rows.count - 1, 0)) * rowSpacing

        let width = rows.map(\.width).max() ?? 0
        return CGSize(width: maxWidth > 0 ? min(width, maxWidth) : width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let rows = arrange(subviews: subviews, maxWidth: bounds.width)
        var y = bounds.minY

        for row in rows {
            var x = bounds.minX
            for item in row.items {
                subviews[item.index].place(
                    at: CGPoint(x: x, y: y),
                    proposal: ProposedViewSize(item.size)
                )
                x += item.size.width + spacing
            }
            y += row.height + rowSpacing
        }
    }

    private func arrange(subviews: Subviews, maxWidth: CGFloat) -> [FlowLayoutRow] {
        var rows: [FlowLayoutRow] = []
        var current = FlowLayoutRow()

        for index in subviews.indices {
            let size = subviews[index].sizeThatFits(ProposedViewSize(width: maxWidth > 0 ? maxWidth : nil, height: nil))
            let shouldWrap = maxWidth > 0 && !current.items.isEmpty && current.width + spacing + size.width > maxWidth

            if shouldWrap {
                rows.append(current)
                current = FlowLayoutRow()
            }

            current.append(index: index, size: size, spacing: spacing)
        }

        if !current.items.isEmpty {
            rows.append(current)
        }

        return rows
    }
}

private struct FlowLayoutRow {
    struct Item {
        var index: Int
        var size: CGSize
    }

    var items: [Item] = []
    var width: CGFloat = 0
    var height: CGFloat = 0

    mutating func append(index: Int, size: CGSize, spacing: CGFloat) {
        if !items.isEmpty {
            width += spacing
        }
        items.append(Item(index: index, size: size))
        width += size.width
        height = max(height, size.height)
    }
}

@MainActor
enum AppHaptics {
    static func success() {
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    static func error() {
        UINotificationFeedbackGenerator().notificationOccurred(.error)
    }
}

extension View {
    func panelStyle() -> some View {
        padding(18)
            .background(BrandColors.surface)
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .stroke(BrandColors.sage.opacity(0.35), lineWidth: 1)
            )
            .shadow(color: .black.opacity(0.025), radius: 8, y: 3)
    }
}

extension View {
    func fieldStyle() -> some View {
        padding(13)
            .background(BrandColors.surface)
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(BrandColors.sage.opacity(0.7), lineWidth: 1)
            )
    }

    func resultRevealHighlight(_ isActive: Bool) -> some View {
        modifier(ResultRevealHighlight(isActive: isActive))
    }
}

private struct ResultRevealHighlight: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var isActive: Bool

    func body(content: Content) -> some View {
        content.overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(BrandColors.gold.opacity(isActive ? 0.82 : 0), lineWidth: isActive ? 2 : 0)
                .animation(reduceMotion ? nil : .easeInOut(duration: 0.24), value: isActive)
        )
    }
}

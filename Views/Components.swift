import SwiftUI
import UIKit

enum BrandColors {
    static let evergreen = Color(red: 0.21, green: 0.14, blue: 0.28)
    static let sage = Color(red: 0.86, green: 0.83, blue: 0.92)
    static let ivory = Color(red: 0.97, green: 0.95, blue: 0.93)
    static let softIvory = Color(red: 0.99, green: 0.97, blue: 0.96)
    static let gold = Color(red: 0.78, green: 0.66, blue: 0.42)
    static let peach = Color(red: 1.0, green: 0.91, blue: 0.82)
    static let orange = Color(red: 0.83, green: 0.34, blue: 0.02)
    static let charcoal = Color(red: 0.18, green: 0.17, blue: 0.21)
    static let violet = Color(red: 0.55, green: 0.44, blue: 0.70)
}

struct BrandBackground: View {
    var body: some View {
        LinearGradient(
            colors: [
                .white,
                Color(red: 0.97, green: 0.95, blue: 1.0),
                BrandColors.sage.opacity(0.34),
                .white
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
        .ignoresSafeArea()
    }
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
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Text(title)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(BrandColors.charcoal.opacity(0.66))
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 116, alignment: .leading)
        .padding(14)
        .background(.white.opacity(0.9))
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
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline.weight(.semibold))
            .foregroundStyle(.white)
            .padding(.vertical, 15)
            .background(configuration.isPressed ? BrandColors.charcoal : BrandColors.evergreen)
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
            .background(configuration.isPressed ? BrandColors.sage.opacity(0.55) : .white)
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
                backgroundColor: BrandColors.evergreen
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
        .background(.white.opacity(0.94))
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(BrandColors.sage.opacity(0.58), lineWidth: 1)
        )
        .shadow(color: BrandColors.evergreen.opacity(0.08), radius: 18, y: 10)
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
            .background(.white.opacity(0.94))
            .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 26, style: .continuous)
                    .stroke(.white.opacity(0.7), lineWidth: 1)
            )
            .shadow(color: BrandColors.evergreen.opacity(0.08), radius: 24, y: 12)
    }
}

extension View {
    func fieldStyle() -> some View {
        padding(13)
            .background(.white)
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(BrandColors.sage.opacity(0.7), lineWidth: 1)
            )
    }

    func resultRevealHighlight(_ isActive: Bool) -> some View {
        overlay(
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .stroke(BrandColors.gold.opacity(isActive ? 0.82 : 0), lineWidth: isActive ? 3 : 0)
                .shadow(color: BrandColors.gold.opacity(isActive ? 0.35 : 0), radius: isActive ? 18 : 0, y: 0)
                .animation(.easeInOut(duration: 0.24), value: isActive)
        )
    }
}

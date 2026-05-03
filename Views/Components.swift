import SwiftUI

enum BrandColors {
    static let evergreen = Color(red: 0.09, green: 0.24, blue: 0.23)
    static let sage = Color(red: 0.69, green: 0.78, blue: 0.74)
    static let ivory = Color(red: 0.96, green: 0.95, blue: 0.91)
    static let gold = Color(red: 0.79, green: 0.66, blue: 0.42)
    static let charcoal = Color(red: 0.18, green: 0.20, blue: 0.20)
}

struct SectionPanel<Content: View>: View {
    var title: String
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(.headline)
                .foregroundStyle(BrandColors.charcoal)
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

struct ActionButton: View {
    var title: String
    var systemImage: String

    var body: some View {
        Button {} label: {
            VStack(alignment: .leading, spacing: 12) {
                Image(systemName: systemImage)
                    .font(.title2)
                Text(title)
                    .font(.callout.weight(.semibold))
                    .multilineTextAlignment(.leading)
            }
            .frame(maxWidth: .infinity, minHeight: 84, alignment: .leading)
        }
        .buttonStyle(ActionButtonStyle())
    }
}

struct PrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(.white)
            .padding(.vertical, 15)
            .background(configuration.isPressed ? BrandColors.charcoal : BrandColors.evergreen)
            .clipShape(RoundedRectangle(cornerRadius: 8))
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

extension View {
    func panelStyle() -> some View {
        padding(16)
            .background(.white.opacity(0.88))
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(BrandColors.sage.opacity(0.45), lineWidth: 1)
            )
    }
}

extension View {
    func fieldStyle() -> some View {
        padding(12)
            .background(.white)
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(BrandColors.sage.opacity(0.7), lineWidth: 1)
            )
    }
}


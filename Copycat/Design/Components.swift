import SwiftUI

// MARK: Buttons

struct PillButtonStyle: ButtonStyle {
    enum Kind { case filled, outlined, destructive }
    var kind: Kind = .filled
    var height: CGFloat = 52

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 17, weight: .semibold))
            .foregroundStyle(foreground)
            .frame(maxWidth: .infinity, minHeight: height)
            .background(
                Capsule().fill(background(pressed: configuration.isPressed))
            )
            .overlay(
                Capsule().strokeBorder(kind == .filled ? Color.clear : Theme.border, lineWidth: 1)
            )
            .shadow(color: kind == .filled ? Theme.accent.opacity(0.25) : .black.opacity(0.05), radius: 8, y: 4)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }

    private var foreground: Color {
        switch kind {
        case .filled: return Theme.onAccent
        case .outlined: return Theme.textPrimary
        case .destructive: return Theme.danger
        }
    }

    private func background(pressed: Bool) -> Color {
        switch kind {
        case .filled: return pressed ? Theme.accentPressed : Theme.accent
        case .outlined, .destructive: return pressed ? Theme.surface : Theme.surfaceRaised
        }
    }
}

/// Small olive "Copy" button used on cards.
struct CopyButton: View {
    var title: String = "Copy"
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Theme.onAccent)
                .padding(.horizontal, 16)
                .frame(minHeight: 36)
                .background(RoundedRectangle(cornerRadius: 10).fill(Theme.accent))
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Copy")
    }
}

// MARK: Chips

struct FilterChip: View {
    var title: String
    var emoji: String? = nil
    var isSelected: Bool
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let emoji { Text(emoji).font(.system(size: 14)) }
                Text(title).font(.system(size: 16, weight: isSelected ? .semibold : .medium))
            }
            .foregroundStyle(isSelected ? Theme.onAccent : Theme.textPrimary)
            .padding(.horizontal, 18)
            .frame(minHeight: 44)
            .background(
                RoundedRectangle(cornerRadius: Theme.cornerControl)
                    .fill(isSelected ? Theme.accent : Theme.surface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: Theme.cornerControl)
                    .strokeBorder(isSelected ? Color.clear : Theme.border, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

struct CategoryBadge: View {
    var category: Category

    var body: some View {
        HStack(spacing: 4) {
            Text(category.emoji).font(.system(size: 12))
            Text(category.name).font(.system(size: 14, weight: .semibold))
        }
        .foregroundStyle(category.color.color)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(RoundedRectangle(cornerRadius: 7).fill(category.color.fill))
        .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(category.color.stroke, lineWidth: 1))
    }
}

struct TagPill: View {
    var tag: String
    var body: some View {
        Text("#\(tag)")
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(Theme.textSecondary)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(RoundedRectangle(cornerRadius: 7).fill(Theme.surfaceRaised.opacity(0.7)))
    }
}

// MARK: Headers

struct ScreenHeader<Trailing: View>: View {
    var title: String
    var subtitle: String?
    @ViewBuilder var trailing: () -> Trailing

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(Theme.titleFont())
                        .foregroundStyle(Theme.textPrimary)
                    if let subtitle {
                        Text(subtitle)
                            .font(.system(size: 15))
                            .foregroundStyle(Theme.textSecondary)
                    }
                }
                Spacer()
                trailing()
            }
            .padding(.horizontal, Theme.pagePadding)
            .padding(.top, 8)
            .padding(.bottom, 12)
            Rectangle().fill(Theme.divider).frame(height: 1)
        }
    }
}

extension ScreenHeader where Trailing == EmptyView {
    init(title: String, subtitle: String? = nil) {
        self.init(title: title, subtitle: subtitle, trailing: { EmptyView() })
    }
}

struct SectionTitle: View {
    var title: String
    var symbol: String?
    var body: some View {
        HStack(spacing: 6) {
            if let symbol { Image(systemName: symbol).font(.system(size: 13, weight: .semibold)) }
            Text(title.uppercased()).font(.system(size: 13, weight: .semibold)).tracking(0.6)
        }
        .foregroundStyle(Theme.textSecondary)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 8)
    }
}

/// Round icon button (44pt) for toolbars.
struct IconButton: View {
    var symbol: String
    var label: String
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(Theme.textPrimary)
                .frame(width: 44, height: 44)
                .background(Circle().fill(Theme.surface))
                .overlay(Circle().strokeBorder(Theme.border, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

struct EmptyStateView: View {
    var symbol: String
    var title: String
    var message: String

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: symbol)
                .font(.system(size: 34, weight: .regular))
                .foregroundStyle(Theme.accent)
                .frame(width: 72, height: 72)
                .background(Circle().fill(Theme.surface))
            Text(title)
                .font(Theme.headingFont(20))
                .foregroundStyle(Theme.textPrimary)
            Text(message)
                .font(.system(size: 15))
                .foregroundStyle(Theme.textSecondary)
                .multilineTextAlignment(.center)
        }
        .padding(.vertical, 32)
        .padding(.horizontal, 24)
        .frame(maxWidth: .infinity)
    }
}

// MARK: Toast

struct ToastView: View {
    var message: String
    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "checkmark.circle.fill")
            Text(message).font(.system(size: 15, weight: .semibold))
        }
        .foregroundStyle(Theme.onAccent)
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
        .background(Capsule().fill(Theme.textPrimary.opacity(0.92)))
        .shadow(color: .black.opacity(0.2), radius: 10, y: 4)
    }
}

// MARK: Form styling

struct FieldBox<Content: View>: View {
    var label: String
    @ViewBuilder var content: () -> Content
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Theme.textSecondary)
            content()
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: Theme.cornerControl).fill(Theme.surfaceRaised))
                .overlay(RoundedRectangle(cornerRadius: Theme.cornerControl).strokeBorder(Theme.border, lineWidth: 1))
        }
    }
}

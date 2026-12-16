import SwiftUI

/// White pill: the one primary action on a screen.
struct PrimaryButtonStyle: ButtonStyle {
    var height: CGFloat = 54
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 16, weight: .semibold))
            .foregroundStyle(.black)
            .frame(maxWidth: .infinity, minHeight: height)
            .background(Palette.text, in: Capsule())
            .opacity(configuration.isPressed ? 0.75 : 1)
    }
}

/// Grey pill for secondary actions.
struct SecondaryButtonStyle: ButtonStyle {
    var height: CGFloat = 44
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(Palette.text)
            .padding(.horizontal, 16)
            .frame(minHeight: height)
            .background(Palette.raised, in: Capsule())
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

/// Round 44pt icon button.
struct CircleIconButton: View {
    var symbol: String
    var label: String
    var filled = false
    var size: CGFloat = 44
    var background: Color = Palette.raised
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(filled ? .black : Palette.text)
                .frame(width: size, height: size)
                .background(filled ? Palette.text : background, in: Circle())
                .contentTransition(.symbolEffect(.replace))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

/// A selectable chip. Selected = white, otherwise grey.
struct Chip: View {
    var title: String
    var selected: Bool
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(selected ? .black : Palette.muted)
                .padding(.horizontal, 14)
                .frame(minHeight: 36)
                .background(selected ? Palette.text : Palette.surface, in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

struct SectionLabel: View {
    var text: String
    var body: some View {
        Text(text)
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(Palette.muted)
    }
}

/// The amber "reminder is scheduled" line.
struct ReminderBadge: View {
    var text: String
    var size: CGFloat = 13
    var body: some View {
        Label(text, systemImage: "bell.fill")
            .labelStyle(.titleAndIcon)
            .font(.system(size: size, weight: .semibold))
            .foregroundStyle(Palette.reminder)
            .lineLimit(1)
    }
}

/// Segmented control styled for the app: white thumb on dark track.
struct Segmented<Value: Hashable>: View {
    var options: [(Value, String, String?)]
    @Binding var selection: Value

    var body: some View {
        HStack(spacing: 0) {
            ForEach(options.indices, id: \.self) { index in
                let option = options[index]
                let on = option.0 == selection
                Button {
                    withAnimation(.snappy(duration: 0.2)) { selection = option.0 }
                } label: {
                    HStack(spacing: 7) {
                        if let symbol = option.2 { Image(systemName: symbol).font(.system(size: 14, weight: .semibold)) }
                        Text(option.1).font(.system(size: 14, weight: .semibold))
                    }
                    .foregroundStyle(on ? .black : Palette.muted)
                    .frame(maxWidth: .infinity, minHeight: 38)
                    .background(on ? Palette.text : .clear, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(4)
        .background(Palette.raised, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

struct FieldLabel: View {
    var text: String
    var body: some View {
        Text(text).font(.system(size: 12, weight: .semibold)).foregroundStyle(Palette.muted)
    }
}

extension View {
    /// Dark filled field container used by the forms.
    func fieldBackground(radius: CGFloat = 12) -> some View {
        self.background(Palette.surface, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).stroke(Palette.line))
    }

    func sheetChrome() -> some View {
        self.presentationDragIndicator(.visible)
            .presentationBackground(Palette.sheet)
            .presentationCornerRadius(28)
    }
}

/// Bottom toast: "Copied", "Clip deleted · Undo", or a short message.
struct ToastView: View {
    @Environment(AppModel.self) private var model
    var toast: Toast

    var body: some View {
        switch toast.style {
        case .copied, .message:
            HStack(spacing: 8) {
                if toast.style == .copied { Image(systemName: "checkmark").font(.system(size: 14, weight: .bold)) }
                Text(toast.text).font(.system(size: 14, weight: .semibold))
            }
            .foregroundStyle(.black)
            .padding(.horizontal, 16)
            .frame(minHeight: 40)
            .background(Palette.text, in: Capsule())
            .shadow(color: .black.opacity(0.5), radius: 16, y: 8)
            .accessibilityAddTraits(.updatesFrequently)
        case .undo(let id), .saved(let id), .completed(let id), .expired(let id):
            HStack {
                Text(toast.text).font(.system(size: 14, weight: .medium)).foregroundStyle(Palette.text)
                    .lineLimit(1)
                Spacer(minLength: 8)
                Button("Undo") {
                    withAnimation {
                        switch toast.style {
                        case .saved: model.undoSave(id)
                        case .completed: model.undoComplete(id)
                        case .expired: model.undoExpire(id)
                        default: model.undoDelete(id)
                        }
                    }
                }
                    .buttonStyle(PrimaryButtonStyle(height: 38))
                    .frame(width: 84)
            }
            .padding(.leading, 18)
            .padding(.trailing, 8)
            .frame(height: 54)
            .background(Palette.raised, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Color.white.opacity(0.1)))
            .shadow(color: .black.opacity(0.6), radius: 20, y: 10)
            .padding(.horizontal, 16)
        }
    }
}

extension View {
    func toastOverlay(_ toast: Toast?, bottom: CGFloat = 12) -> some View {
        self.overlay(alignment: .bottom) {
            if let toast {
                ToastView(toast: toast)
                    .padding(.bottom, bottom)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .id(toast.id)
            }
        }
        .animation(.snappy(duration: 0.25), value: toast)
    }
}

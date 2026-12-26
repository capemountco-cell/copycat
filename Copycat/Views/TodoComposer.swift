import SwiftUI

/// New clip → To-do. One line and a time, or a brain dump that becomes several to-dos.
/// A to-do with a one-off time leaves the list once its reminder has gone off.
struct TodoComposer: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Binding var mode: EditorMode
    let modes: [(EditorMode, String, String?)]

    private enum Style: Hashable { case one, dump }

    @State private var style: Style = .one
    @State private var text = ""
    @State private var dump = ""
    @State private var tasks: [String]?
    @State private var remindAt: Date?
    @State private var rule: RepeatRule = .once
    /// True once the person has set or removed the time, so switching style leaves it alone.
    @State private var timeChosen = false
    @State private var showReminder = false
    @State private var working = false
    @State private var message: String?
    @State private var now = Date()
    @FocusState private var focus: Field?

    private enum Field { case text, dump }

    private var readyTasks: [String] {
        switch style {
        case .one:
            let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
            return value.isEmpty ? [] : [value]
        case .dump:
            return tasks ?? []
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            topBar
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Segmented(options: modes, selection: $mode)
                    Segmented(options: [(Style.one, "One to-do", nil), (Style.dump, "Brain dump", nil)], selection: $style)
                    if style == .one { oneField } else { dumpField }
                    whenField
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 32)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .background(Palette.sheet)
        .onAppear {
            now = .now
            remindAt = defaultTime
            focus = .text
        }
        .onChange(of: style) { _, value in
            focus = value == .one ? .text : .dump
            // A brain dump usually has no single time; one to-do usually does.
            if !timeChosen { remindAt = value == .one ? defaultTime : nil }
        }
        .sheet(isPresented: $showReminder) {
            ReminderSheet(initialDate: remindAt, initialRule: rule) { date, newRule in
                now = .now
                remindAt = date
                rule = newRule
                timeChosen = true
            }
            .presentationDetents([.large])
            .sheetChrome()
        }
    }

    // MARK: Pieces

    private var topBar: some View {
        let count = readyTasks.count
        let enabled = count > 0
        return HStack {
            Button("Cancel") { dismiss() }
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(Palette.muted)
                .frame(minHeight: 44)
            Spacer()
            Text(style == .dump ? "Brain dump" : "New to-do")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(Palette.text)
            Spacer()
            Button(style == .dump && count > 1 ? "Add \(count)" : "Add", action: add)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(enabled ? Color.black : Palette.muted)
                .padding(.horizontal, 18)
                .frame(minHeight: 36)
                .background(enabled ? Palette.text : Palette.raised, in: Capsule())
                .disabled(!enabled)
                .frame(minHeight: 44)
        }
        .padding(.horizontal, 16)
        .padding(.top, 14)
        .padding(.bottom, 10)
    }

    private var oneField: some View {
        VStack(alignment: .leading, spacing: 8) {
            FieldLabel(text: "To do")
            TextField("", text: $text, prompt: Text("Call the dentist").foregroundStyle(Palette.muted), axis: .vertical)
                .font(.system(size: 17, weight: .medium))
                .foregroundStyle(Palette.text)
                .lineLimit(1...4)
                .focused($focus, equals: .text)
                .submitLabel(.done)
                .padding(.horizontal, 14)
                .padding(.vertical, 13)
                .fieldBackground(radius: 14)
            Text("Open it later to break it into steps.")
                .font(.system(size: 13))
                .foregroundStyle(Palette.muted)
        }
    }

    private var dumpField: some View {
        VStack(alignment: .leading, spacing: 10) {
            FieldLabel(text: "Everything on your mind")
            ZStack(alignment: .topLeading) {
                if dump.isEmpty {
                    Text("Type it all out, in any order. It gets sorted into separate to-dos.")
                        .font(.system(size: 16))
                        .foregroundStyle(Palette.muted)
                        .padding(.horizontal, 14).padding(.top, 12)
                        .allowsHitTesting(false)
                }
                TextEditor(text: $dump)
                    .font(.system(size: 16))
                    .foregroundStyle(Palette.text)
                    .scrollContentBackground(.hidden)
                    .frame(minHeight: 140)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .focused($focus, equals: .dump)
                    .onChange(of: dump) { _, _ in if tasks != nil { tasks = nil } }
            }
            .fieldBackground(radius: 16)

            Button { Task { await sort() } } label: {
                HStack(spacing: 8) {
                    if working { ProgressView().tint(Palette.text) } else { Image(systemName: "wand.and.stars") }
                    Text(working ? "Sorting…" : (tasks == nil ? "Turn into to-dos" : "Sort again"))
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(SecondaryButtonStyle(height: 50))
            .disabled(working || dump.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

            if let message {
                Text(message).font(.system(size: 13)).foregroundStyle(Palette.reminder)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if let tasks {
                VStack(alignment: .leading, spacing: 8) {
                    FieldLabel(text: tasks.isEmpty ? "NOTHING TO ADD" : "\(ClipText.plural(tasks.count, "TO-DO").uppercased())")
                    VStack(spacing: 0) {
                        ForEach(Array(tasks.enumerated()), id: \.offset) { index, task in
                            HStack(spacing: 10) {
                                Circle().strokeBorder(Palette.muted, lineWidth: 2).frame(width: 20, height: 20)
                                    .accessibilityHidden(true)
                                Text(task)
                                    .font(.system(size: 16))
                                    .foregroundStyle(Palette.body)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .fixedSize(horizontal: false, vertical: true)
                                    .padding(.vertical, 12)
                                Button { self.tasks?.remove(at: index) } label: {
                                    Image(systemName: "xmark").font(.system(size: 12, weight: .bold))
                                        .foregroundStyle(Palette.muted)
                                        .frame(width: 44, height: 44)
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("Leave out \(task)")
                            }
                            .padding(.leading, 14)
                            if index < tasks.count - 1 {
                                Rectangle().fill(Palette.line).frame(height: 1).padding(.leading, 44)
                            }
                        }
                    }
                    .fieldBackground(radius: 16)
                }
            }
        }
    }

    private var whenField: some View {
        VStack(alignment: .leading, spacing: 10) {
            FieldLabel(text: style == .dump ? "When · for all of them" : "When")
            HStack(spacing: 0) {
                Button {
                    focus = nil
                    showReminder = true
                } label: {
                    HStack(spacing: 8) {
                        if let timeLabel {
                            ReminderBadge(text: timeLabel, size: 16)
                                .minimumScaleFactor(0.8)
                        } else {
                            Label("Add a time", systemImage: "bell")
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundStyle(Palette.text)
                        }
                        Spacer(minLength: 8)
                        if timeLabel == nil {
                            Image(systemName: "chevron.right")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(Palette.muted)
                                .padding(.trailing, 16)
                        }
                    }
                    .padding(.leading, 16)
                    .frame(maxWidth: .infinity, minHeight: 56)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityHint(timeLabel == nil ? "Choose when to be reminded" : "Change the reminder time")
                if timeLabel != nil {
                    Button {
                        remindAt = nil
                        rule = .once
                        timeChosen = true
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(Palette.muted)
                            .frame(width: 52, height: 56)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Remove the time")
                }
            }
            .background(Palette.raised, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            Text(footnote)
                .font(.system(size: 13))
                .foregroundStyle(Palette.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// One to-do starts with a reminder in an hour.
    private var defaultTime: Date? { model.math.presets(now: now).first?.date }

    private var timeLabel: String? { model.math.reminderLabel(anchor: remindAt, rule: rule, now: now) }

    private var footnote: String {
        guard timeLabel != nil else { return "Without a time, it stays on your list until you tick it off." }
        return rule == .once ? "It leaves your list after that." : "It stays on your list until you tick it off."
    }

    // MARK: Actions

    private func sort() async {
        let input = dump.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !input.isEmpty else { return }
        working = true
        message = nil
        defer { working = false }
        focus = nil
        do {
            let result = try await TodoAI().compile(input)
            tasks = result.isEmpty ? TodoLogic.splitBrainDump(input) : result
        } catch {
            // Without the AI, split it line by line so the brain dump still works.
            tasks = TodoLogic.splitBrainDump(input)
            message = "\(error.localizedDescription) Split it line by line instead."
        }
    }

    private func add() {
        let items = readyTasks
        guard !items.isEmpty else { return }
        if items.count == 1 {
            model.addTodo(items[0], remindAt: remindAt, rule: rule)
        } else {
            model.addTodos(items, remindAt: remindAt, rule: rule)
        }
        dismiss()
    }
}

import SwiftUI
import SwiftData

/// One to-do: its time, its steps (tick them off) and "Break it down",
/// which asks the AI on the server to split the to-do into small steps.
struct TodoDetailView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let todoID: UUID

    @Query private var allSteps: [Clip]
    @State private var title = ""
    @State private var newStep = ""
    @State private var detail: TodoLogic.Detail = .normal
    @State private var working = false
    @State private var message: String?
    @State private var showReminder = false
    @State private var loaded = false
    @FocusState private var focus: Field?

    private enum Field { case title, step }

    init(todoID: UUID) {
        self.todoID = todoID
        let parent: UUID? = todoID
        _allSteps = Query(filter: #Predicate<Clip> { $0.parentID == parent && $0.deletedAt == nil },
                          sort: [SortDescriptor(\Clip.sortIndex), SortDescriptor(\Clip.createdAt)])
    }

    var body: some View {
        if let todo = model.clip(todoID), todo.deletedAt == nil {
            content(todo)
        } else {
            VStack(spacing: 16) {
                Text("This to-do is gone.").foregroundStyle(Palette.muted)
                Button("Close") { dismiss() }.buttonStyle(SecondaryButtonStyle())
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Palette.sheet)
        }
    }

    private func content(_ todo: Clip) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                CircleIconButton(symbol: "xmark", label: "Close") { save(todo); dismiss() }
                Spacer()
                Text("To-do").font(.system(size: 17, weight: .semibold)).foregroundStyle(Palette.text)
                Spacer()
                Menu {
                    Button { model.copy(todo) } label: { Label("Copy text", systemImage: "doc.on.doc") }
                    if todo.remindAt != nil {
                        Button { model.clearReminder(todo) } label: { Label("Remove time", systemImage: "bell.slash") }
                    }
                    Button(role: .destructive) { model.delete(todo); dismiss() } label: { Label("Delete", systemImage: "trash") }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(Palette.text)
                        .frame(width: 44, height: 44)
                        .background(Palette.raised, in: Circle())
                }
                .accessibilityLabel("More")
            }
            .padding(.horizontal, 16)
            .padding(.top, 14)
            .padding(.bottom, 6)

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    TextField("", text: $title, prompt: Text("To do").foregroundStyle(Palette.muted), axis: .vertical)
                        .font(.system(size: 26, weight: .bold))
                        .tracking(-0.5)
                        .foregroundStyle(Palette.text)
                        .focused($focus, equals: .title)
                        .submitLabel(.done)
                        .onSubmit { save(todo) }

                    Button { showReminder = true } label: {
                        HStack(spacing: 8) {
                            if let label = model.reminderLabel(for: todo) {
                                ReminderBadge(text: label, size: 15)
                            } else {
                                Label("Add a time", systemImage: "bell")
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundStyle(Palette.muted)
                            }
                            Spacer()
                            Text(todo.remindAt == nil ? "Set" : "Change")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(Palette.text)
                        }
                        .padding(.horizontal, 14)
                        .frame(minHeight: 50)
                        .fieldBackground(radius: 14)
                    }
                    .buttonStyle(.plain)

                    stepsSection(todo)
                    breakDownSection(todo)

                    Button {
                        save(todo)
                        model.complete(todo)
                    } label: {
                        Label("Mark completed", systemImage: "checkmark")
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    .padding(.top, 4)
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 32)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .background(Palette.sheet)
        .onAppear {
            guard !loaded else { return }
            loaded = true
            title = todo.content
        }
        .onDisappear { save(todo) }
        .sheet(isPresented: $showReminder) {
            ReminderSheet(initialDate: todo.remindAt, initialRule: todo.repeatRule) { date, rule in
                model.setReminder(todo, at: date, rule: rule)
            }
            .presentationDetents([.large])
            .sheetChrome()
        }
    }

    // MARK: Steps

    private func stepsSection(_ todo: Clip) -> some View {
        let doneCount = allSteps.filter(\.done).count
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                FieldLabel(text: "STEPS")
                Spacer()
                if let progress = TodoLogic.progress(done: doneCount, total: allSteps.count) {
                    Text(progress).font(.system(size: 12, weight: .semibold)).foregroundStyle(Palette.muted)
                }
            }
            VStack(spacing: 0) {
                ForEach(allSteps) { step in
                    StepRow(step: step)
                    Rectangle().fill(Palette.line).frame(height: 1).padding(.leading, 50)
                }
                HStack(spacing: 6) {
                    Image(systemName: "plus")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Palette.muted)
                        .frame(width: 44, height: 44)
                    TextField("", text: $newStep, prompt: Text("Add a step").foregroundStyle(Palette.muted))
                        .font(.system(size: 16))
                        .foregroundStyle(Palette.text)
                        .focused($focus, equals: .step)
                        .submitLabel(.next)
                        .onSubmit {
                            model.addStep(newStep, to: todo)
                            newStep = ""
                            focus = .step
                        }
                }
                .padding(.leading, 4)
                .frame(minHeight: 50)
            }
            .fieldBackground(radius: 16)
        }
    }

    // MARK: Break it down

    private func breakDownSection(_ todo: Clip) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Segmented(options: TodoLogic.Detail.allCases.map { ($0, $0.label, nil) }, selection: $detail)
            Button {
                Task { await breakDown(todo) }
            } label: {
                HStack(spacing: 8) {
                    if working {
                        ProgressView().tint(Palette.text)
                    } else {
                        Image(systemName: "wand.and.stars")
                    }
                    Text(working ? "Breaking it down…" : (allSteps.isEmpty ? "Break it down" : "Add more steps"))
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(SecondaryButtonStyle(height: 50))
            .disabled(working || title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            Text(message ?? "Splits this to-do into small steps you can tick off.")
                .font(.system(size: 13))
                .foregroundStyle(message == nil ? Palette.muted : Palette.reminder)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func breakDown(_ todo: Clip) async {
        save(todo)
        working = true
        message = nil
        defer { working = false }
        do {
            let steps = try await TodoAI().breakDown(todo.content, detail: detail, existing: allSteps.map(\.content))
            if steps.isEmpty {
                message = "No steps came back. Try a different level."
            } else {
                withAnimation { model.addSteps(steps, to: todo) }
                UINotificationFeedbackGenerator().notificationOccurred(.success)
                if todo.remindAt != nil { model.scheduleReminder(for: todo) }
            }
        } catch {
            message = error.localizedDescription
        }
    }

    private func save(_ todo: Clip) {
        guard todo.deletedAt == nil else { return }
        model.rename(todo, to: title)
    }
}

/// One step: a circle to tick it off (it stays, struck through), and an × to remove it.
private struct StepRow: View {
    @Environment(AppModel.self) private var model
    let step: Clip

    var body: some View {
        HStack(spacing: 6) {
            Button { withAnimation(.snappy(duration: 0.2)) { model.toggleStep(step) } } label: {
                ZStack {
                    Circle()
                        .strokeBorder(step.done ? Palette.reminder : Palette.muted, lineWidth: 2)
                        .background(Circle().fill(step.done ? Palette.reminder : .clear))
                        .frame(width: 22, height: 22)
                    if step.done {
                        Image(systemName: "checkmark").font(.system(size: 11, weight: .heavy)).foregroundStyle(.black)
                    }
                }
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(step.content)
            .accessibilityValue(step.done ? "Done" : "Not done")
            .accessibilityHint("Ticks the step off")

            Text(step.content)
                .font(.system(size: 16))
                .foregroundStyle(step.done ? Palette.muted : Palette.body)
                .strikethrough(step.done, color: Palette.muted)
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.vertical, 12)
                .accessibilityHidden(true)

            Button { withAnimation { model.deleteStep(step) } } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Palette.muted)
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Remove step \(step.content)")
        }
        .padding(.leading, 4)
    }
}

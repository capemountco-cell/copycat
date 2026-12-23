import SwiftUI

/// Quick picks on top, then one row each for date, time and repeat; a row opens in place.
/// The button spells out exactly when the reminder will go off.
struct ReminderSheet: View {
    @Environment(\.dismiss) private var dismiss
    let math = ReminderMath()
    var initialDate: Date?
    var initialRule: RepeatRule
    var onSet: (Date, RepeatRule) -> Void

    private enum Row { case date, time, repeats }

    @State private var date = Date()
    @State private var rule: RepeatRule = .once
    @State private var month = Date()
    @State private var openRow: Row?
    @State private var presets: [ReminderPreset] = []
    @State private var minuteStep = 5
    @State private var now = Date()
    @State private var loaded = false

    /// A one-off time that is already behind us. Repeating reminders simply go off next time round.
    private var hasPassed: Bool {
        math.nextOccurrence(anchor: date, rule: rule, after: now) == nil
    }

    var body: some View {
        VStack(spacing: 0) {
            topBar
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    quickPicks
                    VStack(alignment: .leading, spacing: 8) {
                        SectionLabel(text: "Or choose your own")
                        rows
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 4)
                .padding(.bottom, 12)
            }
            footer
        }
        .background(Palette.sheet)
        .onAppear(perform: load)
    }

    // MARK: Pieces

    private var topBar: some View {
        ZStack {
            Text("Remind me")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(Palette.text)
                .accessibilityAddTraits(.isHeader)
            HStack {
                Button("Cancel") { dismiss() }
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(Palette.muted)
                    .frame(minHeight: 44)
                Spacer()
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 14)
        .padding(.bottom, 10)
    }

    private var quickPicks: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
            ForEach(presets) { preset in
                let on = math.calendar.isDate(preset.date, equalTo: date, toGranularity: .minute)
                Button {
                    choose(preset.date)
                    withAnimation(.snappy(duration: 0.25)) { openRow = nil }
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(preset.label).font(.system(size: 16, weight: .semibold))
                        Text(presetTime(preset))
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(on ? Color(hex: 0x52525B) : Palette.muted)
                    }
                    .foregroundStyle(on ? .black : Palette.text)
                    .padding(.horizontal, 14)
                    .frame(maxWidth: .infinity, minHeight: 60, alignment: .leading)
                    .background(on ? Palette.text : Palette.raised, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }

    private func presetTime(_ preset: ReminderPreset) -> String {
        let time = math.timeString(preset.date)
        guard !math.calendar.isDate(preset.date, inSameDayAs: now) else { return time }
        return "\(preset.date.formatted(.dateTime.weekday(.abbreviated))) \(time)"
    }

    private var rows: some View {
        VStack(spacing: 0) {
            rowHeader(.date, title: "Date", value: math.dayLabel(date, now: now))
            if openRow == .date { monthView }
            divider
            rowHeader(.time, title: "Time", value: math.timeString(date))
            if openRow == .time {
                TimeWheel(date: Binding(get: { date }, set: { choose(math.moving($0, toDay: date)) }), minuteStep: minuteStep)
                    .frame(maxWidth: .infinity)
                    .frame(height: 200)
                    .clipped()
                    .padding(.bottom, 8)
            }
            divider
            rowHeader(.repeats, title: "Repeat", value: math.repeatLabel(rule, on: date))
            if openRow == .repeats { repeatOptions }
        }
        .background(Palette.raised)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var divider: some View {
        Rectangle().fill(Palette.line).frame(height: 1).padding(.leading, 16)
    }

    private func rowHeader(_ row: Row, title: String, value: String) -> some View {
        let open = openRow == row
        return Button {
            if row == .date { month = math.startOfMonth(date) }
            withAnimation(.snappy(duration: 0.25)) { openRow = open ? nil : row }
        } label: {
            HStack(spacing: 10) {
                Text(title).foregroundStyle(Palette.muted)
                Spacer(minLength: 8)
                Text(value).fontWeight(.semibold).foregroundStyle(Palette.text)
                Image(systemName: "chevron.down")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Palette.muted)
                    .rotationEffect(.degrees(open ? 180 : 0))
                    .accessibilityHidden(true)
            }
            .font(.system(size: 16))
            .padding(.horizontal, 16)
            .frame(minHeight: 54)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityValue(value)
        .accessibilityHint(open ? "Closes the choices" : "Shows the choices")
    }

    // MARK: Date

    private var monthView: some View {
        let columns = Array(repeating: GridItem(.flexible(), spacing: 0), count: 7)
        let atFirstMonth = month <= math.startOfMonth(now)
        return VStack(spacing: 0) {
            HStack(spacing: 0) {
                Text(math.monthTitle(month))
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Palette.text)
                    .padding(.leading, 6)
                Spacer()
                monthButton("chevron.left", label: "Previous month", by: -1)
                    .disabled(atFirstMonth)
                    .opacity(atFirstMonth ? 0.35 : 1)
                monthButton("chevron.right", label: "Next month", by: 1)
            }
            LazyVGrid(columns: columns, spacing: 0) {
                ForEach(Array(math.weekdaySymbols().enumerated()), id: \.offset) { _, symbol in
                    Text(symbol)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Palette.muted)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .frame(minHeight: 22)
                        .accessibilityHidden(true)
                }
            }
            LazyVGrid(columns: columns, spacing: 0) {
                ForEach(Array(math.monthGrid(for: month).enumerated()), id: \.offset) { _, day in
                    if let day { dayButton(day) } else { Color.clear.frame(height: 44) }
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.bottom, 10)
    }

    private func monthButton(_ symbol: String, label: String, by step: Int) -> some View {
        Button { month = math.addMonths(step, to: month) } label: {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Palette.text)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    private func dayButton(_ day: Date) -> some View {
        let on = math.calendar.isDate(day, inSameDayAs: date)
        let isToday = math.calendar.isDate(day, inSameDayAs: now)
        let isPast = day < math.calendar.startOfDay(for: now)
        return Button { choose(math.moving(date, toDay: day)) } label: {
            Text("\(math.calendar.component(.day, from: day))")
                .font(.system(size: 16, weight: on || isToday ? .semibold : .regular))
                .foregroundStyle(on ? .black : (isPast ? Palette.disabledText : Palette.text))
                .frame(width: 38, height: 38)
                .background(on ? Palette.text : .clear, in: Circle())
                .overlay { if isToday && !on { Circle().strokeBorder(Palette.muted, lineWidth: 1.5) } }
                .frame(maxWidth: .infinity, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(isPast)
        .accessibilityLabel(day.formatted(date: .complete, time: .omitted))
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    // MARK: Repeat

    private var repeatOptions: some View {
        VStack(spacing: 0) {
            ForEach(RepeatRule.allCases) { option in
                let on = option == rule
                Button {
                    now = .now
                    rule = option
                } label: {
                    HStack {
                        Text(math.repeatLabel(option, on: date))
                        Spacer()
                        if on { Image(systemName: "checkmark").font(.system(size: 14, weight: .bold)) }
                    }
                    .font(.system(size: 16))
                    .foregroundStyle(Palette.text)
                    .padding(.horizontal, 12)
                    .frame(minHeight: 46)
                    .background(on ? Palette.track : .clear, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(.horizontal, 8)
        .padding(.bottom, 8)
    }

    // MARK: Footer

    private var footer: some View {
        VStack(spacing: 10) {
            if hasPassed {
                Text("\(math.timeString(date)) today has already passed.")
                    .font(.system(size: 14))
                    .foregroundStyle(Palette.body)
            }
            Button(action: submit) {
                Text(hasPassed ? "Use tomorrow instead" : math.actionLabel(for: date, rule: rule, now: now))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .padding(.horizontal, 16)
            }
            .buttonStyle(PrimaryButtonStyle())
        }
        .padding(.horizontal, 20)
        .padding(.top, 10)
        .padding(.bottom, 12)
    }

    // MARK: Actions

    private func choose(_ newDate: Date) {
        now = .now
        date = newDate
    }

    private func submit() {
        let alreadyWarned = hasPassed
        now = .now
        if alreadyWarned {
            date = math.moving(date, toDay: math.addDays(1, to: now))
            month = math.startOfMonth(date)
            return
        }
        // The time can pass while the sheet is open; the refreshed `now` then shows the warning.
        guard !hasPassed else { return }
        onSet(date, rule)
        dismiss()
    }

    private func load() {
        guard !loaded else { return }
        loaded = true
        now = .now
        presets = math.presets(now: now)
        rule = initialRule
        // A reminder that is over starts fresh, in an hour.
        let pending = initialDate.flatMap { math.nextOccurrence(anchor: $0, rule: initialRule, after: now) }
        date = pending ?? presets[0].date
        month = math.startOfMonth(date)
        // Five-minute steps, unless the reminder already sits between them.
        minuteStep = math.calendar.component(.minute, from: date) % 5 == 0 ? 5 : 1
    }
}

/// The system time wheel. SwiftUI's DatePicker has no minute interval, so this wraps UIDatePicker.
private struct TimeWheel: UIViewRepresentable {
    @Binding var date: Date
    var minuteStep: Int

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> UIDatePicker {
        let picker = UIDatePicker()
        picker.datePickerMode = .time
        picker.preferredDatePickerStyle = .wheels
        picker.minuteInterval = minuteStep
        picker.date = date
        picker.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        picker.addTarget(context.coordinator, action: #selector(Coordinator.changed(_:)), for: .valueChanged)
        return picker
    }

    func updateUIView(_ picker: UIDatePicker, context: Context) {
        context.coordinator.parent = self
        // Compare by minute so an update never nudges the wheel while it is being turned.
        if !Calendar.current.isDate(picker.date, equalTo: date, toGranularity: .minute) { picker.date = date }
    }

    final class Coordinator: NSObject {
        var parent: TimeWheel
        init(_ parent: TimeWheel) { self.parent = parent }

        @objc func changed(_ picker: UIDatePicker) { parent.date = picker.date }
    }
}

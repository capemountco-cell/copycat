import SwiftUI

/// Pick a day, a time and how often. Amber summary says exactly when it will fire.
struct ReminderSheet: View {
    @Environment(\.dismiss) private var dismiss
    let math = ReminderMath()
    var initialDate: Date?
    var initialRule: RepeatRule
    var onSet: (Date, RepeatRule) -> Void

    @State private var day: Date = Calendar.current.startOfDay(for: .now)
    @State private var time: Date = .now
    @State private var timeChoice: String = "18:00"
    @State private var rule: RepeatRule = .once
    @State private var showCalendar = false

    private static let presetTimes: [(String, Int, Int)] = [
        ("9:00", 9, 0), ("12:00", 12, 0), ("15:00", 15, 0), ("18:00", 18, 0), ("20:00", 20, 0)
    ]

    private var chosenDate: Date {
        let cal = Calendar.current
        if timeChoice == "other" {
            let comps = cal.dateComponents([.hour, .minute], from: time)
            return math.at(hour: comps.hour ?? 9, minute: comps.minute ?? 0, on: day)
        }
        let preset = Self.presetTimes.first { $0.0 == timeChoice } ?? ("18:00", 18, 0)
        return math.at(hour: preset.1, minute: preset.2, on: day)
    }

    private var isValid: Bool {
        math.nextOccurrence(anchor: chosenDate, rule: rule, after: .now) != nil
    }

    private var summary: String {
        guard isValid else { return "That time has already passed" }
        let next = math.nextOccurrence(anchor: chosenDate, rule: rule, after: .now) ?? chosenDate
        let base = math.label(for: next, now: .now)
        return rule == .once ? base : "\(base), then \(rule.label.lowercased())"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack {
                Button("Cancel") { dismiss() }
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(Palette.muted)
                    .frame(minHeight: 44)
                Spacer()
                Text("Reminder").font(.system(size: 17, weight: .semibold)).foregroundStyle(Palette.text)
                Spacer()
                Button("Calendar") { showCalendar = true }
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Palette.text)
                    .frame(minHeight: 44)
            }

            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    FieldLabel(text: "Day")
                    Spacer()
                    Text(day.formatted(.dateTime.month(.wide).year()))
                        .font(.system(size: 12, weight: .medium)).foregroundStyle(Palette.muted)
                }
                HStack(spacing: 6) {
                    ForEach(math.week(from: .now), id: \.self) { date in
                        dayButton(date)
                    }
                }
                if !math.week(from: .now).contains(where: { Calendar.current.isDate($0, inSameDayAs: day) }) {
                    Text(day.formatted(.dateTime.weekday(.wide).month().day()))
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Palette.text)
                }
            }

            VStack(alignment: .leading, spacing: 10) {
                FieldLabel(text: "Time")
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                    ForEach(Self.presetTimes, id: \.0) { preset in
                        timeButton(id: preset.0,
                                   title: math.timeString(math.at(hour: preset.1, minute: preset.2, on: .now)))
                    }
                    timeButton(id: "other", title: timeChoice == "other" ? math.timeString(time) : "Other…")
                }
                if timeChoice == "other" {
                    DatePicker("Time", selection: $time, displayedComponents: .hourAndMinute)
                        .datePickerStyle(.wheel)
                        .labelsHidden()
                        .frame(maxWidth: .infinity, maxHeight: 130)
                        .clipped()
                }
            }

            VStack(alignment: .leading, spacing: 10) {
                FieldLabel(text: "Repeat")
                Segmented(options: RepeatRule.allCases.map { ($0, $0.label, nil) }, selection: $rule)
            }

            Spacer(minLength: 0)

            VStack(spacing: 12) {
                HStack(spacing: 4) {
                    Text("You'll be notified").foregroundStyle(Palette.muted)
                    Text(summary).foregroundStyle(isValid ? Palette.reminder : Palette.muted).fontWeight(.semibold)
                }
                .font(.system(size: 14))
                .frame(maxWidth: .infinity)
                .multilineTextAlignment(.center)

                Button("Set reminder") {
                    onSet(chosenDate, rule)
                    dismiss()
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(!isValid)
                .opacity(isValid ? 1 : 0.4)
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 16)
        .padding(.bottom, 12)
        .background(Palette.sheet)
        .sheet(isPresented: $showCalendar) {
            VStack {
                DatePicker("Day", selection: $day, in: Calendar.current.startOfDay(for: .now)...,
                           displayedComponents: .date)
                    .datePickerStyle(.graphical)
                    .tint(Palette.text)
                    .padding()
                Button("Done") { showCalendar = false }
                    .buttonStyle(PrimaryButtonStyle())
                    .padding(.horizontal, 20)
            }
            .presentationDetents([.medium, .large])
            .sheetChrome()
        }
        .onAppear(perform: load)
    }

    private func load() {
        let cal = Calendar.current
        rule = initialRule
        guard let initialDate else {
            // Default: today at 6 PM, or tomorrow if that has passed.
            let sixToday = math.at(hour: 18, on: .now)
            day = cal.startOfDay(for: sixToday > .now ? .now : math.addDays(1, to: .now))
            timeChoice = "18:00"
            return
        }
        day = cal.startOfDay(for: max(initialDate, cal.startOfDay(for: .now)))
        let comps = cal.dateComponents([.hour, .minute], from: initialDate)
        if let preset = Self.presetTimes.first(where: { $0.1 == comps.hour && $0.2 == comps.minute }) {
            timeChoice = preset.0
        } else {
            timeChoice = "other"
            time = initialDate
        }
    }

    private func dayButton(_ date: Date) -> some View {
        let cal = Calendar.current
        let on = cal.isDate(date, inSameDayAs: day)
        let isToday = cal.isDateInToday(date)
        return Button { day = date } label: {
            VStack(spacing: 3) {
                Text(isToday ? "Today" : date.formatted(.dateTime.weekday(.abbreviated)))
                    .font(.system(size: 10, weight: .semibold))
                    .textCase(.uppercase)
                    .foregroundStyle(on ? Color(hex: 0x52525B) : Palette.muted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Text(date.formatted(.dateTime.day()))
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(on ? .black : Palette.text)
            }
            .frame(maxWidth: .infinity, minHeight: 64)
            .background(on ? Palette.text : Palette.raised, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(date.formatted(date: .complete, time: .omitted))
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func timeButton(id: String, title: String) -> some View {
        let on = timeChoice == id
        return Button { withAnimation(.snappy(duration: 0.2)) { timeChoice = id } } label: {
            Text(title)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(on ? .black : Palette.text)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(on ? Palette.text : Palette.raised, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

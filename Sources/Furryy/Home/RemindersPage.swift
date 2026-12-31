import FurryyCore
import SwiftUI

struct RemindersPage: View {
    @ObservedObject var model: AppModel
    @State private var showingEditor = false

    private static let presets: [(label: String, make: () -> Reminder)] = [
        ("Water every 2 hours", { Reminder(kind: .water, schedule: .every(hours: 2)) }),
        ("Stretch every hour", { Reminder(kind: .stretch, schedule: .every(hours: 1)) }),
        ("Medicine at 09:00", { Reminder(kind: .meds, schedule: .daily(minuteOfDay: 9 * 60)) }),
        ("Walk at 18:00", { Reminder(kind: .walk, schedule: .daily(minuteOfDay: 18 * 60)) }),
    ]

    var body: some View {
        PageScroll {
            HStack(alignment: .top) {
                PageHeader(
                    title: "Reminders",
                    subtitle: "Your pet says these in its own voice. You can mark one done or ask again in ten minutes.")
                Spacer()
                Button {
                    showingEditor = true
                } label: {
                    Label("New Reminder", systemImage: "plus")
                }
                .buttonStyle(.borderedProminent)
            }

            VStack(alignment: .leading, spacing: 8) {
                Text("Quick add").font(.headline)
                HStack(spacing: 8) {
                    ForEach(Self.presets, id: \.label) { preset in
                        Button(preset.label) { model.data.reminders.append(preset.make()) }
                            .buttonStyle(.bordered)
                            .buttonBorderShape(.capsule)
                    }
                }
            }

            if model.data.reminders.isEmpty {
                ContentUnavailableView(
                    "No reminders yet", systemImage: "bell",
                    description: Text("Add one for water, walks, medicine, vet visits or birthdays."))
                    .frame(maxWidth: .infinity)
                    .padding(.top, 30)
            } else {
                VStack(spacing: 0) {
                    ForEach($model.data.reminders) { $reminder in
                        ReminderRow(reminder: $reminder, model: model)
                        if reminder.id != model.data.reminders.last?.id {
                            Divider().padding(.leading, 56)
                        }
                    }
                }
                .card()
            }

            if model.data.pets.isEmpty, !model.data.reminders.isEmpty {
                Label("Reminders are spoken by a pet. Adopt one to hear them.", systemImage: "info.circle")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
        .sheet(isPresented: $showingEditor) {
            ReminderEditor { model.data.reminders.append($0) }
        }
    }
}

private struct ReminderRow: View {
    @Binding var reminder: Reminder
    @ObservedObject var model: AppModel

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: reminder.kind.symbol)
                .font(.body)
                .foregroundStyle(.white)
                .frame(width: 32, height: 32)
                .background(Theme.accent.gradient, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(reminder.title).font(.body.weight(.medium))
                Text(detail).font(.subheadline).foregroundStyle(.secondary)
            }
            Spacer()
            Toggle("Enabled", isOn: $reminder.enabled)
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
            Menu {
                Button("Mark Done Now") { model.completeReminder(reminder.id) }
                Divider()
                Button("Delete", role: .destructive) {
                    let id = reminder.id
                    model.data.reminders.removeAll { $0.id == id }
                }
            } label: {
                Image(systemName: "ellipsis.circle")
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .accessibilityLabel("More actions for \(reminder.title)")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    private var detail: String {
        var text = reminder.scheduleDescription()
        if reminder.enabled, let due = reminder.nextDue() {
            if due <= Date() {
                text += " · due now"
            } else {
                text += " · next \(due.formatted(.relative(presentation: .named)))"
            }
        }
        return text
    }
}

private struct ReminderEditor: View {
    var onSave: (Reminder) -> Void

    private enum Repeat: String, CaseIterable {
        case daily = "Every day"
        case hourly = "Every few hours"
        case weekly = "Every week"
        case once = "One time"
    }

    @Environment(\.dismiss) private var dismiss
    @State private var kind = ReminderKind.water
    @State private var title = ReminderKind.water.defaultTitle
    @State private var repeats = Repeat.daily
    @State private var time = Calendar.current.date(bySettingHour: 9, minute: 0, second: 0, of: Date()) ?? Date()
    @State private var hours = 2
    @State private var weekday = Calendar.current.component(.weekday, from: Date())
    @State private var date = Date().addingTimeInterval(3600)

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Picker("About", selection: $kind) {
                    ForEach(ReminderKind.allCases, id: \.self) { kind in
                        Label(kind.defaultTitle, systemImage: kind.symbol).tag(kind)
                    }
                }
                TextField("What should your pet say?", text: $title)
                Picker("Repeat", selection: $repeats) {
                    ForEach(Repeat.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                switch repeats {
                case .daily:
                    DatePicker("At", selection: $time, displayedComponents: .hourAndMinute)
                case .hourly:
                    Stepper("Every \(hours) hour\(hours == 1 ? "" : "s")", value: $hours, in: 1...24)
                case .weekly:
                    Picker("On", selection: $weekday) {
                        ForEach(Array(Calendar.current.weekdaySymbols.enumerated()), id: \.offset) { index, name in
                            Text(name).tag(index + 1)
                        }
                    }
                    DatePicker("At", selection: $time, displayedComponents: .hourAndMinute)
                case .once:
                    DatePicker("When", selection: $date, in: Date()...)
                }
            }
            .formStyle(.grouped)
            .onChange(of: kind) { old, new in
                if title.isEmpty || title == old.defaultTitle { title = new.defaultTitle }
            }

            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Add Reminder") {
                    onSave(Reminder(title: cleanTitle, kind: kind, schedule: schedule))
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
            }
            .padding(16)
        }
        .frame(width: 440, height: 360)
        .tint(Theme.accent)
    }

    private var cleanTitle: String {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? kind.defaultTitle : trimmed
    }

    private var schedule: ReminderSchedule {
        let parts = Calendar.current.dateComponents([.hour, .minute], from: time)
        let minute = (parts.hour ?? 9) * 60 + (parts.minute ?? 0)
        switch repeats {
        case .daily: return .daily(minuteOfDay: minute)
        case .hourly: return .every(hours: hours)
        case .weekly: return .weekly(weekday: weekday, minuteOfDay: minute)
        case .once: return .once(date)
        }
    }
}

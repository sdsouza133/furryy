import AppKit
import FurryyCore
import SwiftUI

struct SettingsPage: View {
    @ObservedObject var model: AppModel
    @State private var opensAtLogin = LoginItem.isEnabled
    @State private var loginMessage: String?

    var body: some View {
        Form {
            Section {
                Picker("How talkative", selection: $model.data.settings.chattiness) {
                    ForEach(Chattiness.allCases, id: \.self) { Text($0.displayName).tag($0) }
                }
                .pickerStyle(.segmented)
                Toggle("Type along when I type", isOn: $model.data.settings.reactToTyping)
                Picker("Tricks by themselves", selection: $model.data.settings.trickPace) {
                    ForEach(TrickPace.allCases, id: \.self) { Text($0.displayName).tag($0) }
                }
                .pickerStyle(.segmented)
                Toggle("Hide during full-screen apps", isOn: $model.data.settings.hideInFullScreen)
            } header: {
                Text("Behaviour")
            } footer: {
                Text("Furryy never sees what you type. It only asks macOS how long ago the last key was pressed, and needs no special permission.")
            }

            Section("Quiet hours") {
                Toggle("Stay silent at set times", isOn: $model.data.settings.quietHours.enabled)
                if model.data.settings.quietHours.enabled {
                    DatePicker("From", selection: minuteBinding(\.startMinute), displayedComponents: .hourAndMinute)
                    DatePicker("Until", selection: minuteBinding(\.endMinute), displayedComponents: .hourAndMinute)
                }
            }

            Section("General") {
                Toggle("Open Furryy when I log in", isOn: loginBinding)
                if let loginMessage {
                    Text(loginMessage).font(.callout).foregroundStyle(.orange)
                }
                LabeledContent("Your data") {
                    Button("Show in Finder") {
                        NSWorkspace.shared.activateFileViewerSelecting([model.store.directory])
                    }
                }
            }
        }
        .formStyle(.grouped)
    }

    private var loginBinding: Binding<Bool> {
        Binding(
            get: { opensAtLogin },
            set: { on in
                do {
                    try LoginItem.setEnabled(on)
                    loginMessage = nil
                } catch {
                    loginMessage = "This only works from the Furryy app in your Applications folder."
                }
                opensAtLogin = LoginItem.isEnabled
            })
    }

    /// Edits a "minutes after midnight" setting with a time picker.
    private func minuteBinding(_ keyPath: WritableKeyPath<QuietHours, Int>) -> Binding<Date> {
        Binding(
            get: {
                let minute = model.data.settings.quietHours[keyPath: keyPath]
                return Calendar.current.date(bySettingHour: minute / 60, minute: minute % 60, second: 0, of: Date()) ?? Date()
            },
            set: { date in
                let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
                model.data.settings.quietHours[keyPath: keyPath] = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
            })
    }
}

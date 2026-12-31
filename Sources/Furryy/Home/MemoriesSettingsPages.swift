import AppKit
import FurryyCore
import SwiftUI

// MARK: Memories

struct MemoriesPage: View {
    @ObservedObject var model: AppModel
    @State private var draft = ""
    @State private var confirmingForget = false

    var body: some View {
        PageScroll {
            PageHeader(
                title: "Memories",
                subtitle: "What your pets remember about you. They pick these up in chat, and you can add or remove any of them. Stored only on this Mac.")

            HStack {
                TextField("Tell your pets something to remember", text: $draft)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit(add)
                Button("Remember", action: add)
                    .buttonStyle(.borderedProminent)
                    .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }

            if model.data.memories.isEmpty {
                ContentUnavailableView(
                    "Nothing remembered yet", systemImage: "brain.head.profile",
                    description: Text("Try telling a pet \"my name is…\" or \"remember that the vet is on Friday\"."))
                    .frame(maxWidth: .infinity)
                    .padding(.top, 30)
            } else {
                VStack(spacing: 0) {
                    ForEach(model.data.memories.reversed()) { memory in
                        HStack(alignment: .firstTextBaseline) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(memory.text)
                                Text(memory.createdAt.formatted(date: .abbreviated, time: .omitted))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Button {
                                model.data.memories.removeAll { $0.id == memory.id }
                            } label: {
                                Image(systemName: "trash")
                            }
                            .buttonStyle(.borderless)
                            .help("Forget this")
                            .accessibilityLabel("Forget: \(memory.text)")
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 9)
                        if memory.id != model.data.memories.first?.id {
                            Divider().padding(.leading, 14)
                        }
                    }
                }
                .card()

                Button("Forget Everything…", role: .destructive) { confirmingForget = true }
                    .confirmationDialog("Forget all \(model.data.memories.count) memories?", isPresented: $confirmingForget) {
                        Button("Forget Everything", role: .destructive) { model.data.memories.removeAll() }
                    } message: {
                        Text("This can't be undone.")
                    }
            }
        }
    }

    private func add() {
        model.remember(draft)
        draft = ""
    }
}

// MARK: Settings

struct SettingsPage: View {
    @ObservedObject var model: AppModel
    @State private var keyDraft = ""
    @State private var keyMessage: String?
    @State private var opensAtLogin = LoginItem.isEnabled
    @State private var loginMessage: String?

    var body: some View {
        Form {
            Section {
                Picker("How chatty", selection: $model.data.settings.chattiness) {
                    ForEach(Chattiness.allCases, id: \.self) { Text($0.displayName).tag($0) }
                }
                .pickerStyle(.segmented)
                Toggle("Type along when I type", isOn: $model.data.settings.reactToTyping)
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

            Section {
                Toggle("Use Claude for conversations", isOn: useClaudeBinding)
                if model.data.settings.useClaude {
                    if model.hasAPIKey {
                        LabeledContent("API key") {
                            HStack {
                                Label("Saved in your Keychain", systemImage: "checkmark.seal.fill")
                                    .foregroundStyle(.green)
                                Button("Remove") { model.removeAPIKey() }
                            }
                        }
                    } else {
                        LabeledContent("API key") {
                            HStack {
                                SecureField("sk-ant-…", text: $keyDraft)
                                    .textFieldStyle(.roundedBorder)
                                    .frame(maxWidth: 260)
                                    .onSubmit(saveKey)
                                Button("Save", action: saveKey)
                                    .disabled(keyDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                            }
                        }
                        if let keyMessage {
                            Text(keyMessage).font(.callout).foregroundStyle(.orange)
                        }
                        Link("Get a key from the Claude Console", destination: URL(string: "https://platform.claude.com/settings/keys")!)
                    }
                    Picker("Model", selection: $model.data.settings.claudeModel) {
                        ForEach(ClaudeChatEngine.models, id: \.id) { Text($0.label).tag($0.id) }
                    }
                }
            } header: {
                Text("Brain")
            } footer: {
                Text("Without a key, pets use a small built-in brain that works offline and is free. With a key, each message you send, your recent chat and your pets' memories go to Anthropic to write the reply, and your Anthropic account is billed for it.")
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

    private var useClaudeBinding: Binding<Bool> {
        Binding(
            get: { model.data.settings.useClaude },
            set: { on in
                model.data.settings.useClaude = on
                if on { model.loadAPIKey() }
            })
    }

    private func saveKey() {
        keyMessage = model.saveAPIKey(keyDraft) ? nil : "The key could not be saved to the Keychain."
        keyDraft = ""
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

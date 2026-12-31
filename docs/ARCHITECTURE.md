# Architecture

Furryy is a Swift package with two parts.

## FurryyCore (logic, fully tested)

| File | Job |
| --- | --- |
| `Models.swift` | Pet, memory, chat message, settings and the saved `AppData` |
| `PetCatalog.swift` | The twelve built-in pets |
| `PetBrain.swift` | Decides what a pet is doing: idle, typing, napping, petted, greeting, held |
| `PetPack.swift` | Finds and reads pets made of video loops |
| `Reminder.swift` | Schedules, due checks, snooze, quiet hours |
| `MemoryBook.swift` | Tidies and de-duplicates memories |
| `Phrasebook.swift` | The short lines pets say by themselves |
| `ChatEngine.swift` | The chat interface and the offline brain |
| `ClaudeChatEngine.swift` | Chat through the Claude Messages API |
| `DataStore.swift` | Reads and writes `state.json` and photos |

`PetBrain` is a pure state machine. The app gives it the time and two numbers from macOS (seconds since the last key, seconds since any input) twice a second, and it returns events.

## Furryy (the app)

| Folder | Job |
| --- | --- |
| `App/` | Start-up, the menu bar item, and `AppModel`, the single source of truth for the interface |
| `Pet/` | Drawing (`PetPainter`, `PetPose`) and the floating pet windows |
| `Chat/` | The chat panel |
| `Home/` | The main window: pets, adopt, reminders, memories, settings |
| `System/` | Everything that touches macOS: input timing, full-screen check, login item, Keychain, photo cut-out |
| `Support/` | Design tokens and the snapshot tools |

## Decisions

- **Pets are drawn in code**, not stored as images. Every pose is a function of time, so motion is smooth at any size and the app stays small.
- **Pet packs play HEVC with alpha** through `AVPlayerLayer`, which decodes in hardware. Clips fade into each other only once the next one has a picture, and rest while the window cannot be seen.
- **One floating panel per pet.** Panels are borderless, transparent, non-activating and join every Space, so a pet never steals focus.
- **No keyboard monitoring.** `CGEventSource.secondsSinceLastEventType` tells us how long ago a key was pressed and nothing else, so no Accessibility or Input Monitoring permission is needed.
- **One JSON file.** Decoding is lenient so older files keep loading. A damaged file is moved aside, never deleted.
- **Claude is optional.** Without a key the offline brain answers. With a key, a failed request falls back to the offline brain and says so. Memories come back as `REMEMBER:` lines that are removed before the reply is shown.

## Developer tools

- `Furryy --snapshot <folder>` draws every pet in every mood.
- `Furryy --cutout <photo> <png>` runs the photo cut-out on one file.
- `Furryy --demo-shots <folder>` walks through the app and saves pictures of each page.
- `FURRYY_DATA_DIR=<folder>` keeps test data away from your real pets.

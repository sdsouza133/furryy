# Furryy

A small, kind desktop pet for your Mac. It sits above your windows, naps when you step away, types along when you type, purrs when you stroke it, does tricks, and reminds you of the things you asked it to.

![Twelve pets in six moods](docs/images/pets.png)

## What it does

- **Lives on your desktop.** Drag a pet anywhere. It stays above other windows and never takes keyboard focus.
- **Your own cat or dog.** Drop in a photo and Furryy cuts your pet out of the background and brings it to life. The photo never leaves your Mac.
- **Fully animated real pets.** A pet pack turns a real pet into see-through 3D-film loops for sitting, sleeping, typing, waving and being cuddled. See [docs/PET-PACKS.md](docs/PET-PACKS.md).
- **Twelve drawn friends.** Cats, dogs, rabbits, birds, a fox and a bear, each with a personality.
- **Reacts to you.** Types on a tiny laptop while you type, naps after a few quiet minutes, waves when you come back, purrs when stroked.
- **Does tricks.** Runs across the screen, runs off to bring you a twig, plays ball, rolls over, chases its tail and bows to play.
- **Gentle reminders.** Water, stretch, meds, feeding, walks, vet visits, birthdays, with Done and Snooze.
- **Stays out of the way.** Quiet hours, "quiet for an hour", and it hides when an app is full screen.

![Adopt page](docs/images/adopt.png)

## Privacy

- No account, no sign-in, no tracking, no payments.
- Furryy never reads what you type. It only asks macOS how many seconds ago the last key was pressed, which needs no permission.
- Photos are cut out on your Mac with Apple's Vision framework.
- Everything is saved in `~/Library/Application Support/Furryy`. Furryy never uses the internet.

## Install and run

Needs macOS 14 or later and Swift 6 (Xcode 16, or the Command Line Tools).

```bash
make app     # builds dist/Furryy.app
make open    # builds and opens it
```

Look for the paw in the menu bar. Other commands: `make run` (debug build), `make test`, `make snapshot` (draws every pet to `build/snapshots`), `make help`.

The app runs on Apple chip and Intel Macs. On another Mac, the first open needs System Settings > Privacy & Security > Open Anyway. An Apple Developer ID removes that step; see [docs/RELEASING.md](docs/RELEASING.md).

## Using it

| Do this | To |
| --- | --- |
| Drag | Move the pet |
| Click | See a surprise trick |
| Point at it | Get a button for each trick |
| Stroke (move the pointer back and forth) | Pet it |
| Drag and let go fast | Send it running across the screen and back |
| Right-click (two-finger click, or Control-click) | Tricks, nap, size, hide, open Furryy, quit |

## Project layout

```
Sources/FurryyCore   Logic with no user interface: pet behaviour, tricks, reminders, saving
Sources/Furryy       The Mac app: windows, drawing, pages, system access
Tests/FurryyCoreTests  Unit tests for FurryyCore
scripts/bundle.sh    Builds Furryy.app
docs/                Architecture and release notes
```

More in [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) and [CONTRIBUTING.md](CONTRIBUTING.md).

## Not built yet

- A photo dropped into the app moves as one cut-out (breathing, bouncing, tilting). Fully animated pets are made outside the app as pet packs.
- No pet sharing or gallery.
- No licence has been chosen yet, so all rights are reserved for now.

# Contributing

## Workflow

1. Branch from `main`: `feat/…`, `fix/…`, `docs/…` or `chore/…`.
2. Keep each pull request to one change.
3. Run `make test` and `make build` before you push.
4. Open a pull request and fill in the template. CI must pass and the review comments must be answered before merging.
5. Squash-merge. Write the title as a [Conventional Commit](https://www.conventionalcommits.org) (`feat: …`, `fix: …`).
6. Add a line to `CHANGELOG.md` for anything a user would notice.

## Code rules

- Behaviour goes in `FurryyCore` with a test. `FurryyCore` must not import AppKit or SwiftUI.
- Time and randomness are passed in, never read inside the logic, so tests give the same result every run.
- Colours, fonts and spacing come from `Theme`. Follow Apple's Human Interface Guidelines: system materials, SF Rounded, SF Symbols, and respect Reduce Motion.
- Text the user reads is short, plain and kind.
- Never log or save what the user types outside the chat they wrote it in. Never add analytics.

## Checking how it looks

`make snapshot` draws every pet in every mood to `build/snapshots/pets.png`. Attach it to a pull request that changes the art.

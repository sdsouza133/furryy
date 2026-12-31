# Releasing

1. Move the `Unreleased` notes in `CHANGELOG.md` under a new version heading.
2. Build: `VERSION=0.1.0 make app`. This produces `dist/Furryy.app`, signed for this Mac only.
3. To share it with other people, sign and notarise it with an Apple Developer ID:

   ```bash
   codesign --force --options runtime --sign "Developer ID Application: NAME (TEAMID)" dist/Furryy.app
   ditto -c -k --keepParent dist/Furryy.app dist/Furryy.zip
   xcrun notarytool submit dist/Furryy.zip --keychain-profile furryy --wait
   xcrun stapler staple dist/Furryy.app
   ```

4. Tag the commit (`git tag v0.1.0 && git push --tags`) and attach the zip to a GitHub release.

Without step 3, other people must allow the app once in System Settings > Privacy & Security > Open Anyway. For one or two people that is fine: `make gift PACKS=folder` builds a disk image with those steps written inside.

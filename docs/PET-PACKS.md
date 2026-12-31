# Pet packs: turning a real pet into a moving one

A pack is a folder of short see-through loops, one per activity. The app plays the right one.

## Steps

1. **Collect photos.** Face from the front, whole body from the side, back and tail. Video frames help for angles.
2. **Main picture.** Give an image model (we used Gemini 3 Pro Image) all the photos and ask for the pet sitting, whole body in view, on flat `#00B140` green with no shadow. Check it against the photos. Markings and eye colour go wrong first.
3. **One picture per activity**, made from the main picture: `napping`, `typing`, `petted`, `greeting`, `held`. Ask for the same size, light and camera height. Look at every one before paying for video.
4. **Loops.** Give an image-to-video model (we used Kling 4.5) the same picture as first and last frame, 5 seconds, camera locked. That makes the loop seamless.
   Tricks are optional: `playing`, `rolling`, `spinning` and `bowing` start and end on the **idle** picture, so they flow in and out of sitting. `fetching` (running left with something in its mouth) and `presenting` (sitting with it, putting it down, ending on the idle picture) go together with `running`. Film anything with green leaves on `#0047FF` blue instead; the script notices. `running` needs its own side-view picture facing **left**, running in place; the app moves the window and flips it.
5. **Build the pack.** Name the clips after the activities, add a `pack.json`, and run:

   ```bash
   scripts/make-pack.sh loops/ packs/rex/
   ```

   A clip with something shiny in it can lose part of it with the green. `KEY_typing=0.06` in front of the command removes less. This removes the green, stands every pose on the same ground line and writes HEVC with alpha.
6. **Build the app with it:** `PACKS=packs make app`. Or drop the pack in `~/Library/Application Support/Furryy/packs/`.

```json
{
  "name": "Rex",
  "species": "dog",
  "personality": "playful",
  "tagline": "A good boy",
  "hello": "Hi! It's me, Rex!",
  "iconX": 0.5,
  "iconY": 0.33
}
```

`iconX` and `iconY` are where the face is in the idle picture, from 0 to 1. The app icon is centred there.

One pet costs about $8 at December 2026 prices: roughly $0.15 per picture and $1 per loop, retries included.

Keep packs and photos of real pets out of this repository. It is public.

#!/bin/bash
# Turns green-screen (or blue-screen, for anything with leaves) loops into a Furryy pet pack.
#
#   scripts/make-pack.sh <loops folder> <pack folder>
#
# The loops folder holds square clips named after activities (idle.mp4, typing.mp4,
# napping.mp4, petted.mp4, greeting.mp4, held.mp4) and a pack.json. Each clip should
# start and end on the same picture. Needs ffmpeg. See docs/PET-PACKS.md.
#
# SCALE_<activity>=0.88 shrinks one clip, for a pose drawn larger than the others.
# SPEED_<activity>=1.3 plays one clip faster.
# KEY_<activity>=0.05 removes less green, for a clip with something shiny in it.
set -euo pipefail

IN="$1"; OUT="$2"
SIDE=640          # 200 pt at the largest pet size, on a Retina screen
GROUND=595        # where the feet stand, matching PetPainter.ground (186 of 200)
mkdir -p "$OUT"
cp "$IN/pack.json" "$OUT/pack.json"

make_clip() {
  local name="$1" src="$IN/$1.mp4"
  local scale_var="SCALE_$name"; local scale="${!scale_var:-1}"
  local speed_var="SPEED_$name"; local rate; rate=$(awk "BEGIN{print 24*${!speed_var:-1}}")
  local key_var="KEY_$name"; local reach="${!key_var:-}"
  # Key on the green this clip really has, read from its top-left corner.
  local green
  green=$(ffmpeg -nostdin -v error -ss 1 -i "$src" -vf "crop=40:40:20:20,scale=1:1,format=rgb24" -frames:v 1 -f rawvideo - | xxd -p)
  # The filter tones down green unless it is told which channel to tone down.
  local screen=green tone="green=-1:blue=0" usual=0.09
  if [ $((16#${green:4:2})) -gt $((16#${green:2:2})) ]; then screen=blue tone="green=-0.28:blue=-1" usual=0.13; fi
  reach="${reach:-$usual}"
  local key="format=yuv444p,chromakey=0x$green:$reach:$reach,despill=type=$screen:mix=0.6:expand=0.1:$tone,format=rgba"
  local size; size=$(awk "BEGIN{print int($SIDE*$scale/2)*2}")
  local x=$(( (SIDE - size) / 2 )) y=$(( SIDE - size ))
  if [ "$name" != held ]; then
    # Stand every pose on the same ground line. A running pet touches the ground only now and
    # then, so look at a whole stride for its lowest paw.
    local bottom look=1
    case "$name" in running|fetching) look=40 ;; esac
    bottom=$(ffmpeg -nostdin -hide_banner -i "$src" -vf "$key,scale=$size:$size,format=yuva444p,alphaextract,bbox=min_val=128" -frames:v "$look" -an -f null - 2>&1 | grep -o ' y2:[0-9]*' | cut -d: -f2 | sort -n | tail -1)
    y=$(( GROUND - bottom ))
  fi
  # A paw or a ball that leaves the picture fades at the sides instead of being cut off.
  # The last frame repeats the first, so drop it to keep the loop smooth.
  local frames; frames=$(ffprobe -v error -select_streams v -show_entries stream=nb_frames -of csv=p=0 "$src")
  ffmpeg -nostdin -v error -y -f lavfi -i "color=black@0:s=${SIDE}x${SIDE}:r=$rate,format=rgba" -r "$rate" -i "$src" \
    -filter_complex "
      [1]$key,scale=$size:$size:flags=lanczos[pet];
      [0][pet]overlay=$x:$y:format=rgb:shortest=1,format=rgba,split[full][copy];
      color=black:s=${SIDE}x${SIDE}:r=$rate,format=gray,trim=end_frame=1,geq=lum='255*min(1\\,min(X\\,W-1-X)/18)',loop=-1:1[sides];
      [copy]alphaextract,format=gray[alpha];
      [alpha][sides]blend=all_mode=multiply:shortest=1[soft];
      [full][soft]alphamerge,format=bgra" \
    -frames:v $((frames - 1)) -an -c:v hevc_videotoolbox -q:v 70 -alpha_quality 0.9 -tag:v hvc1 "$OUT/$name.mov"
  if [ "$name" = idle ]; then
    ffmpeg -nostdin -v error -y -i "$src" -vf "$key,scale=$SIDE:$SIDE:flags=lanczos" -frames:v 1 "$OUT/poster.png"
  fi
  echo "made $name.mov (scale $scale, y $y)"
}

# Four at a time: the hardware encoder turns away more than a handful of jobs at once.
failed=0 pids=()
for src in "$IN"/*.mp4; do
  make_clip "$(basename "$src" .mp4)" & pids+=($!)
  if [ "${#pids[@]}" -ge 4 ]; then wait "${pids[0]}" || failed=1; pids=("${pids[@]:1}"); fi
done
for pid in "${pids[@]}"; do wait "$pid" || failed=1; done
[ "$failed" = 0 ] || { echo "A clip could not be made." >&2; exit 1; }

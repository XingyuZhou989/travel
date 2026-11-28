#!/usr/bin/env bash
# Make a web copy of a travel clip.
#
#   scripts/encode.sh <input video> <name> [crop]
#   scripts/encode.sh ~/Desktop/Palm_Springs.mov palm-springs
#
# Cuts away the black bars the editing app left around the footage, keeps a 16:9 frame,
# scales it to 1920x1080, and writes videos/<name>.mp4 plus a poster still videos/<name>.jpg.
# The page adds thin black "movie" bars itself (the --bar setting in _sass/travel.scss).
#
# The footage area is found automatically. To override it, pass ffmpeg's crop as w:h:x:y,
# e.g. 2160:1216:0:1312.

set -euo pipefail

in="$1"
name="$2"
crop="${3:-}"
root="$(cd "$(dirname "$0")/.." && pwd)"
out="$root/videos"
mkdir -p "$out"

# Which ffmpeg: $FFMPEG if set, else one on PATH, else the prebuilt one the imageio-ffmpeg
# Python package ships (already installed in a venv under ~/Documents/Codex).
if [[ -z "${FFMPEG:-}" ]]; then
  if command -v ffmpeg >/dev/null 2>&1; then
    FFMPEG=ffmpeg
  else
    FFMPEG=$(find "$HOME/Documents/Codex" -path "*imageio_ffmpeg/binaries/ffmpeg-*" -type f -perm -u+x 2>/dev/null | sort | tail -1)
  fi
fi
if [[ -z "$FFMPEG" ]]; then
  echo "No ffmpeg found. Install one (pip install imageio-ffmpeg, or brew install ffmpeg) or set FFMPEG=/path/to/ffmpeg." >&2
  exit 1
fi
ffmpeg() { "$FFMPEG" "$@"; }

if [[ -z "$crop" ]]; then
  # reset=0 keeps growing the box over the whole clip, so one dark frame cannot shrink it.
  detected=$(ffmpeg -hide_banner -nostats -i "$in" -vf "cropdetect=limit=16:round=2:reset=0" -an -f null - 2>&1 \
    | grep -o 'crop=[0-9:]*' | tail -1 | cut -d= -f2)
  IFS=: read -r dw dh dx dy <<< "$detected"
  # Full width, exactly 16:9 tall, centred on the detected footage.
  h=$(( (dw * 9 / 16) / 2 * 2 ))
  y=$(( dy + dh / 2 - h / 2 ))
  (( y < 0 )) && y=0
  crop="$dw:$h:0:$y"
  echo "footage found at $detected -> cropping $crop"
fi

# H.264 Main profile, level 4.0, 3 reference frames: the settings every phone's hardware decoder
# and in-app browser (WeChat, Instagram, ...) supports. Higher levels play on desktops but can
# freeze the picture on phones while the audio keeps going. Keyframes every 2 s for quick starts and seeks.
# CRF 19 and a 15 Mbps peak cap (level 4.0 allows 20) keep quality at or above the earlier High-profile encodes.
ffmpeg -hide_banner -loglevel error -y -i "$in" \
  -vf "crop=$crop,scale=1920:1080:flags=lanczos,setsar=1" \
  -c:v libx264 -preset slow -crf 19 -profile:v main -level:v 4.0 -pix_fmt yuv420p \
  -x264-params ref=3:bframes=2:keyint=60:min-keyint=30 -maxrate 15M -bufsize 20M \
  -c:a aac -b:a 128k -ar 48000 -ac 2 \
  -map_metadata -1 -movflags +faststart \
  "$out/$name.mp4"

ffmpeg -hide_banner -loglevel error -y -ss 1 -i "$in" -frames:v 1 \
  -vf "crop=$crop,scale=1280:720:flags=lanczos" -q:v 3 \
  "$out/$name.jpg"

ls -lh "$out/$name.mp4" "$out/$name.jpg"

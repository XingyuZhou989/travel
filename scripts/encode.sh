#!/usr/bin/env bash
# Make a web copy of a travel clip.
#
#   scripts/encode.sh <input video> <name> [crop]
#   scripts/encode.sh ~/Desktop/Palm_Springs.mov palm-springs
#
# Cuts away the black bars the editing app left around the footage, keeps a 16:9 frame,
# scales it to 1920x1080, and writes videos/<name>.mp4 plus a poster still videos/<name>.jpg.
# The page adds thin black "movie" bars itself (the --frame and --picture settings in _sass/travel.scss).
#
# The footage area is found automatically. To override it, pass ffmpeg's crop as w:h:x:y,
# e.g. 2160:1216:0:1312.
#
# End cards: if the clip ends with black and then a small block of text (scripts/find_end_card.py),
# the black ending is cropped separately so the card sits at exactly the middle of the page,
# whatever the clip's footage position and its `focus` in _data/videos.yml. The focus is read from
# that file (set FOCUS=<0-100> to override), so after changing a clip's focus, run this again.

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

# (ffmpeg -i with no output exits with an error by design, hence the || true.)
in_h=$(ffmpeg -hide_banner -i "$in" 2>&1 | grep -m1 -oE 'Video: .*' | grep -oE '[0-9]{2,5}x[0-9]{2,5}' | head -1 | cut -dx -f2 || true)

# End card ("To be continued" etc.): if the clip ends with black and then only a small block of
# text, find the frame where that ending starts and the rows the text covers.
card=$(ffmpeg -nostdin -v error -i "$in" -an -vf "scale=270:$in_h:flags=area,format=gray" -f rawvideo - \
  | python3 -I "$root/scripts/find_end_card.py" 270 "$in_h")

if [[ -z "$crop" ]]; then
  # Look for the footage only before the end card, so the card can never widen the crop.
  # reset=0 keeps growing the box over the whole clip, so one dark frame cannot shrink it.
  trim=""
  [[ -n "$card" ]] && trim="trim=end_frame=${card%% *},"
  detected=$(ffmpeg -hide_banner -nostats -i "$in" -vf "${trim}cropdetect=limit=16:round=2:reset=0" -an -f null - 2>&1 \
    | grep -o 'crop=[0-9:]*' | tail -1 | cut -d= -f2)
  IFS=: read -r dw dh dx dy <<< "$detected"
  # Full width, exactly 16:9 tall, centred on the detected footage.
  h=$(( (dw * 9 / 16) / 2 * 2 ))
  y=$(( dy + dh / 2 - h / 2 ))
  (( y < 0 )) && y=0
  crop="$dw:$h:0:$y"
  echo "footage found at $detected -> cropping $crop"
fi
IFS=: read -r cw ch cx cy <<< "$crop"

# The page shows each clip as a 2:1 picture cut from the 16:9 file; the clip's `focus` in
# _data/videos.yml decides which rows (object-position in _sass/travel.scss). To put every end card
# at exactly the same height on the page, the black ending gets its own crop window, chosen so
# the middle of the card lands in the middle of the rows the page shows. Only black and the card
# are on screen from that frame on, so moving the window there changes nothing else.
video_filter="crop=$crop,scale=1920:1080:flags=lanczos,setsar=1"
if [[ -n "$card" ]]; then
  read -r card_start card_top card_bottom <<< "$card"
  # FOCUS overrides; otherwise read it from the clip's entry in _data/videos.yml (default 50).
  focus="${FOCUS:-}"
  if [[ -z "$focus" ]]; then
    focus=$(awk -v want="$name.mp4" '
      function done_entry() { if (hit) { print (f == "" ? 50 : f); found = 1 } hit = 0; f = "" }
      /^- / && !found { done_entry() }
      { line = $0; sub(/#.*/, "", line) }
      line ~ /^[- ]*focus:/ { v = line; sub(/^[- ]*focus:/, "", v); gsub(/[ \t]/, "", v); f = v }
      line ~ /^[- ]*file:/  { v = line; sub(/^[- ]*file:/, "", v);  gsub(/[ \t]/, "", v); if (v == want) hit = 1 }
      END { if (!found) done_entry() }' "$root/_data/videos.yml")
    if [[ -z "$focus" ]]; then
      focus=50
      echo "Note: $name.mp4 has no entry in _data/videos.yml yet, so the end card is centred for focus 50." \
           "If you give it a different focus, run this again." >&2
    fi
  fi
  # Rows of the 1080p file the page shows: 960 for a 2:1 picture (--picture in _sass/travel.scss),
  # starting focus% of the way down the 120 rows it leaves out. The card's middle goes to their middle.
  end_y=$(awk -v t="$card_top" -v b="$card_bottom" -v f="$focus" -v ch="$ch" -v ih="$in_h" 'BEGIN {
    shown = 1920 / 2; target = (1080 - shown) * f / 100 + shown / 2
    y = (t + b) / 2 - target * ch / 1080
    y = int(y / 2 + 0.5) * 2; if (y < 0) y = 0; if (y > ih - ch) y = ih - ch
    print y }')
  fps=$(ffmpeg -hide_banner -i "$in" 2>&1 | grep -m1 -oE '[0-9.]+ fps' | cut -d' ' -f1 || true)
  echo "end card from frame $card_start (${fps:+$(awk -v n="$card_start" -v r="$fps" 'BEGIN { printf "%.2f s", n / r }')}), rows $card_top-$card_bottom" \
       "-> ending cropped at y=$end_y so the card sits in the middle of the page (focus $focus)"
  video_filter="split=2[main][ending];
    [main]trim=end_frame=$card_start,setpts=PTS-STARTPTS,crop=$crop,scale=1920:1080:flags=lanczos,setsar=1[a];
    [ending]trim=start_frame=$card_start,setpts=PTS-STARTPTS,crop=$cw:$ch:$cx:$end_y,scale=1920:1080:flags=lanczos,setsar=1[b];
    [a][b]concat=n=2:v=1:a=0"
fi

# Quality first: H.264 High profile at CRF 16 with no bitrate cap. That spends about as many bits
# as the source export itself, so the copy is as close to the original as H.264 at 1080p gets
# (each CRF step lower adds ~13% size for ~0.65 dB). Keyframes every 2 s for quick starts and seeks.
# The audio is copied untouched when the source is already AAC, so it is never re-compressed.
# (ffmpeg -i with no output exits with an error; under pipefail that would fail the test, so read its text first.)
in_info=$(ffmpeg -hide_banner -i "$in" 2>&1 || true)
if grep -q 'Audio: aac' <<< "$in_info"; then
  audio=(-c:a copy)
else
  audio=(-c:a aac -b:a 256k)
fi
encode() {  # extra x264 rate-control options, e.g. -crf 16
  ffmpeg -hide_banner -loglevel error -y -i "$in" \
    -filter_complex "[0:v]$video_filter[v]" -map "[v]" -map "0:a?" \
    -c:v libx264 -preset slow "$@" -profile:v high -pix_fmt yuv420p \
    -x264-params keyint=60:min-keyint=30 \
    "${audio[@]}" \
    -map_metadata -1 -movflags +faststart \
    "$out/$name.mp4"
}
encode -crf 16

# GitHub refuses files over 100 MB. Very busy footage (spray, whitewater) at CRF 16 can pass that in
# 30 s, so then encode again in two passes at the bitrate that lands at 92 MB: the best quality that fits.
limit=$(( 95 * 1000 * 1000 ))
if (( $(wc -c < "$out/$name.mp4") > limit )); then
  seconds=$(ffmpeg -hide_banner -i "$out/$name.mp4" 2>&1 | grep -oE 'Duration: [0-9:.]+' | grep -oE '[0-9]+:[0-9]+:[0-9.]+' \
    | awk -F: '{ print $1 * 3600 + $2 * 60 + $3 }' || true)
  audio_kbps=$(ffmpeg -hide_banner -i "$out/$name.mp4" 2>&1 | grep -oE 'Audio: .* ([0-9]+) kb/s' | grep -oE '[0-9]+ kb/s' | cut -d' ' -f1 || true)
  video_kbps=$(awk -v s="$seconds" -v a="${audio_kbps:-320}" 'BEGIN { printf "%d", 92e6 * 8 / s / 1000 - a }')
  echo "CRF 16 came to $(( $(wc -c < "$out/$name.mp4") / 1000000 )) MB, over GitHub's limit; two-pass at ${video_kbps} kb/s to fit"
  passlog=$(mktemp -d)/x264
  ffmpeg -hide_banner -loglevel error -y -i "$in" -filter_complex "[0:v]$video_filter[v]" -map "[v]" -an \
    -c:v libx264 -preset slow -b:v "${video_kbps}k" -pass 1 -passlogfile "$passlog" -profile:v high -pix_fmt yuv420p \
    -x264-params keyint=60:min-keyint=30 -f null -
  encode -b:v "${video_kbps}k" -pass 2 -passlogfile "$passlog"
  rm -rf "$(dirname "$passlog")"
fi

# Full-size poster at high JPEG quality, so the still matches the video it stands in for.
ffmpeg -hide_banner -loglevel error -y -ss 1 -i "$in" -frames:v 1 \
  -vf "crop=$crop,scale=1920:1080:flags=lanczos" -q:v 2 \
  "$out/$name.jpg"

ls -lh "$out/$name.mp4" "$out/$name.jpg"

if (( $(wc -c < "$out/$name.mp4") > limit )); then
  echo "Warning: $name.mp4 is still over 95 MB. Trim the clip, or host it on YouTube (see the youtube field in _data/videos.yml)." >&2
fi

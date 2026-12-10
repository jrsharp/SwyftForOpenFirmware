#!/bin/bash
# Record the pictures in SHOWCASE.md:   tools/showcase.sh leap
#
# A scene, docs/showcase/NAME.scene, is a list of steps played to the
# editor under qemu; its text, NAME.txt, is put on a disk that the editor
# starts from.  The result is docs/showcase/NAME.gif.  The steps:
#
#   send TEXT SECS           keys to send (printf escapes), and how long to
#                            give qemu, which is slow, to act on them
#   show 1/100s KEYS CAPTION a frame: how long it is seen, which keys are
#                            drawn pressed (any of: left right use-front,
#                            or - for none), and the line under the screen
#   write TEXT CAPTION       plain typing: the same, but quicker, and only
#                            CAPTION under it
#   type TEXT KEYS CAPTION   send TEXT a letter at a time, with a frame for
#                            each, the letters so far added to the caption
#
# So the pace is the scene's own, not qemu's.
set -e
R=$(cd "$(dirname "$0")/.." && pwd); N=$1; D=$R/docs/showcase
[ -s "$D/$N.scene" ] || { echo "no scene $D/$N.scene"; exit 1; }
W=$(mktemp -d /tmp/swyft-show.XXXXXX); trap 'rm -rf "$W"' EXIT
ARGS=(); i=0; : > "$W/frames"
send() { ARGS+=(-t "$1" -w "$2"); }
show() { i=$((i+1)); f=$(printf '%03d' $i); ARGS+=(-s "$W/$f.png")
         printf '%s\t%s\t%s\t%s\n' "$f" "$1" "$2" "$3" >> "$W/frames"; }
type() { local n; for ((n=1; n<=${#1}; n++)); do
           send "${1:n-1:1}" "${LAG:-2}"; show "${PACE:-28}" "$2" "$3${1:0:n}"; done; }
write() { local n; for ((n=0; n<${#1}; n+=2)); do send "${1:n:2}" 1; show 12 - "$2"; done; }
TEXT=$D/$N.txt; PRE=()               # a scene may set these: PRE is more for run.sh
. "$D/$N.scene"
# (the cursor is kept from blinking: a frame could catch it off)
# the text, on a disk: only its first tracks, since OpenBIOS can read little
gcc -O1 -w -o "$W/swyftdisk" "$R/tools/swyftdisk.c" -lm
dd if=/dev/zero of="$W/show.img" bs=1k count=800 status=none
"$W/swyftdisk" -w "$W/show.img" "$TEXT" >/dev/null
truncate -s 220k "$W/show.img"
EXTRA="$W/show.img" "$R/tools/run.sh" -e 'load cd:\show.img' \
  -e 'load-base disk-mem load-size move' \
  -e '-1 disk-in? !  -1 disk-rw? !  -1 file-read? !' \
  -e ': dark cat cursorstate if cat blink then ;' -e "' dark cprim ?blinks" "${PRE[@]}" -t 'swyft\r' -w 10 "${ARGS[@]}" > "$W/log" 2>&1 || { tail -5 "$W/log"; exit 1; }
[ -z "${KEEP:-}" ] || cp "$W"/*.png "$W/log" "$KEEP"/
# the Cat's screen out of qemu's, and under it the keys and the caption
key() { # x width label down?
  local bg=#f4f1e6 fg=#222222; [ -n "$4" ] && { bg=#d9482b; fg=white; }
  printf "fill '%s' stroke '#222222' roundrectangle %d,354 %d,384 5,5 " $bg $1 $(($1+$2))
  printf "stroke none fill '%s' font-size 12 text %d,362 '%s' " $fg $(($1+8)) "$3"
}
GIF=()
while IFS=$'\t' read -r f cs keys cap; do
  case $keys in *left*) l=1;; *) l=;; esac
  case $keys in *right*) r=1;; *) r=;; esac
  case $keys in *use-front*) u=1;; *) u=;; esac
  convert "$W/$f.png" -crop 672x344+64+128 +repage -background '#c9c5b8' \
    -gravity north -extent 672x394 -gravity northwest -font DejaVu-Sans-Bold \
    -draw "$(key 10 94 'USE FRONT' $u)$(key 110 68 '◀ LEAP' $l)$(key 184 68 'LEAP ▶' $r)" \
    -font DejaVu-Sans -pointsize 17 -fill '#222222' -annotate +270+359 "$cap" "$W/g$f.png"
  GIF+=(-delay "$cs" "$W/g$f.png")
done < "$W/frames"
# one set of colours for all the frames, no dithering, and only what changed
convert "${GIF[@]}" +append -resize 25% +dither -colors 24 -unique-colors "$W/pal.png"
convert "${GIF[@]}" +dither -remap "$W/pal.png" -loop 0 -layers optimize "$D/$N.gif"
ls -l "$D/$N.gif"

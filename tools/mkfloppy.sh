#!/bin/bash
# Make build/floppy.bin, the disk the editor starts from when there is no
# floppy in a drive, out of a document:
#
#   tools/mkfloppy.sh                  disk/welcome.rtfd
#   tools/mkfloppy.sh mine.rtf b.txt   your own: RTF, RTFD, plain text or
#                                      pictures, a document on it for each
#
# disk/welcome.rtfd is a start to make your own from: open it in TextEdit.
# If there is a disk/welcome.local.rtfd (or .rtf), which is kept out of the
# repository, that is used in its place.  OUT=FILE writes it elsewhere.
#
# tools/mkdist.sh and tools/run.sh run this, so there is seldom a need to.
set -e
R=$(cd "$(dirname "$0")/.." && pwd)
OUT=${OUT:-$R/build/floppy.bin}
W=$(mktemp -d /tmp/swyft-floppy.XXXXXX); trap 'rm -rf "$W"' EXIT
if [ $# = 0 ]; then
  for f in welcome.local.rtfd welcome.local.rtf welcome.rtfd; do
    [ -e "$R/disk/$f" ] && break
  done
  set -- "$R/disk/$f"
fi
cc -O1 -w -o "$W/swyftdisk" "$R/tools/swyftdisk.c"
echo "floppy.bin: from $*"
"$W/swyftdisk" -w "$W/floppy.bin" "$@"
mkdir -p "$(dirname "$OUT")"; cp "$W/floppy.bin" "$OUT"
# the one install.sh uses, for a Mac with no compiler: always the template
SOURCE_DATE_EPOCH=0 "$W/swyftdisk" -w "$W/template.bin" "$R/disk/welcome.rtfd" 2>/dev/null
cmp -s "$W/template.bin" "$R/disk/floppy.bin" || cp "$W/template.bin" "$R/disk/floppy.bin"

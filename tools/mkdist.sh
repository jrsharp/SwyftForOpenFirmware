#!/bin/bash
# Collect everything a machine needs into build/swyft/ : copy that folder
# to a volume the firmware can read, then  boot hd:,\swyft\apple.fth
set -e
R=$(cd "$(dirname "$0")/.." && pwd)
[ -s "$R/ref/cat240/B0SC240.TXT" ] || "$R/tools/fetch-ref.sh"
rm -rf "$R/build/swyft"; mkdir -p "$R/build/swyft"
cp "$R"/src/*.fth "$R"/ref/cat240/*.TXT "$R/build/swyft/"
# the network stack for the phone, if it has been fetched
for f in $(cat "$R/tools/inet-files"); do
  [ -s "$R/ref/ofw/ofw/inet/$f.fth" ] && cp "$R/ref/ofw/ofw/inet/$f.fth" "$R/build/swyft/fw-$f.fth"
done
# the disk the editor starts from, with the boot menu on it: yours, or the
# one named (see mkfloppy.sh)
"$R/tools/mkfloppy.sh" "$@"
cp "$R/build/floppy.bin" "$R/build/swyft/"
echo "build/swyft/ is ready ($(du -sh "$R/build/swyft" | cut -f1))"

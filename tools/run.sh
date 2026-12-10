#!/bin/bash
# Build a boot volume (src/*.fth + the Cat sources in ref/cat240) and
# start it under qemu/OpenBIOS.  Arguments are passed to tools/of.sh:
#
#   tools/run.sh -i                         interactive; type  swyft  at the prompt
#   tools/run.sh -t 'swyft\r' -w 5 -t 'hello' -w 3 -s shot.png
#   tools/run.sh -g 1440x900x8 -i           try another panel size
#
# Run tools/fetch-ref.sh once first.
set -e
R=$(cd "$(dirname "$0")/.." && pwd)
[ -s "$R/ref/cat240/B0SC240.TXT" ] || { echo "run tools/fetch-ref.sh first"; exit 1; }
D=$(mktemp -d /tmp/swyft.XXXXXX); trap 'rm -rf "$D"' EXIT
cp "$R"/src/*.fth "$R"/ref/cat240/*.TXT "$D"/
for f in $(cat "$R/tools/inet-files"); do   # the network stack, if fetched
  [ -s "$R/ref/ofw/ofw/inet/$f.fth" ] && cp "$R/ref/ofw/ofw/inet/$f.fth" "$D/fw-$f.fth"
done
# OpenBIOS has too little heap to read this many files from a volume, so
# they are packed into one file (a "NAME SIZE" line, then the bytes, for
# each; a "." line ends it) that qemu puts straight into memory.  Only
# the first file, which knows how to read the pack, is on the volume, and
# picture.fth, gopher.fth, query.fth and vt.fth: they are loaded after the saved point
# (below), and a machine started from there has the pack it was saved with, not this one.
P=$(mktemp /tmp/swyft-pack.XXXXXX); V=$(mktemp -d /tmp/swyft-vol.XXXXXX)
trap 'rm -rf "$D" "$P" "$V"' EXIT
for f in "$D"/*; do
  case $(basename "$f") in gopher.fth|picture.fth|query.fth|vt.fth) continue;; esac
  printf '%s %d\n' "$(basename "$f")" "$(stat -c %s "$f")"; cat "$f"
done > "$P"
printf '.\n' >> "$P"
cp "$D/plat-openbios.fth" "$D/picture.fth" "$D/gopher.fth" "$D/query.fth" "$D/vt.fth" "$V"/
# the start-up disk (NOFLOPPY=1: none); the same goes for that
if [ -z "${NOFLOPPY:-}" ]; then
  OUT=$V/floppy.bin "$R/tools/mkfloppy.sh" >/dev/null
fi
for f in ${EXTRA:-}; do cp "$f" "$V"/; done    # more files for the volume
OPTS=()
while [ $# -gt 1 ]; do
  case $1 in -g|-m|-T|-D) OPTS+=("$1" "$2"); shift 2;; *) break;; esac
done
# a network card for the phone: OpenBIOS has no driver, src/ne2k-openbios.fth is one
export QEMUARGS="${QEMUARGS:--netdev user,id=n0 -device ne2k_pci,netdev=n0}"
# Compiling everything takes OpenBIOS many minutes, so the machine is saved
# once it has (build/snap/, a qemu snapshot) and later runs start from
# there in seconds, for as long as nothing that was compiled has changed.
# NOSNAP=1 compiles afresh and saves nothing.
SNAP=$R/build/snap; I=$D.qcow2; trap 'rm -rf "$D" "$P" "$V" "$I"' EXIT
SUM=$( { ls "$D" | grep -v -e "^gopher.fth$" -e "^picture.fth$" -e "^query.fth$" -e "^vt.fth$" | while read f; do cat "$D/$f"; done; echo "${OPTS[*]} $QEMUARGS"; } | md5sum | cut -d' ' -f1)
LOADS=(-e 'device-end' -e 'load cd:\plat-openbios.fth'
  -e 'load-base load-size evaluate' -e 'fload boot.fth'
  -e 'fload out-openbios.fth' -e 'fload ne2k-openbios.fth' -e 'fload net.fth')
if [ -n "${NOSNAP:-}" ]; then :
elif [ -s "$SNAP/vm.qcow2" ] && [ "$(cat "$SNAP/sum" 2>/dev/null)" = "$SUM" ]; then
  cp "$SNAP/vm.qcow2" "$I"             # a copy, so that runs can overlap
  QEMUARGS="$QEMUARGS -drive file=$I,if=none,id=snap -loadvm swyft"; LOADS=()
else
  qemu-img create -f qcow2 "$I" 1G >/dev/null
  QEMUARGS="$QEMUARGS -drive file=$I,if=none,id=snap"
  LOADS+=(-M 'savevm swyft' -w 5 -e 'depth drop'); SAVE=1
fi
# what is loaded after the saved point: quick to load, and quick to change
LOADS+=(-e 'fload picture.fth' -e 'fload gopher.fth' -e 'fload query.fth' -e 'fload vt.fth')
[ -n "${NOFLOPPY:-}" ] || LOADS+=(-e 'load cd:\floppy.bin'
  -e 'load-base disk-mem load-size move' -e '-1 disk-in? !  -1 file-read? !')
RC=0
"$R/tools/of.sh" -T 900 "${OPTS[@]}" -d "$V" -P "$P" "${LOADS[@]}" "$@" || RC=$?
# (qemu may take a moment to let go of the image)
for i in 1 2 3 4 5 6 7 8 9 10; do qemu-img info "$I" >/dev/null 2>&1 && break; sleep 1; done
if [ -n "${SAVE:-}" ] && qemu-img snapshot -l "$I" 2>/dev/null | grep -q swyft; then
  mkdir -p "$SNAP"; mv "$I" "$SNAP/vm.qcow2"; echo "$SUM" > "$SNAP/sum"
fi
exit $RC

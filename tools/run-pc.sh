#!/bin/bash
# Start Swyft on FirmWorks' Open Firmware for a PC, under qemu: as
# tools/run.sh, with the ROM that tools/pc-rom.sh builds.
#
#   tools/run-pc.sh -i                      interactive; type  swyft  at the prompt
#   tools/run-pc.sh -t 'swyft\r' -w 5 -t 'hello' -w 3 -s shot.png
#
# The start-up disk is made from disk/welcome-pc.rtfd; FLOPPY=FILE names
# another, and NOFLOPPY=1 is none.  NOBOOT=1 stops with only the platform
# layer loaded.
set -e
R=$(cd "$(dirname "$0")/.." && pwd)
[ -s "$R/ref/cat240/B0SC240.TXT" ] || { echo "run tools/fetch-ref.sh first"; exit 1; }
W=$(mktemp -d /tmp/swyft-pc.XXXXXX); trap 'rm -rf "$W"' EXIT
# Everything is packed into one file (a "NAME SIZE" line, then the bytes,
# for each; a "." line ends it) that qemu puts straight into memory, and
# the platform layer, which knows how to read the pack, beside it.
FILES=("$R"/src/*.fth "$R"/ref/cat240/*.TXT)
[ -s "$R/build/pc/linux.bz" ] && FILES+=("$R/build/pc/linux.bz")       # tools/pc-linux.sh
if [ -z "${NOFLOPPY:-}" ]; then
  if [ -n "${FLOPPY:-}" ]; then cp "$FLOPPY" "$W/floppy.bin"
  else
    D=$R/disk/welcome-pc.rtfd               # a PC's own: its keys, its boot menu
    [ -e "$R/disk/welcome-pc.local.rtfd" ] && D=$R/disk/welcome-pc.local.rtfd
    OUT=$W/floppy.bin "$R/tools/mkfloppy.sh" "$D" >/dev/null
  fi
  FILES+=("$W/floppy.bin")
fi
for f in "${FILES[@]}"; do
  printf '%s %d\n' "$(basename "$f")" "$(stat -c %s "$f")"; cat "$f"
done > "$W/pack"
printf '.\n' >> "$W/pack"
B=$R/src/plat-pc.fth
OPTS=()
while [ $# -gt 1 ]; do
  case $1 in -m|-T|-D) OPTS+=("$1" "$2"); shift 2;; *) break;; esac
done
export QEMUARGS="${QEMUARGS:--netdev user,id=n0 -device ne2k_pci,netdev=n0}"
LOADS=(-e 'no-page hex' -e "5f00000 $(printf %x "$(stat -c %s "$B")") evaluate")
if [ -z "${NOBOOT:-}" ]; then
  LOADS+=(-e 'fload boot.fth' -e 'fload pc-keys.fth' -e 'fload out-pc.fth' -e 'fload net-pc.fth'
    -e 'fload picture.fth' -e 'fload gopher.fth' -e 'fload query.fth' -e 'fload vt.fth' -e 'fload pc-ok.fth' -e 'fload pc-fdc.fth'
    -e 'fload pc-ufi.fth' -e 'fload pc-bcm.fth'
    -e 'fload pc-slot.fth' -e 'fload pc-wavelan.fth')
  [ -n "${NOFLOPPY:-}" ] || LOADS+=(
    -e '" floppy.bin" pack-find drop disk-mem swap move  -1 disk-in? !  -1 file-read? !'
    -e 'floppy-start')
fi
"$R/tools/of.sh" -a x86 -T 900 "${OPTS[@]}" -P "$W/pack" -B "$B" "${LOADS[@]}" "$@"

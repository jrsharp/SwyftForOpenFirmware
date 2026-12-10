#!/bin/bash
# Make build/pc/swyft-stick.img : a disk that starts Swyft on a PC with a
# BIOS.  Write it over a whole USB stick (everything on the stick is lost):
#
#   tools/pc-stick.sh
#   sudo dd if=build/pc/swyft-stick.img of=/dev/sdX bs=1M conv=fsync
#
# On it: GRUB, in the first sectors; and one FAT volume with FirmWorks'
# Open Firmware ( tools/pc-rom.sh builds it ), a file of Forth that the
# firmware runs when it has started, and every other file in one pack.
# GRUB puts the screen in a graphics mode before the firmware starts:
# GFX=WxHxD names the one to ask for first (1024x768x32 if not given).
#
#   CPU=486 tools/pc-stick.sh   for a 486 (see tools/pc-rom.sh): makes
#                               build/pc/swyft-486.img
#   tools/pc-stick.sh -q ...    try it under qemu instead: the arguments
#                               are tools/of.sh's ( -q -i ,  -q -w 60 -s a.png )
set -e
R=$(cd "$(dirname "$0")/.." && pwd)
FW=ofwgrub.elf NAME=swyft-stick.img BZ=linux.bz
[ "${CPU:-}" = 486 ] && FW=ofwgrub-486.elf NAME=swyft-486.img BZ=linux-486.bz
[ -s "$R/build/pc/$FW" ] || "$R/tools/pc-rom.sh"
[ -s "$R/ref/cat240/B0SC240.TXT" ] || "$R/tools/fetch-ref.sh"
G=/usr/lib/grub/i386-pc
[ -s "$G/boot.img" ] || { echo "GRUB for a PC's BIOS is needed (grub-pc-bin)"; exit 1; }
W=$(mktemp -d /tmp/swyft-stick.XXXXXX); trap 'rm -rf "$W"' EXIT
IMG=${IMG:-$R/build/pc/$NAME}

# the pack, and what the firmware runs: the platform layer, then the rest
if [ -n "${FLOPPY:-}" ]; then cp "$FLOPPY" "$W/floppy.bin"
else
  D=$R/disk/welcome-pc.rtfd                 # a PC's own: its keys, its boot menu
  [ -e "$R/disk/welcome-pc.local.rtfd" ] && D=$R/disk/welcome-pc.local.rtfd
  OUT=$W/floppy.bin "$R/tools/mkfloppy.sh" "$D" >/dev/null
fi
LINUX=; [ -s "$R/build/pc/$BZ" ] && { cp "$R/build/pc/$BZ" "$W/linux.bz"; LINUX=$W/linux.bz; }   # tools/pc-linux.sh
for f in "$R"/src/*.fth "$R"/ref/cat240/*.TXT "$W/floppy.bin" $LINUX; do
  printf '%s %d\n' "$(basename "$f")" "$(stat -c %s "$f")"; cat "$f"
done > "$W/swyft.pk"
printf '.\n' >> "$W/swyft.pk"
{ cat "$R/src/plat-pc.fth"; cat <<'F'
\ a square for every dot that the compiling prints
' (type behavior value type-was
: step-type ( addr len -- )
  2dup 1 = swap c@ ascii . = and if step then  type-was execute ;
step  ' step-type to (type
fload boot.fth
type-was to (type
step fload pc-keys.fth
step fload out-pc.fth
step fload net-pc.fth
step fload picture.fth
step fload gopher.fth
step fload query.fth
step fload vt.fth
step fload pc-ok.fth
step fload pc-fdc.fth
step fload pc-ufi.fth
step fload pc-bcm.fth
step fload pc-slot.fth
step fload pc-wavelan.fth
" floppy.bin" pack-find drop disk-mem swap move  -1 disk-in? !  -1 file-read? !
step floppy-start                      \ a floppy in the drive, if any, is the disk
step swyft
F
} > "$W/start.fth"

# GRUB: all of it in the sectors before the volume.  What it does is in
# grub.cfg on the volume, where it can be changed from any machine.
# A wish left by  boot hd...  ( plat-pc.fth ), in memory (two numbers at
# 5f00000, a mark and then disk*256 + partition) and in the clock's alarm
# (A5 in its minutes, and disk + 4*partition in its seconds).  When this
# stick was started from, the BIOS calls it the first disk and the others
# follow; a system started from another disk expects that one to be the
# first, so the two are exchanged for it.
{ cat <<'F'
set what=
read_dword -v wish 0x5f00000
if [ "$wish" = "53777966" ]; then
  write_dword 0x5f00000 0
  read_dword -v what 0x5f00004
  echo "Swyft: a note in memory says to start a disk."
fi
if cmostest 3:0; then if cmostest 3:2; then if cmostest 3:5; then if cmostest 3:7; then
if ! cmostest 3:1; then if ! cmostest 3:6; then
F
  for d in 1 2 3; do for p in 0 1 2 3 4; do
    v=$((d + 4 * p)); c=
    for b in 0 1 2 3 4; do
      [ $(( (v >> b) & 1 )) = 1 ] && c="$c if cmostest 1:$b; then" || c="$c if ! cmostest 1:$b; then"
    done
    printf '  %s\n    if [ -z "$what" ]; then echo "Swyft: a note in the clock says to start a disk."; fi\n' "$c"
    printf '    set what=%x\n  fi; fi; fi; fi; fi\n' $((d * 256 + p))
  done; done
  echo '  cmosclean 3:0; cmosclean 3:2; cmosclean 3:5; cmosclean 3:7'
  echo 'fi; fi; fi; fi; fi; fi'
  for d in 1 2 3; do for p in 0 1 2 3 4; do
    printf 'if [ "$what" = "%x" ]; then\n' $((d * 256 + p))
    [ $p = 0 ] && r="(hd$d)" || r="(hd$d,msdos$p)"
    printf '  echo "Swyft: starting %s ..."\n  drivemap -s (hd0) (hd%d)\n' "$r" $d
    printf '  set root=%s\n  chainloader +1\n  boot\nfi\n' "$r"
  done; done
} > "$W/grub.cfg"
cat >> "$W/grub.cfg" <<F
echo "Swyft: starting.  (Hold shift now to leave USB to the BIOS: for a USB"
echo "keyboard, or if it stops while starting.  A USB floppy is then not seen.)"
sleep 2
set opts=nousb
if keystatus --shift; then set opts="nousb usbbios"; echo "USB is left to the BIOS."; fi
echo "Loading the firmware ..."
multiboot /$FW \$opts
echo "Loading Swyft ..."
module /start.fth
module /swyft.pk
echo "Starting.  The screen goes dark, and small squares along the top"
echo "show it starting: a first row for the firmware, a second for Swyft."
sleep 2
set gfxpayload=${GFX:-1024x768x32},1024x768x32,1024x768x16,800x600x32,auto
boot
F
printf 'set root=(hd0,msdos1)\nconfigfile /grub.cfg\n' > "$W/early.cfg"
grub-mkimage -O i386-pc -d "$G" -o "$W/core.img" -c "$W/early.cfg" -p /boot/grub \
  biosdisk part_msdos fat multiboot vbe video video_fb normal configfile echo sleep keystatus \
  memrw test chain drivemap cmostest
CS=$(( ($(stat -c %s "$W/core.img") + 511) / 512 ))
[ $CS -lt 2000 ] || { echo "GRUB is too big for the space before the volume"; exit 1; }

dd if=/dev/zero of="$IMG" bs=1M count=16 status=none
printf 'label: dos\n2048,,6,*\n' | sfdisk -q "$IMG"
mformat -i "$IMG@@1M" -v SWYFT ::
mcopy -i "$IMG@@1M" "$R/build/pc/$FW" "$W/start.fth" "$W/swyft.pk" "$W/grub.cfg" ::
# GRUB's first sector, around the partition table; the rest from sector 1,
# and in the first sector of that, how many sectors follow it
dd if="$G/boot.img" of="$IMG" bs=1 count=440 conv=notrunc status=none
dd if="$W/core.img" of="$IMG" bs=512 seek=1 conv=notrunc status=none
printf "$(printf '\\x%02x\\x%02x' $(( (CS-1) & 255 )) $(( (CS-1) >> 8 )))" |
  dd of="$IMG" bs=1 seek=$((512 + 508)) conv=notrunc status=none
echo "${IMG#"$R"/} is ready ($(du -h "$IMG" | cut -f1))"

if [ "${1:-}" = -q ]; then
  shift
  FWROM=bios NOPROMPT=1 QEMUARGS="-drive file=$IMG,format=raw,if=none,id=stick -device usb-ehci -device usb-storage,drive=stick,bootindex=0 ${QEMUARGS:-}" \
    "$R/tools/of.sh" -a x86 -T 900 "$@"
fi

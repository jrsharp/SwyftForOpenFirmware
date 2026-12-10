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
#   tools/pc-stick.sh -q ...    try it under qemu instead: the arguments
#                               are tools/of.sh's ( -q -i ,  -q -w 60 -s a.png )
set -e
R=$(cd "$(dirname "$0")/.." && pwd)
[ -s "$R/build/pc/ofwgrub.elf" ] || "$R/tools/pc-rom.sh"
[ -s "$R/ref/cat240/B0SC240.TXT" ] || "$R/tools/fetch-ref.sh"
G=/usr/lib/grub/i386-pc
[ -s "$G/boot.img" ] || { echo "GRUB for a PC's BIOS is needed (grub-pc-bin)"; exit 1; }
W=$(mktemp -d /tmp/swyft-stick.XXXXXX); trap 'rm -rf "$W"' EXIT
IMG=$R/build/pc/swyft-stick.img

# the pack, and what the firmware runs: the platform layer, then the rest
if [ -n "${FLOPPY:-}" ]; then cp "$FLOPPY" "$W/floppy.bin"
else OUT=$W/floppy.bin "$R/tools/mkfloppy.sh" >/dev/null; fi
for f in "$R"/src/*.fth "$R"/ref/cat240/*.TXT "$W/floppy.bin"; do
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
" floppy.bin" pack-find drop disk-mem swap move  -1 disk-in? !  -1 file-read? !
step swyft
F
} > "$W/start.fth"

# GRUB: all of it in the sectors before the volume.  What it does is in
# grub.cfg on the volume, where it can be changed from any machine.
cat > "$W/grub.cfg" <<F
echo "Swyft: starting.  (Hold shift now to have the firmware look for USB devices.)"
sleep 2
set opts=nousb
if keystatus --shift; then set opts=; echo "USB devices will be looked for."; fi
echo "Loading the firmware ..."
multiboot /ofwgrub.elf \$opts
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
  biosdisk part_msdos fat multiboot vbe video video_fb normal configfile echo sleep keystatus
CS=$(( ($(stat -c %s "$W/core.img") + 511) / 512 ))
[ $CS -lt 2000 ] || { echo "GRUB is too big for the space before the volume"; exit 1; }

dd if=/dev/zero of="$IMG" bs=1M count=32 status=none
printf 'label: dos\n2048,,6,*\n' | sfdisk -q "$IMG"
mformat -i "$IMG@@1M" -v SWYFT ::
mcopy -i "$IMG@@1M" "$R/build/pc/ofwgrub.elf" "$W/start.fth" "$W/swyft.pk" "$W/grub.cfg" ::
# GRUB's first sector, around the partition table; the rest from sector 1,
# and in the first sector of that, how many sectors follow it
dd if="$G/boot.img" of="$IMG" bs=1 count=440 conv=notrunc status=none
dd if="$W/core.img" of="$IMG" bs=512 seek=1 conv=notrunc status=none
printf "$(printf '\\x%02x\\x%02x' $(( (CS-1) & 255 )) $(( (CS-1) >> 8 )))" |
  dd of="$IMG" bs=1 seek=$((512 + 508)) conv=notrunc status=none
echo "build/pc/swyft-stick.img is ready ($(du -h "$IMG" | cut -f1))"

if [ "${1:-}" = -q ]; then
  shift
  FWROM=bios NOPROMPT=1 QEMUARGS="-drive file=$IMG,format=raw,if=none,id=stick -device usb-ehci -device usb-storage,drive=stick,bootindex=0 ${QEMUARGS:-}" \
    "$R/tools/of.sh" -a x86 -T 900 "$@"
fi

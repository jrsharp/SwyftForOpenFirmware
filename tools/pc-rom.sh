#!/bin/bash
# Build FirmWorks' Open Firmware for a PC, twice over, into build/pc/ :
#
#   emuofw.rom    a ROM for qemu ( tools/run-pc.sh starts Swyft on it )
#   ofwgrub.elf   for a real machine: GRUB loads it from a stick
#                 ( tools/pc-stick.sh makes the stick )
#
# Needs gcc that can build 32-bit programs (gcc-multilib).
#
# The source is fetched into ref/openfirmware, at the last commit before
# the 64-bit ARM work of March 2022: since then the PC firmware has not
# built.  Both have their console on the serial port, where tools/of.sh
# types.  The one for GRUB is changed a little ( tools/pc-ofw.patch ): it
# asks GRUB for a graphics mode, keeps what GRUB tells it, and runs the
# first module GRUB loaded with it, which is how Swyft is started.
set -e
R=$(cd "$(dirname "$0")/.." && pwd)
S=$R/ref/openfirmware
C=93e55ae025132494f903a7071a12dc097d4ed5fb
[ -d "$S/.git" ] || git clone -q https://github.com/MitchBradley/openfirmware.git "$S"
git -C "$S" checkout -q -f "$C"
git -C "$S" apply "$R/tools/pc-ofw.patch"
sed -i 's/^\\ create serial-console/create serial-console/' "$S/cpu/x86/pc/emu/config.fth"
cp "$R/tools/pc-ofw-config.fth" "$S/cpu/x86/pc/biosload/config.fth"
export HOSTDIR=$S/cpu/x86/Linux         # where its build tool finds itself
mkdir -p "$R/build/pc"
make -C "$S/cpu/x86/pc/emu/build" >"$S/build.log" 2>&1 || { tail -20 "$S/build.log"; exit 1; }
cp "$S/cpu/x86/pc/emu/build/emuofw.rom" "$R/build/pc/"
B=$S/cpu/x86/pc/biosload/build
rm -f "$B"/*.di "$B"/*.elf "$B"/fw.dic "$B"/fw.img
make -C "$B" ofw.c32 >>"$S/build.log" 2>&1 || true     # (the name it is asked for)
[ -s "$B/ofwgrub.elf" ] || { tail -20 "$S/build.log"; exit 1; }
cp "$B/ofwgrub.elf" "$R/build/pc/"
echo "build/pc/emuofw.rom and build/pc/ofwgrub.elf are ready"

#!/bin/sh
# Install Swyft for Open Firmware on a New World PowerPC Mac, from Mac OS X.
#
#   sh install.sh               copy everything to /swyft on the startup disk
#   sh install.sh /Volumes/X    ... or to /swyft on another HFS+ volume
#   sh install.sh --autoboot    also make the Mac start in the editor
#   sh install.sh --uninstall   start in Mac OS X again (leaves /swyft alone)
#
# Nothing here needs more than the shell and tools of Mac OS X 10.4.
# Changing the start-up settings (--autoboot, --uninstall) needs sudo.
set -e
HERE=$(cd "$(dirname "$0")" && pwd)
CAT="A0SC240 A1SC240 B0SC240 B1SC240 C0SC240 C1SC240 TCMP240"
URL=archive.org/download/CAT240SC
OFW=https://raw.githubusercontent.com/MitchBradley/openfirmware/d1681c6293f6e6507295e6e2b1b3a971ced473cc/ofw/inet

die() { echo "install.sh: $*" >&2; exit 1; }

AUTOBOOT= UNINSTALL= VOL=/
for a in "$@"; do
  case $a in
    --autoboot) AUTOBOOT=1;;
    --uninstall) UNINSTALL=1;;
    -h|--help) sed -n '2,10p' "$0" | sed 's/^# \{0,1\}//'; exit 0;;
    -*) die "unknown option $a";;
    *) VOL=$a;;
  esac
done

if [ -n "$UNINSTALL" ]; then
  echo "Setting the Mac to start in Mac OS X again (asks for your password)."
  sudo nvram boot-command=mac-boot
  echo "Now choose your disk in System Preferences > Startup Disk."
  exit 0
fi

[ -d "$VOL" ] || die "$VOL is not a mounted volume"
DEST=${VOL%/}/swyft

# The Cat's source is not ours to hand out; it is fetched from the
# Internet Archive.  An old Mac OS X may not manage the download: then
# fetch the seven files on another machine and put them in ref/cat240.
mkdir -p "$HERE/ref/cat240"
for f in $CAT; do
  t="$HERE/ref/cat240/$f.TXT"
  [ -s "$t" ] && continue
  echo "Fetching $f.TXT"
  curl -fsSL -o "$t" "https://$URL/$f.TXT" 2>/dev/null ||
  curl -fsSL -o "$t" "http://$URL/$f.TXT" 2>/dev/null || {
    rm -f "$t"
    echo
    echo "Could not download the Canon Cat source from this machine."
    echo "On another computer, download these seven files:"
    for g in $CAT; do echo "    https://$URL/$g.TXT"; done
    echo "put them in $HERE/ref/cat240 and run install.sh again."
    exit 1
  }
done

# The network stack (for PHONE, gopher and vt) is FirmWorks', and is
# fetched too.  Without it everything else works and there is no line.
INET="$HERE/ref/ofw/ofw/inet"
mkdir -p "$INET"
NONET=
for f in $(cat "$HERE/tools/inet-files"); do
  t="$INET/$f.fth"
  [ -s "$t" ] && continue
  echo "Fetching $f.fth"
  curl -fsSL -o "$t" "$OFW/$f.fth" 2>/dev/null || { rm -f "$t"; NONET=1; break; }
done

echo "Copying to $DEST"
mkdir -p "$DEST" || die "cannot write to $VOL (try: sudo sh install.sh)"
cp "$HERE"/src/*.fth "$HERE"/ref/cat240/*.TXT "$DEST"/
if [ -z "$NONET" ]; then
  for f in $(cat "$HERE/tools/inet-files"); do
    cp "$INET/$f.fth" "$DEST/fw-$f.fth"
  done
fi
# keep a start-up disk the owner has already changed
[ -f "$DEST/floppy.bin" ] || cp "$HERE/disk/floppy.bin" "$DEST"/

# The firmware names a partition hd:N, N being the slice number that
# Mac OS X shows as diskXsN.
DEV=$(df "$VOL" | awk 'NR==2 {print $1}')
N=$(echo "$DEV" | sed -n 's/.*s\([0-9][0-9]*\)$/\1/p')
case $DEV in /dev/disk0s*) ;; *) N=;; esac
if [ -n "$N" ]; then BOOT="hd:$N,\\swyft\\apple.fth"; else BOOT=; fi

if [ -n "$NONET" ]; then
  echo
  echo "Could not download the network stack from this machine, so PHONE,"
  echo "gopher and vt will say there is no line.  To have them: on another"
  echo "computer run  sh tools/fetch-ref.sh  (or download the files named in"
  echo "tools/inet-files, each with .fth added, from"
  echo "    $OFW"
  echo "), put them in $INET and run install.sh again."
fi
echo
echo "Installed.  The boot menu is on the start-up disk, $DEST/floppy.bin."
echo "To make your own, change a copy of disk/welcome.rtfd in TextEdit (a"
echo "label, a tab, then the command) and run  tools/mkfloppy.sh COPY.rtfd ;"
echo "then copy build/floppy.bin there."
echo
echo "To try it: restart holding command-option-O-F, and at the prompt type"
if [ -n "$BOOT" ]; then
  printf "    boot %s\n" "$BOOT"
else
  printf "    boot %s\n" 'DEVICE:N,\swyft\apple.fth'
  echo "(could not work out the firmware's name for $DEV; for the internal"
  echo "disk it is hd:N, N being the number after the s in diskXsN)"
fi
printf "%s\n" 'ctrl-C leaves the editor;  boot hd:,\\:tbxi  at the prompt starts Mac OS X.'

if [ -n "$AUTOBOOT" ]; then
  [ -n "$BOOT" ] || die "--autoboot needs the internal disk; set it by hand"
  echo
  echo "Making the Mac start in the editor (asks for your password)."
  sudo nvram boot-device="$BOOT" boot-command=boot
  echo "Done.  To get Mac OS X back: hold option while starting up, or run"
  echo "    sh install.sh --uninstall"
fi

#!/bin/bash
# Drive Open Firmware (OpenBIOS) under qemu-system-ppc for testing.
#
#   tools/of.sh [-a ARCH] [-g WxHxD] [-m MB] [-d DIR] [-T secs] [-P FILE] action...
#   (-P FILE puts FILE into memory at 0x6000000, by qemu's loader device)
#   (-a x86: FirmWorks' Open Firmware on a PC, from the ROM tools/pc-rom.sh
#   builds; -B FILE then puts FILE into memory at 0x5f00000)
#
# -d DIR   put every file in DIR on an HFS volume, visible to OF as cd:\NAME
# -D FILE  attach FILE as a raw hard disk (hd:)
# actions, performed in order:
#   -e 'forth'   type one line at the ok prompt and wait for the next prompt
#   -f FILE      type FILE at the prompt line by line (lines must be < 80 cols)
#   -t 'text'    send raw text (printf escapes allowed), do not wait
#   -k 'keys'    press keys on the ADB keyboard (qemu sendkey names)
#   -K 'keys'    the same, but a key can be held: +alt_r presses it, -alt_r
#                lets it go, and a name alone does both ("+alt_r t e a -alt_r")
#   -s OUT.png   screenshot of the frame buffer
#   -M 'cmd'     send a command to the qemu monitor
#   -w SECS      wait, collecting console output
#   -i           interactive console (ctrl-] to quit)
#
# The Forth console is the serial port (-nographic); the VGA frame buffer is
# still there and is what -s captures.  Console output goes to stdout.
# WINDOW=1 in the environment also shows the frame buffer in a window; the
# keys still go in at the console.  QEMUARGS adds arguments for qemu.
set -u
GEOM=800x600x8 MEM=256 DIR= TMO=120 HDA= PACK= ARCH=ppc BOOTF=
while [ $# -gt 1 ]; do
  case $1 in -g) GEOM=$2;; -m) MEM=$2;; -d) DIR=$2;; -T) TMO=$2;; -D) HDA=$2;; -P) PACK=$2;;
  -a) ARCH=$2;; -B) BOOTF=$2;;
  *) break;; esac
  shift 2
done

W=$(mktemp -d /tmp/of.XXXXXX)
LOG=$W/log; : > "$LOG"
ARGS=()
if [ -n "$DIR" ]; then
  IMG=$W/disk.img
  SZ=$(( $(du -sk "$DIR" | cut -f1) / 1024 + 4 ))
  dd if=/dev/zero of="$IMG" bs=1M count=$SZ status=none
  export HOME=$W            # hfsutils keeps its state in ~/.hcwd
  hformat -l Swyft "$IMG" >/dev/null
  hmount "$IMG" >/dev/null
  for f in "$DIR"/*; do hcopy -r "$f" ":$(basename "$f")"; done
  humount
  ARGS+=(-cdrom "$IMG")
fi

[ -n "$HDA" ] && ARGS+=(-drive "file=$HDA,format=raw,if=ide,index=0")
[ -n "$PACK" ] && ARGS+=(-device "loader,file=$PACK,addr=0x6000000,force-raw=on")
[ -n "$BOOTF" ] && ARGS+=(-device "loader,file=$BOOTF,addr=0x5f00000,force-raw=on")
if [ "$ARCH" = x86 ]; then
  ROM=${FWROM:-$(dirname "$0")/../build/pc/emuofw.rom}
  if [ "$ROM" = bios ]; then           # qemu's own BIOS, to start from a disk
    QEMU=(qemu-system-i386 -display none)
  else
    [ -s "$ROM" ] || { echo "no ROM: run tools/pc-rom.sh first"; exit 1; }
    QEMU=(qemu-system-i386 -bios "$ROM" -display none)
  fi
  PROMPT='^ok $'
else
  QEMU=(qemu-system-ppc -M mac99 -nographic -g "$GEOM" -prom-env 'auto-boot?=false')
  PROMPT='(^|[^0-9>])[0-9]+ > $'
fi
"${QEMU[@]}" -m "$MEM" \
  -serial unix:$W/ser,server=on,wait=off \
  -monitor unix:$W/mon,server=on,wait=off \
  -qmp unix:$W/qmp,server=on,wait=off \
  "${ARGS[@]}" ${WINDOW:+-display gtk} ${QEMUARGS:-} </dev/null >/dev/null 2>&1 &
QPID=$!
mkfifo $W/in
cleanup() { exec 3>&- 2>/dev/null; kill $QPID $SPID 2>/dev/null; rm -rf "$W"; }
trap cleanup EXIT
for i in $(seq 100); do [ -S $W/ser ] && [ -S $W/mon ] && break; sleep 0.05; done
socat UNIX-CONNECT:$W/ser STDIO <$W/in >>"$LOG" 2>/dev/null &
SPID=$!
exec 3>$W/in

SHOWN=0
show() {   # print console output that has not been printed yet
  local n; n=$(stat -c %s "$LOG")
  if [ "$n" -gt "$SHOWN" ]; then
    tail -c +$((SHOWN+1)) "$LOG" | head -c $((n-SHOWN)) | tr -d '\r'; SHOWN=$n
  fi
}
prompt() { # wait until the console is sitting at a "<depth> > " prompt
  local t=$(( $(date +%s) + ${1:-$TMO} ))
  while :; do
    if tail -c 12 "$LOG" | tr -d '\r' | grep -qE "$PROMPT"; then
      show; return 0; fi
    if [ "$(date +%s)" -ge $t ]; then show; echo; echo "*** timeout"; return 1; fi
    if ! kill -0 $QPID 2>/dev/null; then show; echo "*** qemu died"; return 1; fi
    sleep 0.05
  done
}
line() { printf '%s\r' "$1" >&3; sleep 0.05; prompt; }
mon()  { { printf '%s\n' "$1"; sleep 0.3; } | socat - UNIX-CONNECT:$W/mon >>"${MONLOG:-/dev/null}"; }   # MONLOG=FILE keeps what it says
qkey() { # name down?
  { printf '{"execute":"qmp_capabilities"}\n{"execute":"input-send-event","arguments":{"events":[{"type":"key","data":{"down":%s,"key":{"type":"qcode","data":"%s"}}}]}}\n' "$2" "$1"
    sleep 0.05; } | socat - UNIX-CONNECT:$W/qmp >/dev/null; }

# a machine restored from a snapshot (QEMUARGS with -loadvm) is already at
# its prompt and prints nothing until it is given a line
case "${QEMUARGS:-}" in *-loadvm*) sleep 1; printf '\r' >&3;;
*) if [ "$ARCH" = x86 ] && [ "${ROM:-}" != bios ]; then   # any key stops it starting from the network
     for i in $(seq 400); do grep -q 'Type any key' "$LOG" && break; sleep 0.05; done
     printf ' ' >&3
   fi;;
esac
# (NOPROMPT=1: it starts something by itself and never comes to a prompt)
[ -n "${NOPROMPT:-}" ] || prompt 30 || exit 1
RC=0
while [ $# -gt 0 ]; do
  a=$1; shift
  case $a in
  -e) line "$1" || { RC=1; break; }; shift;;
  -f) while IFS= read -r l || [ -n "$l" ]; do
        l=${l%$'\r'}; [ -z "${l// }" ] && continue
        line "$l" || { RC=1; break 2; }
      done <"$1"; shift;;
  -t) printf "$1" >&3; sleep 0.3; show; shift;;
  -k) for k in $1; do mon "sendkey $k"; sleep 0.04; done; sleep 0.3; show; shift;;
  -K) for k in $1; do
        case $k in +*) qkey "${k#+}" true;; -*) qkey "${k#-}" false;;
        *) qkey "$k" true; qkey "$k" false;; esac
      done; sleep 0.3; show; shift;;
  -M) mon "$1"; sleep 0.5; shift;;
  -s) mon "screendump $W/s.ppm"; sleep 0.3; pnmtopng $W/s.ppm >"$1" 2>/dev/null; shift;;
  -w) sleep "$1"; show; shift;;
  -i) show; kill $SPID 2>/dev/null; wait $SPID 2>/dev/null   # qemu serves one connection at a time
      stty raw -echo; socat STDIO,escape=0x1d UNIX-CONNECT:$W/ser; stty sane;;
  *) echo "unknown action $a"; RC=2; break;;
  esac
done
echo
exit $RC

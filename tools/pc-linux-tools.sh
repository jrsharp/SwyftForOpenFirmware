#!/bin/bash
# Build the extra network tools that go into the small Linux beside busybox
# (tools/pc-linux.sh picks them up from ref/linux/extra/ if they are there):
#
#   dbclient, scp, dropbearkey   an ssh client (dropbear)
#   tcpdump                      a packet sniffer (with libpcap)
#   socat                        socket relays and tunnels
#   iwconfig, iwlist             for a wireless card (wireless tools)
#   forth                        FirmWorks' Forth, the one Open Firmware is
#                                built with (if tools/pc-rom.sh has fetched it)
#
# They are built static against musl, so each is one self-contained file
# that needs nothing at run time and resolves names for itself.  A small
# prebuilt i686 musl cross-toolchain (bootlin) is fetched for it; buildroot
# is not used -- for a list this short it would rebuild the world.  The
# toolchain and the sources are kept in ref/linux (gitignored).
#
#   tools/pc-linux-tools.sh
#   CPU=486 tools/pc-linux-tools.sh    for a 486: kept apart, in ref/linux/486
#
# Needs curl, tar and the usual build tools (make, etc.).  After it,
# run tools/pc-linux.sh to fold the results into the kernel.
set -e
R=$(cd "$(dirname "$0")/.." && pwd)
L=$R/ref/linux
DL=$L/dl
TC=$L/toolchain
MARCH=
[ "${CPU:-}" = 486 ] && L=$L/486 MARCH=-march=i486
E=$L/extra
mkdir -p "$DL" "$TC" "$E"

TCVER=${TCVER:-x86-i686--musl--stable-2025.08-1}
DROPBEAR=${DROPBEAR:-dropbear-2022.83}
LIBPCAP=${LIBPCAP:-libpcap-1.10.4}
TCPDUMP=${TCPDUMP:-tcpdump-4.99.4}
SOCAT=${SOCAT:-socat-1.7.4.4}
IWTOOLS=${IWTOOLS:-wireless_tools.29}

fetch () {  # fetch URL -> $DL, extract into $L, echo the extracted dir
  local url=$1 tar=$DL/${1##*/} dir=$2
  [ -s "$tar" ] || curl -fsSL -o "$tar" "$url"
  [ -d "$L/$dir" ] || tar -C "$L" -xf "$tar"
}

# the cross-compiler
if ! ls "$TC"/bin/*-gcc >/dev/null 2>&1; then
  echo "pc-linux-tools: fetching the musl toolchain ($TCVER)"
  curl -fsSL -o "$DL/$TCVER.tar.xz" \
    "https://toolchains.bootlin.com/downloads/releases/toolchains/x86-i686/tarballs/$TCVER.tar.xz"
  tar -C "$TC" --strip-components=1 -xf "$DL/$TCVER.tar.xz"
fi
GCC=$(ls "$TC"/bin/*-gcc | grep musl | head -1)
HOST=$(basename "$GCC" -gcc)           # e.g. i686-buildroot-linux-musl
export PATH="$TC/bin:$PATH"
export CC="$GCC"
# One self-contained file apiece: static, and no PIE (this musl gcc makes
# PIE by default, which would want an interpreter the initramfs has not).
export CFLAGS="-Os $MARCH -no-pie -fno-pie"
export LDFLAGS="-static -no-pie"
echo "pc-linux-tools: building with $HOST"

strip-to () { "$TC/bin/$HOST-strip" -s "$1" -o "$E/$(basename "${2:-$1}")"; }

# ---- swyftdisk: our own tool, both ways between the Cat's disk format
# and RTF/text/pictures.  In the kernel it lets Linux read what Swyft
# wrote and prepare disks for Swyft to read -- the two sides' shared disk.
"$GCC" $CFLAGS $LDFLAGS -w -o "$L/swyftdisk.out" "$R/tools/swyftdisk.c"
strip-to "$L/swyftdisk.out" swyftdisk
rm -f "$L/swyftdisk.out"

# ---- dropbear: an ssh client, scp, and a key generator ---------------
fetch "https://matt.ucc.asn.au/dropbear/releases/$DROPBEAR.tar.bz2" "$DROPBEAR"
( cd "$L/$DROPBEAR"
  [ -f Makefile ] || ./configure --host="$HOST" CC="$GCC" \
    --disable-zlib --disable-syslog --disable-lastlog \
    --disable-utmp --disable-utmpx --disable-wtmp --disable-wtmpx
  # Its Makefile hardwires -Wl,-pie, which beats STATIC=1's -static and
  # leaves a dynamic binary; drop it and let -static make it static.  (The
  # override must not be on make's command line: that cancels its +=-static.)
  sed -i 's/-Wl,-pie//' Makefile
  make -s PROGRAMS="dbclient scp dropbearkey" STATIC=1 MULTI=1 -j"$(nproc)" )
# MULTI=1 makes one "dropbearmulti" that acts as each name it is linked to.
strip-to "$L/$DROPBEAR/dropbearmulti"

# ---- libpcap, then tcpdump ------------------------------------------
fetch "https://www.tcpdump.org/release/$LIBPCAP.tar.xz" "$LIBPCAP"
( cd "$L/$LIBPCAP"
  [ -f Makefile ] || ./configure --host="$HOST" CC="$GCC" \
    --with-pcap=linux --disable-dbus --disable-rdma --without-libnl \
    --disable-bluetooth --disable-usb
  make -s -j"$(nproc)" libpcap.a )
fetch "https://www.tcpdump.org/release/$TCPDUMP.tar.xz" "$TCPDUMP"
( cd "$L/$TCPDUMP"
  # -include fcntl.h: this tcpdump leaves it out, which gcc 14 now rejects.
  [ -f Makefile ] || ./configure --host="$HOST" CC="$GCC" \
    --disable-smb --without-crypto \
    CFLAGS="$CFLAGS -include fcntl.h -I$L/$LIBPCAP" \
    LDFLAGS="$LDFLAGS -L$L/$LIBPCAP"
  make -s -j"$(nproc)" )
strip-to "$L/$TCPDUMP/tcpdump"

# ---- socat ----------------------------------------------------------
fetch "http://www.dest-unreach.org/socat/download/$SOCAT.tar.gz" "$SOCAT"
( cd "$L/$SOCAT"
  [ -f Makefile ] || ./configure --host="$HOST" CC="$GCC" \
    --disable-openssl --disable-readline LDFLAGS="-static"
  make -s -j"$(nproc)" socat )
strip-to "$L/$SOCAT/socat"

# ---- iwconfig and the rest of the wireless tools, in one program.  The
# driver for the WaveLAN card is an old one: it is told what to join in
# their way, and not in that of the newer  iw .
fetch "https://hewlettpackard.github.io/wireless-tools/$IWTOOLS.tar.gz" "$IWTOOLS"
( cd "$L/$IWTOOLS"
  cp wireless.21.h wireless.h
  "$GCC" $CFLAGS $LDFLAGS -w -std=gnu17 -I. -o iwmulticall iwmulticall.c -lm )
strip-to "$L/$IWTOOLS/iwmulticall"

# ---- forth: the Forth that Open Firmware is made from runs as a program
# too (that is how the firmware is built): a C wrapper, and a dictionary
# with the decompiler and the other tools in it.  The wrapper asks for the
# time with a long, which is too small for this C library's time_t.
FW=$R/ref/openfirmware
if [ -s "$FW/cpu/x86/build/tools.dic" ]; then
  sed 's/^\(\s*\)long\(\s\+\)tadd/\1time_t\2tadd/' "$FW/forth/wrapper/wrapper.c" > "$L/fwrapper.c"
  "$GCC" $CFLAGS $LDFLAGS -w -Wno-incompatible-pointer-types -DTARGET_X86 \
    -I"$FW/forth/wrapper" -I"$FW/forth/wrapper/zip" -o "$L/x86forth.out" "$L/fwrapper.c" \
    "$FW"/forth/wrapper/logger.c "$FW"/forth/wrapper/zip/{adler32,compress,crc32,deflate,inflate,trees,zutil}.c
  strip-to "$L/x86forth.out" x86forth
  rm -f "$L/x86forth.out" "$L/fwrapper.c"
  cp "$FW/cpu/x86/build/tools.dic" "$E/forth.dic"
fi

# nothing a 486 has not may have come in with the compiler's own library
if [ -n "$MARCH" ]; then
  for t in dropbearmulti tcpdump socat iwmulticall swyftdisk x86forth; do
    if [ -s "$E/$t" ] && "$TC/bin/$HOST-objdump" -d "$E/$t" | grep -qE 'cmov|xmm|cmpxchg8b'; then
      echo "pc-linux-tools: $t needs more than a 486"; exit 1; fi
  done
fi
echo "pc-linux-tools: ready in ${E#$R/}:"
( cd "$E" && ls -l | awk '$9 {print "   "$9"\t"$5}' )
echo "now run ${MARCH:+CPU=486 }tools/pc-linux.sh to put them in the kernel."

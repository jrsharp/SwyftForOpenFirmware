#!/bin/bash
# Build build/pc/linux.bz : a Linux kernel cut down to almost nothing, with
# a shell inside it, for  boot linux  on a PC (src/plat-pc.fth).  The
# firmware loads it from the pack and starts it itself; nothing is read
# from a disk.  tools/pc-stick.sh and tools/run-pc.sh put it in the pack
# when it has been built.
#
#   tools/pc-linux.sh
#   CPU=486 tools/pc-linux.sh    build/pc/linux-486.bz instead: for a 486,
#                                with or without floating point, and with
#                                drivers for the network in a Vortex86
#                                (RDC R6040) and for Realtek's 8139
#
# What is in it: a 32-bit kernel for a Pentium M (a Dell Latitude D610)
# or anything later, with a console on the screen GRUB set up and on the
# first serial port, the PC's own keyboard, and busybox as the only
# program.  It has a network: the Dell's own card (Broadcom, tg3) and
# qemu's (NE2000, e1000), with an address asked for by DHCP when it
# starts; and a WaveLAN card in the Dell's slot, which joins the network
# the editor was on.  It reads
# and writes USB floppy drives and sticks.  No modules, no ACPI, and
# nothing of the PC's own hard disk.  It needs the kernel's
# source (about 140 MB to fetch, kept in ref/linux) and flex, bison, bc
# and a gcc that can build for 32 bits.
set -e
R=$(cd "$(dirname "$0")/.." && pwd)
V=${LINUX:-6.6.63}
BBS=https://busybox.net/downloads/binaries
BB=$BBS/1.35.0-i686-linux-musl/busybox  B=busybox  X=
[ "${CPU:-}" = 486 ] && BB=$BBS/1.31.0-defconfig-multiarch-musl/busybox-i486  B=busybox-i486  X=-486
BB=${BUSYBOX:-$BB}
L=$R/ref/linux
E=$L${X:+/486}/extra                              # tools/pc-linux-tools.sh builds these
mkdir -p "$L" "$R/build/pc"
[ -s "$L/$B" ] || curl -fsSL -o "$L/$B" "$BB"
if [ ! -d "$L/linux-$V" ]; then
  [ -s "$L/linux.tar.xz" ] ||
    curl -fsSL -o "$L/linux.tar.xz" "https://cdn.kernel.org/pub/linux/kernel/v${V%%.*}.x/linux-$V.tar.xz"
  tar -C "$L" -xf "$L/linux.tar.xz"
fi
K=$L/linux-$V

# what the kernel carries with it: a shell, and the least it needs
I=$L/initramfs; rm -rf "$I"; mkdir -p "$I"
cat > "$I/init" <<'F'
#!/bin/sh
mount -t proc proc /proc
mount -t sysfs sys /sys
mount -t devtmpfs dev /dev
echo
echo "Linux $(uname -r), started by Swyft's Open Firmware."
echo "This is busybox, and all of it is in memory:  busybox --list  says"
echo "what there is.   reboot -f  goes back to the Cat."
echo
dmesg -n 1                      # the kernel's later remarks stay off the screen
ifconfig lo 127.0.0.1 up
# The editor says which wireless network it was on (src/pc-wavelan.fth), in
# hex.  Its key is in there too: this machine's /proc/cmdline shows it.
hex () { printf "$(tr ' ' '\n' < /proc/cmdline | sed -n "s/^$1=//p" | head -1 | sed 's/../\\x&/g')"; }
hex swyft.wifi > /etc/wifi.name
hex swyft.wep > /etc/wifi.key
if [ -s /etc/wifi.name ] && [ -e /bin/iwconfig ]; then
  echo "The network is the one the Cat was on, $(cat /etc/wifi.name), through the air."
  echo "wifi NAME  joins another,  wifis  lists them,  wired  uses the cable."
  echo "There is ping, telnet, nc, wget, ssh, tcpdump; and  scan HOST ."
  echo
  { wifi-card 15; wifi || wired; } >/dev/console 2>&1 &
elif [ -e /sys/class/net/eth0 ]; then
  echo "The network (eth0) is asking for an address:  ifconfig  shows it."
  echo "There is ping, telnet, nc, wget (https too), tftp and ftpget."
  line="Also:  scan HOST  tries the usual ports"
  [ -e /bin/ssh ] && line="$line;  ssh USER@HOST"
  [ -e /bin/tcpdump ] && line="$line;  tcpdump"
  [ -e /bin/socat ] && line="$line;  socat"
  echo "$line."
  echo
  wired >/dev/null &
  [ -e /bin/iwconfig ] && wifi-card 15 &
else
  echo "No network card was found."
  echo
fi
# The floppy is a disk to share with the Cat: the same format, so swyftdisk
# turns documents into one the Cat can open and back again.  A PC's own
# floppy drive is /dev/fd0; a USB one is an sd device, of 1440 blocks, and
# turns up a few seconds in.
[ -e /bin/swyftdisk ] && cat <<T
A floppy is a disk you can share with the Cat.  It is /dev/fd0, or for a USB
drive the one with 1440 blocks in /proc/partitions (NOT the stick):
  swyftdisk -w /dev/fd0 note.txt       put a note on it for the Cat to read
  swyftdisk -t /dev/fd0                read what the Cat saved there
T
[ -e /bin/forth ] && echo "And  forth  is the Forth all of this was started from.  bye  leaves it."
# ...and the USB stick, with the boot files, mounts (read-write) at the
# usual place for keeping larger things (it enumerates a few seconds in):
echo "The USB stick, once it appears, mounts with:  mount -t vfat /dev/sda1 /mnt"
echo
# a shell on the serial port as well, if there is one
[ -c /dev/ttyS0 ] && setsid sh -c 'exec sh </dev/ttyS0 >/dev/ttyS0 2>&1' &
while :; do setsid cttyhack sh || sh; done
F
chmod +x "$I/init"
cat > "$I/udhcpc.script" <<'F'
#!/bin/sh
case $1 in
deconfig) ifconfig $interface 0.0.0.0;;
bound|renew)
  ifconfig $interface $ip ${subnet:+netmask $subnet} ${broadcast:+broadcast $broadcast}
  while route del default dev $interface 2>/dev/null; do :; done
  for r in $router; do route add default gw $r dev $interface; done
  : > /etc/resolv.conf
  for d in $dns; do echo "nameserver $d" >> /etc/resolv.conf; done;;
esac
F
chmod +x "$I/udhcpc.script"
# The network, in the editor's own words: one card at a time, the cable's
# (eth0) or a wireless one (wlan0).
cat > "$I/net-off" <<'F'
#!/bin/sh
for i in eth0 wlan0; do
  [ -s /tmp/dhcp.$i ] && kill $(cat /tmp/dhcp.$i) 2>/dev/null
  rm -f /tmp/dhcp.$i
  [ -e /sys/class/net/$i ] && ifconfig $i 0.0.0.0 down
done
:
F
cat > "$I/wired" <<'F'
#!/bin/sh
# wired: the network through the cable
[ -e /sys/class/net/eth0 ] || { echo "No network card for a cable"; exit 1; }
net-off
echo "Using the cable"
ifconfig eth0 up
exec udhcpc -i eth0 -p /tmp/dhcp.eth0 -b -S -s /etc/udhcpc.script >/dev/null 2>&1
F
cat > "$I/wifi" <<'F'
#!/bin/sh
# wifi NAME: join a wireless network; with no name, the last one again.
# (Never with an empty name: the card would join whatever it hears.)
[ -e /sys/class/net/wlan0 ] || { echo "No wireless card"; exit 1; }
[ $# -gt 0 ] && printf %s "$*" > /etc/wifi.name
[ -s /etc/wifi.name ] || { echo "usage: wifi NAME   (wifis  lists them)"; exit 1; }
name=$(cat /etc/wifi.name)
net-off
iwconfig wlan0 mode managed
if [ -s /etc/wifi.key ]; then iwconfig wlan0 key "s:$(cat /etc/wifi.key)"
else iwconfig wlan0 key off; fi
iwconfig wlan0 essid -- "$name" || exit 1
ifconfig wlan0 up || exit 1
n=0
until [ "$(cat /sys/class/net/wlan0/carrier 2>/dev/null)" = 1 ]; do
  n=$((n + 1))
  [ $n -gt 15 ] && { ifconfig wlan0 down; echo "Not joined: $name"; exit 1; }
  sleep 1
done
echo "Joined $name"
udhcpc -i wlan0 -p /tmp/dhcp.wlan0 -t 8 -n -S -s /etc/udhcpc.script >/dev/null 2>&1 ||
  { echo "It gave no address"; exit 1; }
ifconfig wlan0 | sed -n 's/.*inet addr:\([^ ]*\).*/My address is \1/p'
F
cat > "$I/wifi-key" <<'F'
#!/bin/sh
# wifi-key KEY: the WEP key for the next  wifi , 5 or 13 letters; or none
printf %s "$*" > /etc/wifi.key
F
cat > "$I/wifis" <<'F'
#!/bin/sh
# wifis: every network in earshot
[ -e /sys/class/net/wlan0 ] || { echo "No wireless card"; exit 1; }
was=$(cat /sys/class/net/wlan0/carrier 2>/dev/null)
if [ -z "$was" ]; then      # off: on, but with a name nothing answers to
  iwconfig wlan0 essid -- "(only listening)"; ifconfig wlan0 up; sleep 2
fi
iwlist wlan0 scan | awk '
  function out() { if (c) printf "%-34s channel %-3s %s\n", n, ch, k }
  / Cell /    { out(); c = 1; n = ch = k = "" }
  /Channel[: ]/ && ch == "" { ch = $0; sub(/.*Channel[: ]*/, "", ch); sub(/[^0-9].*/, "", ch) }
  /key:on/    { k = "with a key" }
  /ESSID:/    { n = $0; sub(/^ *ESSID:/, "", n) }
  END         { out(); if (!c) print "No networks heard" }'
[ -z "$was" ] && ifconfig wlan0 down
:
F
cat > "$I/wifi-card" <<'F'
#!/bin/sh
# wifi-card SECS: wait for a wireless card to turn up, and call it wlan0.
# Its driver names it as if it were another cable's.
n=0
while [ $n -le ${1:-0} ]; do
  for d in /sys/class/net/*/phy80211; do
    [ -e "$d" ] || continue
    d=${d%/phy80211}; d=${d##*/}
    [ $d = wlan0 ] || ip link set $d name wlan0
    [ -e /sys/class/net/eth0 ] || ip link set eth1 name eth0 2>/dev/null
    exit 0
  done
  sleep 1; n=$((n + 1))
done
exit 1
F
chmod +x "$I/net-off" "$I/wired" "$I/wifi" "$I/wifi-key" "$I/wifis" "$I/wifi-card"
# scan: a little port knocker, so there is no need for nmap
cat > "$I/scan" <<'F'
#!/bin/sh
h=$1
[ -n "$h" ] || { echo "usage: scan HOST [22,80,443 | 1-1024]  (default: common ports)"; exit 1; }
for part in $(echo "${2:-21,22,23,25,53,80,110,139,143,443,445,3306,3389,8080}" | tr ',' ' '); do
  case $part in *-*) a=${part%-*}; b=${part#*-};; *) a=$part; b=$part;; esac
  p=$a
  while [ "$p" -le "$b" ]; do
    nc -w 1 "$h" "$p" </dev/null >/dev/null 2>&1 && echo "$h:$p open"
    p=$((p + 1))
  done
done
F
chmod +x "$I/scan"
# ssh: the usual name for dropbear's client (it answers to dbclient)
cat > "$I/ssh" <<'F'
#!/bin/sh
exec dbclient "$@"
F
chmod +x "$I/ssh"
# forth: the firmware's own, as a program
cat > "$I/forth" <<'F'
#!/bin/sh
exec x86forth /lib/forth.dic "$@"
F
chmod +x "$I/forth"
{ cat <<F
dir /bin 755 0 0
dir /dev 755 0 0
dir /etc 755 0 0
dir /mnt 755 0 0
dir /proc 755 0 0
dir /sys 755 0 0
dir /tmp 1777 0 0
dir /root 700 0 0
nod /dev/console 600 0 0 c 5 1
file /init $I/init 755 0 0
file /etc/udhcpc.script $I/udhcpc.script 755 0 0
file /bin/busybox $L/$B 755 0 0
F
  for a in sh ls cat echo mount umount uname dmesg ps free ed vi less more cp mv rm mkdir \
           sleep date hexdump grep sed awk top reboot poweroff clear setsid cttyhack sync \
           ifconfig route ip udhcpc ping telnet nc wget tftp ftpget nslookup traceroute \
           arp netstat hostname dd mknod head tail wc sort tr cut find kill ln chmod; do
    echo "slink /bin/$a busybox 777 0 0"
  done
  for t in scan net-off wired wifi wifi-key wifis wifi-card; do
    echo "file /bin/$t $I/$t 755 0 0"
  done
  # the extra tools, if tools/pc-linux-tools.sh has built them
  if [ -s "$E/dropbearmulti" ]; then
    echo "file /bin/dropbearmulti $E/dropbearmulti 755 0 0"
    for a in dbclient scp dropbearkey; do echo "slink /bin/$a dropbearmulti 777 0 0"; done
    echo "file /bin/ssh $I/ssh 755 0 0"
  fi
  if [ -s "$E/x86forth" ] && [ -s "$E/forth.dic" ]; then
    echo "dir /lib 755 0 0"
    echo "file /bin/x86forth $E/x86forth 755 0 0"
    echo "file /lib/forth.dic $E/forth.dic 644 0 0"
    echo "file /bin/forth $I/forth 755 0 0"
  fi
  if [ -z "$X" ] && [ -s "$E/iwmulticall" ]; then
    echo "file /bin/iwmulticall $E/iwmulticall 755 0 0"
    for a in iwconfig iwlist iwgetid iwpriv; do echo "slink /bin/$a iwmulticall 777 0 0"; done
  fi
  for t in tcpdump socat swyftdisk; do
    [ -s "$E/$t" ] && echo "file /bin/$t $E/$t 755 0 0"
  done
} > "$L/initramfs.list"

cd "$K"
make -s ARCH=i386 tinyconfig
cat >> .config <<F
CONFIG_BLK_DEV_INITRD=y
CONFIG_INITRAMFS_SOURCE="$L/initramfs.list"
CONFIG_RD_XZ=y
CONFIG_INITRAMFS_COMPRESSION_XZ=y
CONFIG_BINFMT_ELF=y
CONFIG_BINFMT_SCRIPT=y
CONFIG_PRINTK=y
CONFIG_EARLY_PRINTK=y
CONFIG_TTY=y
CONFIG_VT=y
CONFIG_VT_CONSOLE=y
CONFIG_UNIX98_PTYS=y
CONFIG_SERIAL_8250=y
CONFIG_SERIAL_8250_CONSOLE=y
CONFIG_INPUT=y
CONFIG_INPUT_KEYBOARD=y
CONFIG_KEYBOARD_ATKBD=y
CONFIG_SERIO=y
CONFIG_SERIO_I8042=y
CONFIG_FB=y
CONFIG_FB_VESA=y
CONFIG_FRAMEBUFFER_CONSOLE=y
CONFIG_DEVTMPFS=y
CONFIG_PROC_FS=y
CONFIG_SYSFS=y
CONFIG_FUTEX=y
CONFIG_MULTIUSER=y
CONFIG_POSIX_TIMERS=y
CONFIG_COMPAT_32BIT_TIME=y
CONFIG_PCI=y
CONFIG_NET=y
CONFIG_INET=y
CONFIG_PACKET=y
CONFIG_UNIX=y
CONFIG_NETDEVICES=y
CONFIG_ETHERNET=y
CONFIG_NET_VENDOR_BROADCOM=y
CONFIG_TIGON3=y
CONFIG_NET_VENDOR_8390=y
CONFIG_NE2K_PCI=y
CONFIG_NET_VENDOR_INTEL=y
CONFIG_E1000=y
CONFIG_IPV6=n
CONFIG_BLOCK=y
CONFIG_BLK_DEV_FD=y
CONFIG_USB_SUPPORT=y
CONFIG_USB=y
CONFIG_USB_EHCI_HCD=y
CONFIG_USB_EHCI_PCI=y
CONFIG_USB_UHCI_HCD=y
CONFIG_USB_OHCI_HCD=y
CONFIG_USB_OHCI_HCD_PCI=y
CONFIG_USB_STORAGE=y
CONFIG_SCSI=y
CONFIG_BLK_DEV_SD=y
CONFIG_FAT_FS=y
CONFIG_VFAT_FS=y
CONFIG_NLS_CODEPAGE_437=y
CONFIG_NLS_ISO8859_1=y
CONFIG_NLS_ASCII=y
F
if [ -n "$X" ]; then cat >> .config <<F
CONFIG_M486SX=y
CONFIG_MODIFY_LDT_SYSCALL=y
CONFIG_MATH_EMULATION=y
CONFIG_NET_VENDOR_RDC=y
CONFIG_R6040=y
CONFIG_NET_VENDOR_REALTEK=y
CONFIG_8139TOO=y
F
else cat >> .config <<F
CONFIG_MPENTIUMM=y
CONFIG_PCCARD=y
CONFIG_PCMCIA=y
CONFIG_PCMCIA_LOAD_CIS=n
CONFIG_YENTA=y
CONFIG_WIRELESS=y
CONFIG_CFG80211=y
CONFIG_WLAN=y
CONFIG_WLAN_VENDOR_INTERSIL=y
CONFIG_HERMES=y
CONFIG_PCMCIA_HERMES=y
F
fi
make -s ARCH=i386 olddefconfig
[ -z "$X" ] || grep -q ^CONFIG_MATH_EMULATION=y .config || { echo "no floating point emulation"; exit 1; }
make -s ARCH=i386 -j"$(nproc)" bzImage
cp arch/x86/boot/bzImage "$R/build/pc/linux$X.bz"
echo "build/pc/linux$X.bz is ready ($(du -h "$R/build/pc/linux$X.bz" | cut -f1))"

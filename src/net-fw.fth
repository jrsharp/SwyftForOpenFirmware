\ Swyft for Open Firmware
\ FirmWorks' network stack as three device nodes, each the parent of the
\ next, as the stack expects: /swyft-net is the Ethernet card (the
\ platform's wire-open, frame-in and frame-out), ip is their obp-tftp
\ package, which gets an address by DHCP when it is opened, and tcp is
\ their TCP.  Opening /swyft-net/ip/tcp:HOST opens all three.
\ Their attr-ip.fth is left out: it records the addresses in /chosen for
\ an operating system to find, and on Apple's firmware that fails.
fload ofw-shim.fth
hex
variable depth-was   depth depth-was !
\ nodes#: how many nodes are being built, for apple.fth to finish them if a
\ file fails to compile (a node left unfinished harms the device tree)
0 nodes# !
variable wire-on?                      \ the card has been started
variable rx#   variable tx#            \ frames heard and sent, for  net.
dev / new-device " swyft-net" device-name  1 nodes# +!
: open ( -- ok? ) wire-open dup if wire-on? on then ;
: close ( -- ) ;
: read ( addr len -- n ) frame-in dup 1 < if drop -2 else 1 rx# +! then ;
: write ( addr len -- n ) 1 tx# +!  tuck frame-out ;
: mac-address ( -- addr len ) my-mac 6 ;
new-device " ip" device-name  1 nodes# +!
: mac-address ( -- addr len ) " mac-address" $call-parent ;
fload fw-support.fth
fload fw-ethernet.fth
fload fw-occhksum.fth
fload fw-ip.fth
fload fw-ipfr.fth
fload fw-arp.fth
fload fw-udp.fth
fload fw-random.fth
fload fw-adaptime.fth
fload fw-bootp.fth
fload fw-dhcp.fth
fload fw-tftp.fth
fload fw-netload.fth
fload fw-encdec.fth
fload fw-dns.fth
new-device " tcp" device-name  1 nodes# +!
fload fw-tcp.fth
\ their connect, with the timers run and an end to the waiting
variable dial-ms
: dial-on? ( -- f ) alive?  get-msecs dial-ms @ - 0< and ;
: dial ( port -- ok? )
  true to alive?  start-connect  get-msecs d# 15000 + dial-ms !
  begin poll alarms  ts established < while
    dial-on? 0= if false exit then
  repeat true ;
finish-device finish-device finish-device device-end  0 nodes# !
\ two of their files leave a number on the stack
: tidy ( ... -- ) begin depth depth-was @ > while drop repeat ;
tidy

\ the line itself, over this stack
: net-path ( -- addr len ) " /swyft-net/ip/tcp:" ;
: net-dial ( -- addr len ) " dial" ;
fload net-line.fth
\ Between calls the card is emptied a few frames at a time, from the
\ editor's idle loop: left alone it fills up, and on Apple's firmware it
\ then hears nothing more.
5f0 bigalloc constant net-spill
: net-idle ( -- )
  wire-on? @ 0=  net-ih 0<> or if exit then
  8 0 do net-spill 5f0 frame-in 1 < if leave then loop ;
' net-idle to wire-idle
\ net. : how the line stands.  Type it on a line and press ANSWER.
: net-n. ( n -- ) base @ >r decimal <# u#s u#> type r> base ! ;
: net-ip. ( name len -- )              \ an address the ip node keeps
  " /swyft-net/ip" find-package 0= if 2drop ." ?" exit then
  find-method 0= if ." ?" exit then
  execute 4 0 do dup i + c@ net-n.  i 3 < if ." ." then loop drop ;
: net. ( -- )
  wire-on? @ if ." card on" else ." card off" then
  ." , sent " tx# @ net-n.  ." , heard " rx# @ net-n.
  net-ih if ." , call up" else ." , no call" then cr
  ." me " " my-ip-addr" net-ip.  ."  router " " router-ip-addr" net-ip.
  ."  names " " name-server-ip" net-ip.  ."  far end " " his-ip-addr" net-ip. ;

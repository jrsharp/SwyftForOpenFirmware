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

\ ------------------------------------------------------------ the line
\ Where to call: tcp!host!port, as Plan 9 writes it; or host!port; or
\ host alone, for port 23.  The host is a name or four numbers with dots.
0 value net-ih   variable to-port
create dial-dev 80 allot   variable dd#
: dd+ ( addr len -- ) tuck dial-dev dd# @ + swap move  dd# +! ;
: number10 ( addr len -- addr' len' n ok? )
  0 0 2swap
  begin dup if over c@ ascii 0 - 0a u< else false then while
    over c@ ascii 0 - >r
    2swap swap d# 10 * r> + swap 1+ 2swap  1 /str
  repeat 2swap 0<> ;
: split ( addr len c -- addr len1 rest len2 )  \ at the first c
  >r 2dup begin dup if over c@ r@ <> else false then while 1 /str repeat
  r> drop  dup >r 2swap r> - 2swap  dup if 1 /str then ;
: where ( addr len -- host len )       \ and to-port
  over " tcp!" comp 0=  over 4 > and if 4 /str then
  d# 23 to-port !  ascii ! split
  dup if number10 if to-port ! else drop then then 2drop ;

\ A telnet server opens by asking what the terminal can do.  There is no
\ terminal: every offer is declined and every request refused, and the
\ asides are kept out of the text.  tn: 0 text, 1 after IAC, 2 after
\ WILL WONT DO or DONT, 3 inside a longer aside, 4 at an IAC inside one.
variable tn   variable tn-verb   create tn-re 3 allot
: net-send ( addr len -- ) " write" net-ih $call-method drop ;
: tn-refuse ( option -- )
  tn-verb @ 0fd = if 0fc else tn-verb @ 0fb = if 0fe else 0 then then
  ?dup 0= if drop exit then
  0ff tn-re c!  tn-re 1+ c!  tn-re 2+ c!  tn-re 3 net-send ;
: tn-byte ( c -- c true | false )
  tn @ 0= if dup 0ff = if drop 1 tn !  false else true then exit then
  tn @ 1 = if
    dup 0fa = if drop 3 tn !  false exit then
    dup 0fb 0ff within if tn-verb !  2 tn !  false exit then
    0 tn !  0ff = if 0ff true else false then exit then
  tn @ 2 = if tn-refuse  0 tn !  false exit then
  tn @ 3 = if 0ff = if 4 tn ! then  false exit then
  0f0 = if 0 else 3 then tn !  false ;

: net-close ( -- )
  net-ih ?dup if 0 to net-ih  ['] close-dev catch if drop then then ;
: (net-open) ( host len -- ok? )
  0 dd# !  " /swyft-net/ip/tcp:" dd+ dd+
  dial-dev dd# @ open-dev dup to net-ih 0= if false exit then
  to-port @ " dial" net-ih $call-method ;
: net-open ( addr len -- msg len )     \ an empty message: connected
  net-close  0 tn !
  where dup 1 40 within 0= if 2drop " Highlight where to call" exit then
  get-msecs d# 30000 + 1 or net-until !
  cap-on  ['] (net-open) catch  cap-off  0 olen !   \ what it prints: unseen
  0 net-until !
  ?dup if nip nip -1 = if " The network did not answer"
          else " That place was not found" then  net-close exit then
  0= if net-close " There was no answer" exit then  0 0 ;
: net-read ( addr len -- n )           \ -1: the call is over
  net-ih 0= if 2drop -1 exit then
  alarms  over swap " read" net-ih $call-method   ( addr n )
  dup -1 = if 2drop net-close -1 exit then
  dup 1 < if 2drop 0 exit then
  raw-line? @ if nip exit then
  0 swap 0 ?do                         ( addr kept )
    over i + c@ tn-byte if 2 pick 2 pick + c!  1+ then
  loop nip ;
create eol 0d c, 0a c,
: net-write ( addr len -- )            \ a return ends a line
  net-ih 0= if 2drop exit then
  raw-line? @ if net-send exit then
  bounds ?do
    i c@ 0d = if
      to-port @ d# 23 = if eol 2 else eol 1+ 1 then net-send
    else i 1 net-send then
  loop ;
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
' net-open to line-open   ' net-read to line-read
' net-write to line-write   ' net-close to line-close

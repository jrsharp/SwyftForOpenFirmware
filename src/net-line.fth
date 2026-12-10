\ Swyft for Open Firmware
\ The phone's line, over TCP.  Whoever loads this (net-fw.fth, or net-pc.fth
\ where the firmware has a network stack of its own) has said where the
\ stack is: net-path ( -- addr len ) is the device to open, with the host
\ to follow it; net-dial ( -- addr len ) names its method ( port -- ok? )
\ that connects; and  alarms  runs its timers.
hex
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
defer net-ready   ' noop to net-ready  \ what is wanted before a call
: (net-open) ( host len -- ok? )
  net-ready  0 dd# !  net-path dd+ dd+
  dial-dev dd# @ open-dev dup to net-ih 0= if false exit then
  to-port @ net-dial net-ih $call-method ;
\ A place is a name or a number: letters, digits, dots and hyphens.  A
\ line of ordinary words is not one, and is not given to the firmware.
: place? ( addr len -- f )
  bounds ?do
    i c@ dup ascii . = over ascii - = or
    over ascii 0 - 0a u< or  swap 20 or ascii a - d# 26 u< or
    0= if false unloop exit then
  loop true ;
: net-open ( addr len -- msg len )     \ an empty message: connected
  net-close  0 tn !
  where dup 1 40 within 0= if 2drop " Highlight where to call" exit then
  2dup place? 0= if 2drop " That is not a place to call" exit then
  get-msecs d# 30000 + 1 or net-until !
  keys-stay on  cap-on  ['] (net-open) catch  cap-off  keys-stay off  0 olen !   \ what it prints: unseen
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
' net-open to line-open   ' net-read to line-read
' net-write to line-write   ' net-close to line-close

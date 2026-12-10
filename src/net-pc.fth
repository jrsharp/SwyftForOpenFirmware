\ Swyft for Open Firmware
\ The network on FirmWorks' own firmware: its stack is there already, and
\ the firmware runs its timers itself.  tcp is its name for TCP over the
\ first network card.
hex
variable net-until                     \ when to give up; or 0
\ The firmware would ask for an address for ever.  It calls  pause , which
\ is there for multitasking, each time it looks for a frame.
: net-pause ( -- )
  net-until @ ?dup if get-msecs swap - 0< 0= if 0 net-until ! -1 throw then then ;
' net-pause to pause
: alarms ( -- ) ;
: net-path ( -- addr len ) " tcp:" ;
: net-dial ( -- addr len ) " connect" ;
fload net-line.fth

\ --------------------------------------------- staying on the network
\ The firmware opens its stack for each call and closes it after.  We open
\ it once more ourselves and leave it so: what is opened later finds it
\ and shares it (obp-tftp-ih; its package  ip  looks there).  So the
\ card stays on, the address stays ours, and whoever asks for either is
\ answered: for the address by the stack, whenever it is read, and pings
\ by  answered  below.  Reading is done by the editor's idle loop, or by
\ the call if there is one.
0 value kept                           \ the stack, held open; or 0
variable kept-at                       \ since when
variable kept-used                     \ this call has got as far as using it
: my-ip ( -- addr | 0 )                \ where the firmware keeps it
  " /packages/obp-tftp" find-package 0= if 0 exit then
  " my-ip-addr" rot find-method if execute else 0 then ;
my-ip value me
: keep-drop ( -- )                     \ and the address with it
  kept 0 to kept ?dup if ['] close-dev catch if drop then then
  me if me 4 erase then ;
\ Given up on, the firmware leaves the card open; cards-shut  puts it right.
defer cards-shut   ' noop to cards-shut
: (keep-up) ( -- ih | 0 )
  net-until @ 0= if get-msecs d# 20000 + 1 or net-until ! then
  my-self >r  " net//obp-tftp:last" ['] open-dev catch if 2drop 0 then
  r> to my-self  0 net-until ! ;
: keep-up ( -- ok? )
  kept 0= if (keep-up) to kept  get-msecs kept-at ! then
  kept if kept to obp-tftp-ih true exit then   \ ( ping  makes it forget)
  me if me 4 erase then  cards-shut  false ;
\ Before a call.  The firmware does not say how long the address is lent
\ for, so after half an hour it is asked for again.
defer link-lost? ( -- f )   ' false to link-lost?
: keep-ready ( -- )
  kept-used on
  kept if
    get-msecs kept-at @ - d# 1800000 u< 0=  link-lost? or if keep-drop then
  then net-until @ keep-up 0= throw  net-until ! ;
' keep-ready to net-ready
: keep-open ( addr len -- msg len )    \ no luck: from the start, next time
  kept-used off  net-open  dup kept-used @ and if keep-drop then ;
' keep-open to line-open
: keep-poll ( -- )
  0 " set-timeout" kept $call-method   \ only what is there already
  8 0 do 800 " receive-ethernet-packet" kept $call-method
    if leave else 2drop then loop ;
: keep-idle ( -- )
  kept 0= net-ih or if exit then
  ['] keep-poll catch if 0 to kept then ;
' keep-idle to wire-idle

\ A ping: a frame (0800) with a whole IP packet (45, no pieces) of ICMP (1)
\ that is a request (8), to this card and this address.  The answer is the
\ same again with both ends exchanged and the 8 made 0, and the sum of the
\ ICMP part put right by as much; the IP part's does not change.
: pinged? ( addr len -- f )
  2a < kept 0= or me 0= or if drop false exit then
  dup c@ 1 and if drop false exit then
  dup 0c + c@ 8 <>  over 0d + c@ or  if drop false exit then
  dup 0e + c@ 45 <> over 17 + c@ 1 <> or  over 22 + c@ 8 <> or
  over 14 + c@ 3f and or  over 15 + c@ or if drop false exit then
  1e + me 4 comp 0= ;
: c-swap ( a b n -- )
  0 do 2dup c@ swap c@  2 pick c!  2 pick c!  1+ swap 1+ swap loop 2drop ;
: ping-turn ( addr -- )
  dup dup 6 + 6 c-swap  dup 1a + over 1e + 4 c-swap  0 over 22 + c!
  24 + dup c@ 8 lshift over 1+ c@ or  800 +  dup ffff > if ffff and 1+ then
  2dup 8 rshift swap c!  swap 1+ c! ;
\ For a card's  read : send-xt is ( addr len -- ok? ).  A ping is dealt with
\ and the reader is told there was nothing (-2).
: answered ( addr n send-xt -- n' )
  >r dup 1 < if nip r> drop exit then
  2dup pinged? 0= if nip r> drop exit then
  over ping-turn  r> execute drop  -2 ;

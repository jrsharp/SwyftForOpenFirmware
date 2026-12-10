\ Swyft for Open Firmware
\ Lucent's WaveLAN card, in the slot of pc-slot.fth.  The chip is called
\ Hermes.  It does the radio's work by itself, and is asked for things: a
\ command in one register, an answer in another.  All it knows is kept in
\ records with numbers (fc.. what it is told, fd.. what it tells), and
\ those, and frames, are read and written through a window of one word.
\ After Linux's orinoco driver; docs/WAVELAN.md tells the story.
hex
: wl@ ( reg -- w ) pk-io + pw@ ;
: wl! ( w reg -- ) pk-io + pw! ;

: wl-until ( bits ms -- ok? )          \ till one of these events
  get-msecs + begin
    over 30 wl@ and if 2drop true exit then
    dup get-msecs - 0< until 2drop false ;
: wl-ack ( bits -- ) 34 wl! ;
: wl-free? ( -- ok? )                  \ will it take a command?
  d# 1000 0 do 0 wl@ 8000 and 0= if unloop true exit then
    d# 10 us loop false ;
: wl-do ( p cmd -- status )            \ 0 is good; -1 no answer
  wl-free? 0= if 2drop -1 exit then
  0 6 wl!  0 4 wl!  swap 2 wl!  0 wl!
  10 d# 2000 wl-until 0= if -1 exit then
  8 wl@ 7f00 and  10 wl-ack ;

: wl-seek ( offset id -- ok? )         \ point the window
  18 wl!  1c wl!  d# 5000 0 do
    1c wl@ c000 and 0= if unloop true exit then  1 us loop false ;
: wl-in ( addr len -- )
  bounds ?do 36 wl@ dup i c!  8 rshift i 1+ c! 2 +loop ;
: wl-out ( addr len -- )
  bounds ?do i c@ i 1+ c@ 8 lshift or 36 wl! 2 +loop ;

\ Records: how many words (counting the number), the number, the rest.
200 constant /wl-buf   create wl-buf /wl-buf allot
: wl-rec@ ( id -- addr len )           \ 0 long if there is none
  dup 21 wl-do if drop wl-buf 0 exit then
  0 swap wl-seek 0= if wl-buf 0 exit then
  36 wl@ 1- 0 max 2* /wl-buf min  36 wl@ drop
  wl-buf swap 2dup wl-in ;
: wl-rec! ( addr len id -- ok? )
  0 over wl-seek 0= if 3drop false exit then
  over 1+ 2/ 1+ 36 wl!  dup 36 wl!
  >r wl-out  r> 121 wl-do 0= ;
create wl-w 2 allot
: wl-n! ( n id -- ok? )
  >r dup wl-w c!  8 rshift wl-w 1+ c!  wl-w 2 r> wl-rec! ;
: le ( addr -- w ) dup c@ swap 1+ c@ 8 lshift or ;
: wl-n@ ( id -- n ) wl-rec@ if le else drop -1 then ;
create wl-name 24 allot
: wl-$! ( addr len id -- ok? )         \ a name: its length, its letters
  >r 20 min  wl-name 24 erase  dup wl-name c!
  tuck wl-name 2 + swap move  wl-name swap 2 + r> wl-rec! ;

create wl-own 6 allot                  \ the card's address
: wl-init ( -- ok? )
  0 32 wl!  ffff wl-ack  0 0 wl-do if false exit then
  fc01 wl-rec@ 6 = if wl-own 6 move true else drop false then ;
: wl-up ( -- ok? )                     \ from an empty slot to a live chip
  pk-map 0= if false exit then  pk-on 0= if false exit then
  pk-look  1 pk-use  wl-init ;

\ ------------------------------------------------------- who is out there
\ Listening only: the card takes in whatever is on one channel, and joins
\ nothing.  A frame has 3c bytes of the card's and the radio's own before
\ it; the length is at 2c, and three addresses at 12, 18 and 1e.
create wl-fr 1000 allot
: wl-f ( offset -- addr ) wl-fr + ;
: wl-hear ( ms -- len | 0 | -1 )       \ -1: something that would not do
  1 swap wl-until 0= if 0 exit then
  0 20 wl@ wl-seek 0= if 1 wl-ack -1 exit then
  0 wl-f 3c wl-in  2c wl-f le f00 min
  dup if 3c wl-f over wl-in  else drop -1 then  1 wl-ack
  0 wl-f le 3 and if drop -1 then ;    \ damaged, or a cipher not ours
variable wl-opens                      \ how many have it open
\ What is heard is kept by name: strength, cipher or not, the name.
22 constant /wl-seen   variable wl-seen#
create wl-seen /wl-seen 20 * allot
: wl-nth ( n -- addr ) /wl-seen * wl-seen + ;
: wl-find ( -- addr )                  \ the place for the name in wl-fr
  wl-seen# @ 0 ?do
    i wl-nth 2 + 49 wl-f over c@ 1+ comp 0= if
      i wl-nth unloop exit then
  loop  wl-seen# @ 1f min dup wl-nth dup 2 erase  swap 1+ wl-seen# ! ;
: wl-note ( -- )                       \ a beacon, unless it gives no name
  48 wl-f c@ if exit then  49 wl-f c@ 1 20 between 0= if exit then
  4a wl-f c@ 0= if exit then
  wl-find  49 wl-f over 2 + 49 wl-f c@ 1f min 1+ move
  2 + dup c@ 1f min over c!  2 -
  46 wl-f le 10 and over 1+ c!
  7 wl-f c@ over c@ max swap c! ;
\ A menu, as the boot menu is: LEAP to a number and press ANSWER, which
\ hands over what comes after the tab.
: .wl ( n addr -- )
  swap base @ swap decimal dup .  d# 10 < if space then  base !
  dup c@ dup 5a < if 4b < if ." weak   " else ." fair   " then
    else drop ." strong " then
  dup 1+ c@ if ."  cipher" else ."  open  " then
  9 emit ." wifi " 2 + count type cr ;
: .wifis ( -- )                        \ the strongest first
  wl-seen# @ 0 ?do
    0 0 wl-seen# @ 0 ?do               ( best addr )
      over i wl-nth c@ < if 2drop i wl-nth dup c@ swap then loop
    nip dup if i 1+ over .wl  0 swap c! else drop then
  loop ;
\ The card is reset for each channel.  If it is only told to change, it is
\ deaf after two or three; a disable between them can stop it altogether.
: wl-tune ( channel -- )
  wl-init drop  dup fc03 wl-n! drop
  0 b38 wl-do drop  0 1 wl-do drop  838 wl-do drop ;

\ ---------------------------------------------------------- joining one
\ wl-net and wl-key are the network's name and its WEP key: nothing for an
\ open one, else 5 characters (13, on a Gold card).  WEP keeps nobody out
\ nowadays, and the card knows nothing better.
create wl-net 22 allot   wl-net 22 erase     \ counted
create wl-key 10 allot   wl-key 10 erase
variable wl-link   variable wl-fid
: wl-put ( addr len to max -- ) rot min  2dup swap c!  swap 1+ swap move ;
: wl-keys ( -- )                       \ four of (length, 14 bytes)
  wl-buf 40 erase
  wl-key c@ 5 > if d else 5 then wl-buf c!
  wl-key count wl-buf 2 + swap move
  wl-buf 40 fcb0 wl-rec! drop  0 fcb1 wl-n! drop ;
: wl-info ( -- )                       \ the card has news: joined, or not
  30 wl@ 80 and 0= if exit then
  0 10 wl@ wl-seek if 36 wl@ drop  36 wl@ f200 = if
    36 wl@ wl-link ! then then  80 wl-ack ;
: wl-on? ( -- f ) wl-link @ dup 1 = over 3 = or swap 5 = or ;
: wl-join ( -- ok? )
  0 wl-link !  wl-init 0= if false exit then
  1 fc00 wl-n!                         \ a station, with an access point
  wl-net count fc02 wl-$! and
  d# 2304 fc07 wl-n! and   3 fc84 wl-n! and   0 fc09 wl-n! and
  wl-key c@ if wl-keys  1 fc21 wl-n! and then
  wl-key c@ 0<> 1 and fc20 wl-n! and  0= if false exit then
  0 f38 wl-do drop
  d# 1600 a wl-do if false exit then
  8 d# 100 wl-until 0= if false exit then
  22 wl@ wl-fid !  8 wl-ack
  0 1 wl-do 0=  d# 100 0 do wl-info wl-on? if leave then d# 50 ms loop ;

\ ------------------------------------------------------------- frames
\ On a wire a frame is (to, from, kind, data).  On the air the kind is
\ after six bytes more, aa aa 03 0 0 0, and the card wants the length in
\ its old place.
create wl-snap aa c, aa c, 3 c, 0 c, 0 c, 0 c,
create wl-tx 700 allot
: wl-send ( addr len -- ok? )
  dup e < over 5ea > or if 2drop false exit then
  wl-tx 42 erase  6 wl-tx c + c!       \ tell me how it went
  2dup drop wl-tx 2e + c move
  dup 6 - dup 8 rshift wl-tx 3a + c!  wl-tx 3b + c!
  wl-snap wl-tx 3c + 6 move
  tuck c /string wl-tx 42 + swap move  ( len )
  0 wl-fid @ wl-seek 0= if drop false exit then
  wl-tx swap 36 + wl-out
  wl-fid @ 10b wl-do if false exit then
  8 d# 200 wl-until 0= if false exit then   \ the buffer comes back
  22 wl@ wl-fid !  8 wl-ack  6 wl-ack  true ;
: wl-recv ( addr max -- len | -2 | -1 )
  wl-info  0 wl-hear dup 0= if 3drop -2 exit then
  dup 8 < if 3drop -1 exit then        ( addr max n )
  3c wl-f wl-snap 5 comp if 3drop -1 exit then
  12 wl-f 36 wl-f 6 move               \ to; from; then the kind
  e wl-f 1+ c@ 2 and if 1e else 18 then wl-f 3c wl-f 6 move
  6 + min  36 wl-f -rot dup >r move r> ;

' line-rate behavior value wl-rate-was
\ A chip that has stopped answering makes every question wait two seconds,
\ and one is asked each second.  So it is taken for lost, and not asked
\ again until the next call, which starts it afresh.
: wl-dead? ( -- f ) wl-free? 0=  30 wl@ ffff = or ;
\ The speed it is sending at, for the light on the ruler.
: wl-rate ( -- n )                     \ 1, 2, 6 (it means 5.5), b
  wl-opens @ 0= if wl-rate-was execute exit then  wl-on? 0= if 0 exit then
  fd44 wl-n@ dup 1 0c within 0= if drop -1 then   \ joined, but no speed
  dup 0< if wl-dead? if drop 0 wl-link ! 0 then then ;

\ --------------------------------------------- as the firmware wants it
\ As pc-bcm.fth does it: set up when first opened, off when last closed.
\ The slot's power goes too, before anything else is given the machine.
\ wifi  has it open too, from joining until  wired , so that it stays
\ joined between calls: the card sees to that by itself.
variable wl-held                       \ 1 while wifi has it open
: wl-busy? ( -- f ) wl-opens @ wl-held @ > ;
: wl-empty ( -- )                      \ what came that nobody asked for
  8 0 do wl-info  0 wl-hear 0= if leave then loop ;
: wl-open ( -- ok? )
  wl-opens @ if
    wl-busy? 0= if
      wl-empty  wl-on? 0= if wl-join 0= if false exit then then
    then  1 wl-opens +! true exit then
  wl-up 0= if false exit then
  wl-join 0= if pk-off false exit then  1 wl-opens !
  wl-on? 0= if ." Not joined yet: " wl-net count type cr then  true ;
: wl-close ( -- )
  wl-opens @ 0= if exit then  -1 wl-opens +!
  wl-opens @ 0= if pk-off then ;
: wl-stop ( -- ) 0 wl-opens !  0 wl-held !  pk-off ;
' wire-idle behavior value wl-idle-was
: wl-idle ( -- )                       \ when no key waits
  net-ih if exit then
  wl-opens @ if
    30 wl@ ffff = if keep-drop wl-stop exit then   \ it was pulled out
    wl-busy? 0= if wl-empty then
  then  wl-idle-was execute ;          \ the stack reads it, if there is one
' cards-shut behavior value wl-shut-was
: wl-shut ( -- ) wl-held @ wl-opens !  wl-shut-was execute ;
: wl-lost? ( -- f ) wl-opens @ 0<>  wl-on? 0= and ;
: wl-read ( addr len -- len' | -2 | -1 )
  over swap wl-recv  ['] wl-send answered ;
: wl-release ( -- ) wl-held @ if 0 wl-held !  wl-close then ;
: wl-hold ( -- ok? )                   \ join, and stay
  wl-release
  wl-up 0= if ." No WaveLAN card" cr false exit then
  wl-join wl-on? and  dup if 1 wl-opens !  1 wl-held ! else pk-off then ;
' linux-leave behavior value wl-leave-was
' reset-all behavior value wl-reset-was
: wl-leave ( -- ) wl-stop  wl-leave-was execute ;
: wl-restart ( -- ) wl-stop  wl-reset-was execute ;

\ Linux is told of the network we are on, so that it can join it too (the
\ words of its command line, tools/pc-linux.sh reads them): in hex, since
\ a name may have spaces in it, or anything else.
: l+$ ( addr len $ -- addr len' ) 2over + swap dup >r move r> + ;
: l+digit ( addr len n -- addr len' )
  f and dup 9 > if 57 else 30 then +  >r 2dup + r> swap c!  1+ ;
: l+hex ( addr len $ -- addr len' )
  bounds ?do i c@ 4 rshift l+digit  i c@ l+digit loop ;
: wl-linux ( addr len -- addr len' )
  wl-held @ 0= if exit then
  "  swyft.wifi=" l+$  wl-net count l+hex
  wl-key c@ if "  swyft.wep=" l+$  wl-key count l+hex then ;

create net-was 80 allot   net-was 80 erase
: wired ( -- )                         \ the network through the cable again
  net-ih if ." Hang up first" cr exit then
  keep-drop  wl-release
  net-was c@ if " net" net-was count $devalias then ;
: wl-scan ( -- )
  wl-up 0= if ." No WaveLAN card" cr exit then
  0 wl-seen# !
  c 1 do
    i wl-tune  get-msecs d# 400 +
    begin d# 50 wl-hear 0> if e wl-f c@ 80 = if wl-note then then
    dup get-msecs - 0< until drop
  loop pk-off
  wl-seen# @ if .wifis else ." No networks heard" cr then ;
: wifis ( -- )                         \ every network in earshot
  net-ih if ." Hang up first" cr exit then
  wl-opens @ if keep-drop then
  wl-held @  wl-release  wl-scan  if wl-hold drop then ;   \ and back again
: wifi ( "name" -- )                   \ the network through the air
  0 parse
  pk-here? 0= if 2drop ." No card slot" cr exit then
  net-ih if 2drop ." Hang up first" cr exit then  keep-drop
  dup if wl-net 20 wl-put else 2drop then
  wl-hold 0= if ." Not joined: " wl-net count type cr exit then
  net-was c@ 0= if " net" aliased? if net-was 7f wl-put else 2drop then then
  " net" " /pci/wavelan" $devalias
  ." Joined " wl-net count type cr   \ and the firmware tells the address
  keep-up 0= if ." It gave no address" cr then ;
: wifi-key ( "key" -- ) 0 parse wl-key d wl-put ;

\ (On one line: this firmware's  [if]  skips no further, in a file.)
pk-here? [if] fload pc-wavelan-node.fth [then]

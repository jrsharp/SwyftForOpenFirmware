\ Swyft for Open Firmware
\ The port layer: everything below the Cat's own Forth.  Replaces the
\ words that touched Cat hardware (keyboard matrix, timer interrupt,
\ video, disk, modem) and starts the editor.
\ Needs from the platform layer: fb-probe fb-color! con-key? con-key .
hex

\ Cells of the interrupt-shared system area that the editor uses like
\ ints.  They sit at their original offsets in the system area.
cat system.status hc auto + cint-at auto
cat system.status hc modifiers + cint-at modifiers
cat system.status hc shiftstate + cint-at shiftstate
cat system.status hc char + cint-at char
cat system.status hc char? + cint-at char?
cat system.status hc kstat + cint-at kstat
cat system.status hc kval + cint-at kval
cat system.status hc scancode + cint-at scancode
cat system.status hc #defmsg + cint-at #defmsg

: t-word ( -- ) cword cat& len ! cat& str ! ;
' t-word cprim word

\ ------------------------------------------------------------------ time
\ The Cat's 6 ms timer interrupt counted several tick counters in the
\ system area down to zero (about 51 ticks a second).  tick-poll does
\ the same from the firmware's millisecond clock whenever it is called.
variable last-ms
: sys+ ( offset -- addr ) cat system.status + ;
: wdown ( n addr -- ) dup w@ rot - 0 max swap w! ;
: tick-poll ( -- )
  get-msecs dup last-ms @ - d# 20 / dup 0= if 2drop exit then
  nip dup d# 20 * last-ms +!
  dup hc kticks sys+ wdown   dup hc bticks sys+ wdown
  dup hc mticks sys+ wdown   dup hc dticks sys+ wdown
  dup hc rticks sys+ wdown   hc ticks sys+ +! ;
: kticks@ tick-poll hc kticks sys+ w@ ;   : kticks! hc kticks sys+ w! ;
: bticks@ tick-poll hc bticks sys+ w@ ;   : bticks! hc bticks sys+ w! ;
: mticks@ tick-poll hc mticks sys+ w@ ;   : mticks! hc mticks sys+ w! ;
: dticks@ tick-poll hc dticks sys+ w@ ;   : dticks! hc dticks sys+ w! ;
: ticks@ tick-poll hc ticks sys+ @ ;      : ticks! hc ticks sys+ ! ;
: vticks@ 1 ;                             : vticks! drop ;
' kticks@ cprim kticks@   ' kticks! cprim kticks!
' bticks@ cprim bticks@   ' bticks! cprim bticks!
' mticks@ cprim mticks@   ' mticks! cprim mticks!
' dticks@ cprim dticks@   ' dticks! cprim dticks!
' ticks@ cprim ticks@     ' ticks! cprim ticks!
' vticks@ cprim vticks@   ' vticks! cprim vticks!
\ Waits and the bell are done here, not by the firmware's ms and its
\ console bell: those may need the firmware's timer interrupts, which
\ are not running when a machine boots straight into the editor.
: wait-ms ( n -- ) get-msecs + begin dup get-msecs - 0> 0= until drop ;
' wait-ms cprim ms

\ --------------------------------------------------------------- display
\ The Cat draws into a 672 x 344 one-bit-per-pixel bitmap (84 bytes a
\ line, 1 = paper, 0 = ink) at the bottom of its RAM.  That bitmap is
\ kept as it is; vflush copies the lines that changed to the firmware's
\ frame buffer, enlarged to fill as much of the panel as it can.
\ Across, the factor is scale/2 (1, 1.5, 2, 2.5 ...); at the half steps
\ an output pixel that straddles an ink and a paper pixel is grey.  Down,
\ it is a whole number, yscale, chosen to give back the Cat's shape: its
\ pixels were about 1.47 times as tall as wide (672 x 344 on a 4:3 tube).
d# 84 constant /row   d# 344 constant #rows
variable fb  variable fb-w  variable fb-h  variable fb-lb
variable scale                         \ across, in halves: 2 = 1x, 3 = 1.5x ...
variable yscale                        \ down, a whole number
variable org-x  variable org-y
variable xtab                          \ 256 entries of 4*scale pixels
variable shadow                        \ what is on the screen now
variable rowbuf
\ Three colours are all there are.  In an 8-bit frame buffer they are
\ three entries of its palette; in a deeper one (a PC's: 16, 24 or 32
\ bits, low byte first) each is the pixel itself.  How deep is told by
\ how many bytes a line has for each pixel across.
0 constant paper  1 constant ink  2 constant grey
variable fb-bpp                        \ bytes to a pixel
create pixels 3 cells allot            \ each colour, as the frame buffer has it
: rgb>px ( r g b -- px )
  fb-bpp @ 2 = if
    3 rshift  swap 2 rshift 5 lshift or  swap 3 rshift 0b lshift or exit then
  swap 8 lshift or  swap 10 lshift or ;
create indices 0fe c, 0ff c, 0fd c,    \ where they are in a palette
: colour! ( r g b colour -- )
  fb-bpp @ 1 = if
    dup indices + c@  tuck swap cells pixels + !  fb-color! exit then
  >r rgb>px r> cells pixels + ! ;
: colours ( -- )
  d# 255 d# 255 d# 240 paper colour!   0 0 0 ink colour!
  d# 128 d# 128 d# 120 grey colour! ;
: px! ( colour addr -- )
  swap cells pixels + @
  fb-bpp @ 0 do 2dup i 3 lshift rshift swap i + c! loop 2drop ;
: bitmap ( -- addr ) cat ramstart ;
: /cell ( -- n ) scale @ 4 * ;         \ pixels per source byte
: pick-scale ( -- )
  2 begin dup 1+ d# 336 * fb-w @ <= while 1+ repeat
  begin dup 2 > if dup d# 172 * fb-h @ > else false then while 1- repeat
  dup scale !
  d# 1465 * d# 1000 + d# 2000 /        \ the Cat's tall pixels, rounded
  fb-h @ d# 344 / min 1 max yscale ! ;
: paper? ( byte n -- f ) 80 swap rshift and 0<> ;
: out-px ( byte i -- colour )          \ from the source pixels it covers
  2dup 2* scale @ / paper? >r
  1+ 2* 1- scale @ / paper? r>
  2dup = if drop if paper else ink then else 2drop grey then ;
: /cellb ( -- n ) /cell fb-bpp @ * ;   \ and bytes
: make-xtab ( -- )
  100 /cellb * bigalloc xtab !
  100 0 do
    /cell 0 do
      j i out-px  j /cell * i + fb-bpp @ * xtab @ +  px!
    loop
  loop ;
: row-y ( y -- y' ) yscale @ * ;      \ first output line of source line y
\ What a line of the screen is copied from can be changed (a picture laid
\ over the text, say): row-src gives the 84 bytes to show for line y, and
\ vmap is called before each pass to get ready for it.
: plain-row ( y -- addr ) /row * bitmap + ;
: no-map ;
defer row-src   ' plain-row to row-src
defer vmap      ' no-map to vmap
variable notice?                       \ the screen has a message on it, not the text
: draw-row ( y -- )
  dup /row * shadow @ +                ( y src )
  /row 0 do
    dup i + c@ /cellb * xtab @ +  rowbuf @ i /cellb * +  /cellb move
  loop drop
  dup 1+ row-y swap row-y ?do
    rowbuf @  i org-y @ + fb-lb @ * org-x @ fb-bpp @ * + fb @ +  /row /cellb * move
  loop ;
: fb-clear ( -- )                      \ all of it ink: a line, and the rest from that
  fb-w @ 0 do ink  i fb-bpp @ * fb @ +  px! loop
  fb-h @ 1 ?do fb @  i fb-lb @ * fb @ +  fb-w @ fb-bpp @ * move loop ;
: vflush ( -- )                        \ show the lines that changed
  vmap
  #rows 0 do
    i row-src  i /row * shadow @ +
    2dup /row comp if /row move i draw-row else 2drop then
  loop ;
: vinit ( -- )
  fb-probe fb-lb ! fb-h ! fb-w ! fb !
  fb-lb @ fb-w @ / 1 max fb-bpp !  colours
  pick-scale make-xtab
  /row #rows * bigalloc shadow !  /row /cellb * bigalloc rowbuf !
  fb-w @ d# 336 scale @ * - 2/ org-x !
  fb-h @ d# 344 yscale @ * - 2/ org-y !
  fb-clear
  shadow @ /row #rows * 55 fill ;      \ force a full repaint

\ -------------------------------------------------------------- keyboard
\ The Cat's keyboard interrupt queued key-down and key-up events; the
\ word do-event turned one of them into kval / kstat / scancode.  Here
\ the events are synthesised from the firmware console's characters.
\ An event is  scancode<<16 | code , code as do-event produced it:
\ a character, or FF0n / FF8n for modifier key n going down / up
\ (1 shift, 4 USE FRONT, 6 left LEAP, 7 right LEAP).
\ A log for finding faults on real machines: the last 64 things that
\ happened (characters as they arrived, events as they were queued),
\ which firmware call was in progress, and how often the editor asked
\ for input.  keylog shows it, from the ok prompt.
create klog 40 cells allot   variable klog#
variable where   variable polls
variable start-stage                   \ how far start-up got: see  swyft
\ Stages 3 to 5 each invert a small block at the top left of the screen,
\ so a machine that stops there shows how far it got; 6 clears them.
: stage-mark ( n -- )
  fb @ 0= if drop exit then
  3 - 10 * fb @ +  4 0 do
    dup i fb-lb @ * +  10 bounds do i c@ invert i c! loop
  loop drop ;
: stage! ( n -- )
  dup start-stage !
  dup 3 6 within if stage-mark exit then
  6 = if 3 stage-mark 4 stage-mark 5 stage-mark then ;
: klog+ ( x -- ) klog klog# @ 3f and cells + !  1 klog# +! ;
: keylog ( -- )
  cr ." stage " start-stage @ . ." where " where @ . ." polls " polls @ .
  ." entries " klog# @ . cr
  klog# @ dup 40 - 0 max ?do klog i 3f and cells + @ . loop cr ;
\ Using less power while nothing is typed.  The platform layer says how
\ to rest the processor for a moment ( idle-rest ) and how to dim the
\ screen and bring it back ( screen-dim , screen-bright ); the screen is
\ dimmed after  dim-after  milliseconds with no key, and any key brings
\ it back.  The Cat turned its screen off after five minutes.
defer idle-rest      ' noop to idle-rest
defer screen-dim     ' noop to screen-dim
defer screen-bright  ' noop to screen-bright
variable key-ms   variable dimmed?
variable dim-after   d# 120000 dim-after !
: undim ( -- ) dimmed? @ if dimmed? off screen-bright then ;
: key-seen ( -- ) get-msecs 1 or key-ms !  undim ;
create evq 40 cells allot   variable ev-in  variable ev-out
: ev? ( -- f ) ev-in @ ev-out @ <> ;
: ev-push ( code scancode -- )
  key-seen
  10 lshift or  dup e0000000 or klog+  ev-in @ 3f and cells evq + !  1 ev-in +! ;
: ev-pop ( -- event ) ev-out @ 3f and cells evq + @  1 ev-out +! ;
: do-event ( -- )
  ev? 0= if exit then
  ev-pop dup 10 rshift cat& scancode !  ffff and
  dup ff00 and ff00 = if
    1 over 0f and lshift
    over 80 and if invert cat shiftstate and else cat shiftstate or then
    cat& shiftstate !
  then
  cat shiftstate 10 lshift or cat& kval !  cat& kstat on ;

\ scancodes come from the Cat's own USA keyboard table
: usa-keys ( -- addr ) cat <kcodes> ;
: find-key ( code -- scancode shifted? )
  40 0 do dup usa-keys i 2* + w@ = if drop i false unloop exit then loop
  40 0 do dup usa-keys 80 + i 2* + w@ = if drop i true unloop exit then loop
  drop 0 false ;
variable uf-down                       \ USE FRONT is down (as far as we sent)
: mod-down ( n -- ) dup 4 = if -1 uf-down ! then  ff00 or dup find-key drop ev-push ;
: mod-up ( n -- )
  dup 4 = if 0 uf-down ! then  dup ff00 or find-key drop swap ff80 or swap ev-push ;
: send-code ( code -- )
  dup find-key if 1 mod-down ev-push 1 mod-up else ev-push then ;

\ Console keys.  A terminal cannot hold a key down, so LEAP is sticky:
\   ctrl-F / ctrl-B   LEAP forward / backward: type the pattern, then
\                     ESC (or ctrl-G) lets go of the LEAP key.
\                     The same key again while leaping is LEAP AGAIN;
\                     the other one presses both LEAP keys (select).
\   ctrl-N / ctrl-P   tap LEAP: creep one character forward / backward
\   cursor keys       left and right creep; up and down move a line
\   ctrl-U x          USE FRONT + x (a command)
\   ctrl-O            hold USE FRONT down; ctrl-O again lets go
\   backspace         ERASE          ctrl-Z   UNDO
\   ctrl-L            PAGE           ctrl-K   DOCUMENT (shift-PAGE)
\   ctrl-C            leave the editor for the ok prompt
variable leaping                       \ 0, or 6 / 7: which LEAP key is down
variable both                          \ both LEAP keys are down
variable uf-next                       \ next key is a USE FRONT command
variable uf-held                       \ USE FRONT is being held (ctrl-O)
variable quit?
: leap-up ( -- )
  leaping @ if
    both @ if 6 mod-up 7 mod-up else leaping @ mod-up then
    0 leaping !  0 both !
  then ;
: leap-key ( n -- )
  leaping @ 0= if dup leaping ! mod-down exit then
  dup leaping @ = if drop 4 mod-down 4 mod-up exit then
  both @ 0= if mod-down -1 both ! else drop then ;
: tap ( n -- ) leap-up dup mod-down mod-up ;
\ Three of the Cat's commands were on keys this keyboard does not have.
\ With USE FRONT they are given keys the Cat left unused:
\   [   LEFT MARGIN      (the Cat's plus/minus key)
\   `   SETUP            (its 1/2 key)
\   \   DOCUMENT LOCK    (its lock key)
: uf-key? ( c -- scancode true | c false )
  uf-down @ 0= if false exit then
  dup 5b = if drop 38 true exit then
  dup 60 = if drop 2b true exit then
  dup 5c = if drop 3c true exit then
  false ;
: plain-char ( c -- )                   \ keys that are the same in every state
  uf-key? if 0 swap ev-push exit then
  dup 08 = over 7f = or if drop 0e0 then
  dup 1a = if drop 0e1 then
  dup 0a = if drop 0d then
  send-code ;
\ Cursor keys.  Left and right creep, as a tap on a LEAP key does.  The
\ Cat had no up and down; they are done here as two extra commands (on
\ command slots no key reaches) that move to the same column of the
\ line above or below.  They arrive as ESC [ A..D, as 9B A..D, or as
\ the Macintosh codes 1C..1F, depending on the console.
variable esc-state  variable esc-time  \ 1: ESC seen   2: in a sequence
: cmd-event ( scancode -- ) 4 mod-down 0 swap ev-push 4 mod-up ;
: arrow ( c -- )
  dup ascii A = if drop 12 cmd-event exit then
  dup ascii B = if drop 18 cmd-event exit then
  dup ascii C = if drop 7 tap exit then
  ascii D = if 6 tap then ;
: console-char ( c -- )
  esc-state @ 2 = if
    dup ascii @ < if drop exit then    \ parameters of a longer sequence
    0 esc-state ! arrow exit then
  esc-state @ 1 = if
    dup ascii [ = over ascii O = or if drop 2 esc-state ! exit then
    0 esc-state ! leap-up              \ it was ESC by itself
  then
  dup 9b = if drop 2 esc-state ! exit then
  dup 1b = if drop 1 esc-state !  get-msecs esc-time ! exit then
  dup 1c = if drop 6 tap exit then
  dup 1d = if drop 7 tap exit then
  dup 1e = if drop 12 cmd-event exit then
  dup 1f = if drop 18 cmd-event exit then
  uf-next @ if 0 uf-next !  4 mod-down plain-char 4 mod-up exit then
  dup 03 = if drop -1 quit? ! exit then
  dup 06 = if drop 7 leap-key exit then
  dup 02 = if drop 6 leap-key exit then
  dup 07 = if drop leap-up exit then
  dup 0e = if drop 7 tap exit then
  dup 10 = if drop 6 tap exit then
  dup 15 = if drop -1 uf-next ! exit then
  dup 0f = if drop uf-held @ if 4 mod-up 0 else 4 mod-down -1 then uf-held ! exit then
  plain-char ;
\ A character from the keyboard goes to  typed : the editor, unless
\ something else has the keyboard for a while (vt.fth).
defer typed ( c -- )   ' console-char to typed
defer key-poll                         \ turn pending input into events
: ev-room? ( -- f ) ev-in @ ev-out @ - 30 < ;
: console-poll ( -- )
  begin ev-room? if 1 where ! con-key? 0 where ! else false then while
    2 where ! con-key 0 where !  dup klog+ typed
  repeat
  esc-state @ 1 = if get-msecs esc-time @ - d# 40 > if
    0 esc-state ! leap-up then then ;
' console-poll to key-poll
: t-?ev ( -- f )
  ev? if true exit then
  1 polls +!
  tick-poll  4 where ! vflush 0 where !  key-poll
  quit? @ if 0 quit? ! d# -99 throw then
  ev? ;
: t-?auto ( -- f ) false ;
: clear-shifts ( -- ) cat& shiftstate off ;
' t-?ev cprim ?ev          ' do-event cprim do-event
' t-?auto cprim ?auto      ' clear-shifts cprim clear-shifts

\ ----------------------------------------------------- odds and ends
variable pr-cont   variable ga2-opr
: ga3pr.cont@ pr-cont @ ;   : ga3pr.cont! pr-cont ! ;
: ga2opr@ ga2-opr @ ;       : ga2opr! ga2-opr ! ;
' ga3pr.cont@ cprim ga3pr.cont@   ' ga3pr.cont! cprim ga3pr.cont!
' ga2opr@ cprim ga2opr@           ' ga2opr! cprim ga2opr!
: flash ( -- ) bitmap /row #rows * bounds do i @ invert i ! 4 +loop ;
: beep ( -- ) flash vflush d# 60 wait-ms flash vflush ;   \ a silent bell
' beep cprim beep   ' beep cprim boop
' noop cprim von    ' noop cprim voff   ' noop cprim reset-vticks
' noop cprim screen-save   ' noop cprim checkbattery
: wheel@ ( -- 0 ) 0 ;   ' wheel@ cprim wheel@   \ the Cat's Forth stays off
: rdepth ( -- 0 ) 0 ;   ' rdepth cprim rdepth
\ the ruler's lights show words, as on a Cat with a US keyboard, not the
\ signs other keyboards had
: symbols? ( -- false ) false ;   ' symbols? cprim symbols?
' noop cprim ion    ' noop cprim ioff   ' noop cprim don   ' noop cprim doff
' noop cprim phonetest   ' noop cprim resetphonelight
' noop cprim ?stackerr   ' noop cprim <quit>
' false cprim recch?     ' false cprim checkspell@
' drop cprim rp!
' emit cprim emit
: findcalc ( start limit -- 0 ) 2drop 0 ;
' findcalc cprim findcalc
\ the text area is a fixed block: there is no Forth dictionary to
\ trade space with
: needtext ( n -- true | n' false )
  cat bou cat gap - 5 - 2dup <= if 2drop true else nip 0 max false then ;
' needtext cprim needtext
: t-abort ( -- ) -1 throw ;
' t-abort cprim abort
: editor-abort" ( flag addr len -- ) rot if cat error -1 throw then 2drop ;

\ command table: USE FRONT + scancode (+40 when shifted) -> token
: cmd! ( token n -- ) 0 max 7f min 2* cat cmds + w! ;
' cmd! cprim cmd!

\ messages (the originals are in C0 and will come later)
variable msg-a  variable msg-l
: msg-emit ( -- ) msg-a @ lit,  msg-l @ lit, ;
: msg: ( "name" "text" -- )
  parse-word cdefine >r  0a parse keep-string msg-l ! msg-a !
  ['] msg-emit build-with  r> bind ;
msg: noroom The text is full
msg: lexerr Not found
msg: lockedtext This text is locked
msg: syserror System error
msg: nocopy No room to copy
msg: nolearnroom No room for learning
msg: nosort Can't sort
msg: notsorted Sort not completed
msg: notcalculated This could not be calculated
msg: longname That name is too long
msg: notokens There are too many calculations
msg: needsglobal Turn LOCAL LEAP off and try again
msg: reservedname That name is the name of a function
msg: usedname That name is already in use
msg: badname That name has a character a name cannot have
msg: extradigits That number has too many digits
msg: recursing That calculation is too involved
msg: syntaxerr That cannot be calculated as it is written
msg: toomanyrefs Too many calculations use that one
msg: defmsg Swyft for Open Firmware

\ The "gas gauge" on the ruler showed free memory, which on the Cat was
\ shared between text and Forth dictionary.  Here it is just the text.
: mem-gauge ( -- n )
  cat beot cat gap -  dup 0< if drop cat gaugesize exit then
  8 rshift ffff and cat gaugesize *
  cat endtext cat text - 8 rshift ffff and
  dup 0= if 2drop cat gaugesize exit then
  /  cat gaugesize swap -  dup 0< if drop cat gaugesize then ;
\ On the Cat that was also the room left on a disk, which held a copy of
\ the memory; it still is, when the text is saved to a floppy.
\ On a machine with a battery it can be a fuel gauge instead: E is flat,
\ F is full.  Which it is, is the owner's choice ( fuel? ), asked for
\ with the keys and kept with them.  The platform layer says how to ask
\ the battery ( battery? ); asking can be slow, so the answer is kept
\ for ten seconds.
variable fuel?                         \ the gauge shows the battery
defer battery? ( -- charge full true | false )
: no-battery ( -- false ) false ;   ' no-battery to battery?
variable no-batt?                      \ asked, and there was none
variable batt-asked?   variable batt-ms   variable batt-n
: ask-battery ( -- )
  get-msecs batt-ms !  batt-asked? on
  ['] battery? catch if no-batt? on exit then
  0= if no-batt? on exit then
  dup 0> 0= if 2drop 0 batt-n ! exit then
  swap 0 max over min  cat gaugesize *  swap /  batt-n ! ;
: gauge ( -- n )
  fuel? @ 0=  no-batt? @ or if mem-gauge exit then
  batt-asked? @ 0=  get-msecs batt-ms @ - d# 10000 u< 0=  or
  if ask-battery then
  no-batt? @ if mem-gauge else batt-n @ then ;
: newgauge? ( -- f )
  gauge dup cat oldgauge = if drop false else cat& oldgauge ! true then ;
' newgauge? cprim newgauge?
\ The Cat looked at the gauge after every key, which is often enough for
\ memory.  A battery runs down while nothing is typed, so a fuel gauge
\ is also looked at whenever no key is waiting:  ?voff  is in the Cat's
\ list of things to do then.  Its own work was to turn the screen off
\ after a while; here the screen is dimmed, and the processor rested
\ until the next tick of the clock or the next key.
: idle-gauge ( -- )
  fuel? @ 0= if exit then
  gauge cat oldgauge <> if cat checkgauge cat rule then ;
defer phone-poll   ' noop to phone-poll   \ see "the phone", below
\ wire-idle: with a network card started and no call up, nothing reads the
\ card, and it fills with the network's passing traffic and stops hearing
defer wire-idle    ' noop to wire-idle
: idle ( -- )
  idle-gauge
  key-ms @ 0= if key-seen then
  dimmed? @ 0= if
    get-msecs key-ms @ - dim-after @ u< 0= if dimmed? on screen-dim then
  then
  phone-poll  wire-idle  idle-rest ;
' idle cprim ?voff

\ ------------------------------------------------------------------ disk
\ The Cat's floppy: 2 sides x 80 tracks x 10 sectors x 512 bytes, 819200
\ bytes.  A Cat disk is the Cat's RAM written out from track 3 on, plus
\ an "id block" of pointers in sectors 0 and 1.  This port keeps the
\ Cat's memory map, so its saves use that same layout, and the Cat's own
\ text-only reader ( getforward ) loads them -- and should load the text
\ of a genuine Cat disk image as well.
\
\ The disk image lives in memory.  It is read from a raw device if one
\ was named with  set-disk  (and written back there on a save), else
\ from the file floppy.bin next to the source files, which the firmware
\ can read but not write: a write-protected disk.  That is the start-up
\ disk, with the boot menu on it (tools/mkfloppy.sh makes it).
\ Needs from the platform layer: disk-mem ( -- addr ), plat-leave ,
\ file? ( path len -- f ) .
\
\ Or the disk is a real one: a device that reads and writes 512-byte
\ sectors ( a USB floppy drive, apple-ufi.fth ).  Then the image in
\ memory only holds the tracks that have been read since the disk was
\ last looked for, and every write goes straight to the disk, a track
\ at a time as on the Cat.  The Cat's 800 sectors a side are simply the
\ first 1600 sectors of the disk: such a disk is not one a Cat could
\ read, nor can a Cat's own disks be read in such a drive.  With no disk
\ in the drive, floppy.bin takes its place.
d# 819200 constant /disk   1400 constant /track   d# 409600 constant /side
variable disk-in?   variable disk-rw?   variable file-read?
create disk-dev 80 allot   0 disk-dev c!
: set-disk ( addr len -- ) 7f min dup disk-dev c!  disk-dev 1+ swap move ;
variable blk-dev?                      \ there is a sector device,
variable blk-in?                       \ and the disk is the one in it
: no-blk ( addr lba n -- false ) drop 2drop false ;
defer blk-ready ( -- f )               \ is there a disk in it?
defer blk-read ( addr lba n -- ok? )   \ n sectors from sector lba
defer blk-write ( addr lba n -- ok? )
' false to blk-ready   ' no-blk to blk-read   ' no-blk to blk-write
\ What went wrong, in words for EXPLAIN: a drive that knows says it ( why! ),
\ and what has only a general idea of it is said otherwise ( or-why ).
variable why-a   variable why-n
: why! ( addr len -- ) why-n ! why-a ! ;
: no-why ( -- ) 0 why-n ! ;
: or-why ( addr len -- addr' len' ) why-n @ if 2drop why-a @ why-n @ then ;
create trk-ok 0a0 allot                \ which tracks are in memory
: forget-tracks ( -- ) trk-ok 0a0 erase ;
0 value dsk-ih
: raw-io ( write? -- ok? )             \ the whole image in one go
  >r disk-dev count open-dev dup to dsk-ih 0= if r> drop false exit then
  0 0 " seek" dsk-ih $call-method drop
  disk-mem /disk r> if " write" else " read" then dsk-ih $call-method
  dsk-ih close-dev  /disk = ;
create dp-buf 140 allot
: src-path ( name len -- addr len )
  srcdev dp-buf swap move  tuck dp-buf srcdev nip + swap move
  dp-buf swap srcdev nip + ;
: blk-out ( -- )                       \ the sector device's disk is gone
  blk-in? off  disk-in? off  disk-rw? off  file-read? off ;
: image-in ( -- )                      \ floppy.bin, if it is there
  file-read? @ if exit then  -1 file-read? !
  " floppy.bin" src-path 2dup file? if
    read-file /disk min disk-mem swap move  -1 disk-in? !
  else 2drop then ;
: disk-insert ( -- )                   \ look for a disk and read it
  no-why
  blk-dev? @ if
    blk-ready if
      forget-tracks  blk-in? on  disk-in? on  disk-rw? on  exit then
    blk-in? @ if blk-out then          \ it has been taken out
  then
  disk-dev c@ if
    false raw-io dup disk-in? ! disk-rw? ! exit then
  image-in ;
: ramdisk ( -- )                       \ a blank, writable disk in memory
  disk-mem /disk erase  -1 disk-in? !  -1 disk-rw? !  -1 file-read? ! ;
: disk-flush ( -- ok? ) disk-dev c@ if true raw-io else true then ;
: sector-addr ( sector# -- addr ) 200 * cat side# /side * + disk-mem + ;
: lba ( sector# -- lba ) cat side# d# 800 * + ;
: need-track ( sector# -- ok? )        \ have its track in memory
  blk-in? @ 0= if drop true exit then
  dup lba 0a / trk-ok + c@ if drop true exit then
  0a / 0a *  dup sector-addr over lba 0a blk-read
  dup if 1 rot lba 0a / trk-ok + c! else nip then ;
: put-sectors ( sector# n -- ok? )     \ from memory to the disk
  blk-in? @ 0= if 2drop true exit then
  >r dup sector-addr swap lba r> blk-write ;
: t-rsector ( addr sector# -- err )
  disk-in? @ 0= if 2drop -1 exit then
  dup need-track 0= if 2drop -1 exit then  sector-addr swap 200 move 0 ;
: t-wsector ( addr sector# -- err )
  disk-in? @ 0= if 2drop -1 exit then
  tuck sector-addr 200 move  1 put-sectors 0= 1 and ;
: t-rtrk ( addr track -- err )
  disk-in? @ 0= if 2drop -1 exit then
  0a * dup need-track 0= if 2drop -1 exit then
  sector-addr swap /track move 0 ;
: t-wtrk ( addr track -- err )
  disk-in? @ 0= if 2drop -1 exit then
  0a * tuck sector-addr /track move
  dup 0a put-sectors 0= if drop 1 exit then
  blk-in? @ if 1 swap lba 0a / trk-ok + c! else drop then 0 ;
: t-seek ( track -- err ) drop 0 ;
: t-?diskerror ( err -- )
  if " The disk could not be read" or-why cat error -1 throw then ;
' t-rsector cprim rsector   ' t-wsector cprim wsector
' t-rtrk cprim rtrk         ' t-wtrk cprim wtrk
' t-seek cprim seek         ' k0 cprim recal   ' k0 cprim parksafe
' t-?diskerror cprim ?diskerror

\ Pointers in the id block are Cat addresses (RAM at 400000); ours are
\ wherever the firmware put the RAM image.
create ptr-offs
  84 , 88 , 8c , c4 , c8 , cc , d0 , d4 , d8 , e4 , e8 , ec , f0 ,
  180 , 188 , 190 , 198 , 1a0 , 1a8 , 1b0 , 1b8 , 1c0 , 1c8 , 0 ,
: rebase ( block delta -- )
  swap >r ptr-offs
  begin dup @ ?dup while
    r@ + dup @ if 2 pick swap +! else drop then  4 +
  repeat 2drop r> drop ;
: cat-delta ( -- n ) cat ramstart 400000 - ;
: s/r ( -- addr ) hc .s/r ;
\ A disk is one of three things, as it was to the Cat: ours (it has an
\ id block), blank, or something else's, which is never written to
\ until it has been erased ( see  t-Bdisk ).  The Cat called a disk blank
\ when its id sectors could not be read; a disk that has passed through
\ another computer can always be read, so here a disk is also blank
\ when its first track is one byte repeated: zeros, a format's fill
\ byte, or the 55s that erasing writes, as the Cat's did.  So a real disk
\ whose id sectors cannot be read is not blank here: it may be one of
\ ours with a bad moment, and saving on it would lose what it holds.
variable foreign?                      \ the disk is neither ours nor blank
: track0-blank? ( -- f ) 0 sector-addr dup 1+ /track 1- comp 0= ;
: t-idblock ( -- err )     \ 0 ok, -1 no disk, 1 not a Cat disk, -2 unreadable
  disk-in? @ 0= if -1 exit then  0 foreign? !
  s/r 1 t-rsector if blk-in? @ dup foreign? ! if -2 else 1 then exit then
  s/r 66 + w@ dup 3325 <> swap 3326 <> and if
    track0-blank? 0= foreign? !  1 exit then
  s/r cat-delta rebase  0 ;
' t-idblock cprim idblock
: ptr! ( x offset -- ) s/r + ! ;
create idtmp 200 allot
\ The text is saved with the free space between its two halves squeezed
\ out (in whole 400h units, as the Cat did).  The squeezing is done on a
\ copy, so the text in memory does not move.
variable stage  variable shift
: first-trk ( -- n ) cat text cat ramstart - /track / ;
: trk0 ( -- addr ) first-trk /track * cat ramstart + ;
: staged ( addr -- addr' ) trk0 - stage @ + ;
: squeeze ( -- )
  stage @ 0= if 62000 bigalloc stage ! then
  cat bou cat gap - 4 - -400 and 0 max shift !
  trk0 stage @ cat endtext trk0 - move
  cat bou staged  dup shift @ -  cat endtext cat bou -  safe-move ;
\ Which disk the text belongs to, so that a changed text is never written
\ over another one's: every save gives the disk a new number, where the Cat
\ kept its own (100 in the id block), and a disk is known by its id block.
\ One written by an older swyftdisk has no number, so there the first track
\ of its text counts as well.  A save that failed part way may have left
\ either block on the disk ( try-id ), and may be tried again.
variable disk-id   variable try-id
: no-id ( -- ) 0 disk-id !  0 try-id ! ;
: sum ( addr len -- n ) 0 -rot bounds ?do 1f * i @ + 4 +loop ;
: id-now ( -- n )                      \ of the disk in the drive, never 0
  1 sector-addr dup 200 sum  swap 100 + @ 0= if
    1e need-track drop  1e sector-addr /track sum + then  1 or ;
: same-disk? ( -- f ) id-now dup disk-id @ =  swap try-id @ = or ;
variable wr-bad
: ?wr ( err -- ) wr-bad @ or wr-bad ! ;
: t-save ( -- ok? )                    \ write the text as a Cat disk
  disk-rw? @ 0= if false exit then  0 wr-bad !  no-why
  cat& side# off
  s/r 200 erase
  " SWOF" drop @ 80 ptr!  cat top 84 ptr!  cat endtext 8c ptr!
  cat bot 0c4 ptr!  cat eot 0c8 ptr!  cat gap 0cc ptr!  cat bou 0d0 ptr!
  cat beot 0d4 ptr!  cat bos 0d8 ptr!  cat bou 0e4 ptr!  cat text 0e8 ptr!
  cat endtext 0ec ptr!  cat text 0f0 ptr!
  squeeze                              \ as the Cat's packtext did
  cat bou shift @ - 0e4 ptr!  cat endtext shift @ - 8c ptr!
  3326 s/r 66 + w!
  disk-id @ 1f * get-msecs +  cat endtext +  1 or  100 ptr!
  cat endtext shift @ - cat ramstart - 13ff + /track / s/r 68 + w!
  s/r idtmp 200 move  idtmp cat-delta negate rebase
  idtmp 0 t-wsector ?wr  idtmp 1 t-wsector ?wr
  id-now try-id !
  cat endtext shift @ - 1- cat ramstart - /track / 1+  first-trk do
    i first-trk - /track * stage @ +  i 3 +  t-wtrk ?wr
    wr-bad @ if leave then
  loop
  disk-flush  wr-bad @ 0= and  dup if id-now disk-id ! then ;
: empty? ( -- f ) cat eot cat prevchar cat prevchar cat bot = ;
: restore-disk ( -- )
  empty? 0= if cat initedde then  no-id  cat getforward  id-now disk-id !
  cat& dirtytext? off ;
: not-written ( -- )                   \ say why a disk was not written
  disk-rw? @ 0= if
    blk-dev? @ if " There is no disk in the drive"
    else " There is no floppy drive, and the start-up disk cannot be written" then
  else " This disk cannot be written" then  or-why cat error ;
: do-save ( -- ) t-save if cat& dirtytext? off else not-written then ;
\ Longer messages, for EXPLAIN and for the screen that asks before a
\ disk is erased: lines with a return after each.
create mtext 400 allot   variable mtext#   variable m0
: m[ ( -- ) mtext mtext# @ + m0 ! ;
: m, ( addr len -- )
  tuck mtext mtext# @ + swap move  mtext# +!
  0d mtext mtext# @ + c!  1 mtext# +! ;
: ]m ( -- addr len ) m0 @  mtext mtext# @ + over - ;
m[ " UNRECOGNIZED DISK" m,  " " m,
" The disk in the drive is not one of this editor's, and it is not" m,
" blank.  Use another disk, or erase this one: hold USE FRONT and" m,
" SHIFT, press DISK ( L ), and then press ERASE." m,
]m constant /foreign-msg constant foreign-msg
m[ " A DIFFERENT DISK" m,  " " m,
" The disk in the drive holds another text, and the text here has" m,
" changes that are not saved, so nothing was read or written." m,  " " m,
" To save this text, put in its own disk or a blank one." m,
" To read the disk instead, erase all of this text first." m,
]m constant /other-msg constant other-msg
m[ " ERASE THE DISK?" m,  " " m,
" The disk in the drive is not blank.  To erase it, keep holding" m,
" USE FRONT and press ERASE.  Everything on the disk is lost." m,  " " m,
" To leave the disk as it is, let go of USE FRONT." m,
]m constant /erase-msg constant erase-msg
: redraw ( -- )
  notice? off
  cat lastseen 1+ cat firstseen do i cat update! loop
  cat refresh cat resetcursor ;
: erase-ask ( -- erase? )              \ as the Cat's verify&erase
  notice? on  cat cls  erase-msg /erase-msg over + swap
  32 0 do cat <explain> i cat disp 2 +loop 2drop
  begin
    cat waitkey  cat ?ctl 0= if false exit then
    cat <key> cat stripshifts cat erase =
  until true ;
\ Erasing makes a disk blank.  The Cat wrote 55s over every track; here
\ only the first track of a real disk is written, which is what makes
\ it blank (the rest would take minutes).
: t-killdisk ( -- ok? )
  disk-rw? @ 0= if false exit then  cat& side# off  no-why
  disk-mem /disk 55 fill  forget-tracks
  0 0a put-sectors  disk-flush and ;
\ USE FRONT-DISK, as on the Cat: a changed text is saved, an unchanged
\ or empty one is replaced by what is on the disk.  A disk that is not
\ ours is only written to if it is blank, and a changed text is only
\ written over the disk it came from.  (Faced with another, the Cat
\ showed what was on it; here EXPLAIN says what to do.)
: no-disk ( -- ) " There is no disk" or-why cat error ;
: unreadable ( -- ) " This disk could not be read, so it is left alone" or-why cat error ;
: to-blank ( -- )
  empty? if " The disk is blank" cat error else do-save then ;
: t-Disk ( -- )
  disk-insert
  t-idblock dup -1 = if drop no-disk exit then
  dup -2 = if drop unreadable exit then
  if foreign? @ if foreign-msg /foreign-msg cat error else to-blank then
     exit then
  empty? if restore-disk exit then
  cat dirtytext? 0= if restore-disk exit then
  same-disk? if do-save else other-msg /other-msg cat error then ;
' t-Disk cprim Disk
\ USE FRONT-SHIFT-DISK.  On the Cat it recorded a backup on a blank
\ disk and offered to erase any other; there are no backups here, so
\ on a blank disk it saves, and on any other it offers to erase.
: t-Bdisk ( -- )
  disk-insert
  t-idblock dup -1 = if drop no-disk exit then
  if foreign? @ 0= if to-blank exit then then
  erase-ask if t-killdisk else true then  redraw
  0= if not-written then ;
' t-Bdisk cprim Bdisk
' noop cprim fixcalcs              \ calculations read from a disk: not yet
: cursor-home ( -- )                   \ put the cursor on the first character
  cat bot cat nextchar cat nextchar cat& eos !  cat movegap
  cat gap cat prevchar cat& bos ! ;
\ Plain text files end their lines with LF, CR or CR LF, depending on
\ what wrote them; the Cat wants a single return.
variable prev-c
: >returns ( addr len -- addr len' )
  0 prev-c !
  over dup 2swap bounds ?do            ( addr to )
    i c@ dup 0a = if
      drop prev-c @ 0d = if else 0d over c! 1+ then   \ LF after CR adds nothing
      0a prev-c !
    else dup prev-c !  over c! 1+ then
  loop over - ;
: insert-file ( name len -- )           \ insert a plain text file at the cursor
  src-path read-file >returns cat insertblock ;
: import-text ( "name" -- ) parse-word insert-file ;

\ ------------------------------------------------------- execute (ANSWER)
\ USE FRONT-ANSWER hands text to the firmware to evaluate, as the Cat
\ handed it to tForth: the highlighted text if there is any, else (a
\ shortcut the Cat did not have) the line the cursor is on.  Only what
\ follows the last tab is used, so a line can be "label <tab> command".
\ The text is flattened to one line for the firmware: a return becomes a
\ space, a  \  comment is left out up to the end of its line, and the
\ Cat's own format codes are dropped.  On a line that is not highlighted
\ a tab starts again (so a line can be "label <tab> command"); in a
\ highlighted text it is just a space.
4000 constant /xbuf
/xbuf bigalloc constant xbuf   variable xlen
variable tab-resets   variable in-comment
: xc+ ( c -- ) xlen @ /xbuf 1- < if xbuf xlen @ + c!  1 xlen +! else drop then ;
: blank? ( c -- f ) dup 20 = over 0d = or swap 9 = or ;
: comment? ( addr end -- f )           \ a  \  with blanks on both sides
  over c@ 5c <> if 2drop false exit then
  xlen @ if xbuf xlen @ + 1- c@ 20 <> if 2drop false exit then then
  swap 1+ tuck = if drop true else c@ blank? then ;
: x+ ( addr end -- )
  dup rot ?do                          ( end )
    i c@ 0d = if 0 in-comment !  20 xc+ else
    in-comment @ 0= if
      i over comment? if -1 in-comment ! else
      i c@ 9 = if tab-resets @ if 0 xlen ! else 20 xc+ then else
      i c@ dup 20 0c0 within if xc+ else drop then
      then then
    then then
  loop drop ;
: line-start ( -- addr )
  cat text cat gap cat lastbreak ?dup if cat brk+ else cat bot then ;
: line-end ( -- addr )
  cat beot cat endtext cat firstbreak ?dup 0= if cat eot then ;
: selection>xbuf ( -- )
  0 xlen !  0 in-comment !
  cat ?extended if 0 tab-resets !  cat bos cat gap x+
  else -1 tab-resets !  line-start cat gap x+  cat beot line-end x+ then ;
: boot? ( -- f ) xlen @ 4 < if false else xbuf " boot" comp 0= then ;
\ insert NAME : change disks.  NAME is a disk image, a file next to the
\ source files; its text replaces the one on the screen, as when a disk
\ was put into a Cat that had nothing to save.  Typed into the text and
\ sent with ANSWER, so the swap itself waits until the firmware is done.
variable swap?
: insert ( "name" -- )
  parse-word dup 0= if 2drop ." insert needs the name of a disk image" exit then
  src-path 2dup file? 0= if type ."  is not there" exit then
  disk-mem /disk erase
  read-file /disk min disk-mem swap move
  blk-out  -1 disk-in? !  -1 file-read? !  0 disk-dev c!
  t-idblock if ." That is not a Cat disk" exit then
  -1 swap? ! ;
\ What the firmware prints while it carries out the text is collected
\ and then inserted into the document, as the Cat did with tForth's
\ responses: straight after highlighted text, or on a new line under
\ the line the cursor was on.  cap-on and cap-off
\ are set by the platform (out-openbios.fth, apple-out.fth); obuf has
\ one spare byte in front.
4000 constant /obuf
/obuf 10 + bigalloc 8 + constant obuf   variable olen
: o+ ( addr len -- )
  /obuf olen @ - min 0 max >r  obuf olen @ + r@ move  r> olen +! ;
: oc+ ( c -- ) /obuf olen @ > if obuf olen @ + c!  1 olen +! else drop then ;
defer cap-on   ' noop to cap-on
defer cap-off  ' noop to cap-off
\ Where cap-on gives the keyboard to the firmware as well (a PC), a
\ program that is the editor's own (the terminal) asks for it back while
\ it runs: own-keys , and lend-keys to leave things as they were.
defer own-keys   ' noop to own-keys
defer lend-keys  ' noop to lend-keys
\ And where cap-on is only to keep what is printed off the screen (placing
\ a call), the keyboard stays the editor's:  keys-stay  is on.
variable keys-stay
: tidy-out ( -- addr len )             \ printable text and returns only
  0 obuf olen @ bounds ?do             ( n )
    i c@ dup 0d = over 9 = or over 20 7f within or
    if over obuf + c! 1+ else drop then
  loop
  begin dup if dup 1- obuf + c@ 21 < else false then while 1- repeat
  obuf swap
  begin dup if over c@ 21 < else false then while 1 /str repeat ;
: insert-out ( -- )
  tidy-out dup 0= if 2drop exit then
  cat ?extended if 20 else line-end cat nextchar cat tapmove 0d then
  >r swap 1- tuck r> swap c! 1+       \ a space or a return goes first
  cat insertblock  cat gap cat prevchar cat& bos !
  cat redisplay cat refresh cat widecursor ;
variable xdepth
\ A machine can be locked: then the firmware is not handed anything, and
\ the editor is not left, until  unlock  turns  unlocked  on, once each
\ start.  (It may be FCode, which cannot hand anything back on the stack.)
variable unlocked
: let-in ( -- ) unlocked on ;
defer unlock   ' let-in to unlock
\ unlock runs as the firmware does when ANSWER hands it something: the
\ console is made ready for it ( cap-on ), and put back after ( cap-off ),
\ whatever it threw.  It drew on the screen in its own colours, so the
\ editor's three are set again and the screen is forced to redraw.
: may? ( -- f )
  unlocked @ if true exit then
  cap-on  ['] unlock catch drop  cap-off
  colours
  shadow @ /row #rows * 55 fill
  unlocked @ ;
: t-exec ( -- )
  selection>xbuf  xlen @ 0= if exit then
  may? 0= if exit then
  0 olen !
  boot? if plat-leave else cap-on then
  depth xdepth !  base @ >r
  xbuf xlen @ ['] evaluate catch
  r> base !  cap-off  >r
  begin depth xdepth @ > while drop repeat
  shadow @ /row #rows * 55 fill        \ the console may have drawn on us
  insert-out
  swap? @ if 0 swap? !  r> drop  restore-disk exit then
  r> ?dup if
    d# -99 = if " The program was stopped" else " The firmware did not understand that" then
    cat error then ;
' t-exec cprim Ans   ' t-exec cprim Forth

\ ------------------------------------------------------------ the phone
\ The Cat's modem, as far as it has come: a line that carries bytes, to
\ whatever is at the other end.  The platform layer provides the line:
\ line-open ( addr len -- msg len ) is given the text PHONE was pressed on
\ and answers with what went wrong, or nothing; line-read ( addr len -- n )
\ gives what has arrived (0 for nothing, -1 when the call is over);
\ line-write ( addr len -- ) sends; line-close ( -- ) hangs up.  What
\ arrives is put into the text at the cursor, as the Cat did, whenever
\ no key is waiting: printable
\ characters and line ends only, with terminal escape sequences left
\ out, for there is no terminal here.  SEND sends the highlighted text,
\ or the line the cursor is on, and a return.
\ and under the line, for a network: the platform's Ethernet card
variable nodes#                        \ see net-fw.fth
: no-wire ( -- false ) false ;
defer wire-open ( -- ok? )            \ start the card; fill in my-mac
defer frame-in ( addr len -- n )      \ one frame, or less than 1
defer frame-out ( addr len -- )
' no-wire to wire-open   ' 2drop to frame-out
create my-mac 6 allot
: no-line ( addr len -- 0 ) 2drop 0 ;
: dead-line ( addr len -- msg len ) 2drop " There is no line" ;
defer line-open    ' dead-line to line-open
defer line-close   ' noop to line-close
defer line-read    ' no-line to line-read
' no-line to frame-in
defer line-write   ' 2drop to line-write
variable line-up?   variable rx-esc
\ raw-line?: bytes go and come as they are (gopher); otherwise a return is
\ sent as the far end wants its line ends, and telnet's asides are kept out
variable raw-line?
\ gopher.fth takes PHONE and SEND when the cursor is in a gopher document
: no-gopher ( -- false ) false ;
defer gopher-phone ( -- handled? )   ' no-gopher to gopher-phone
defer gopher-send ( -- handled? )    ' no-gopher to gopher-send
100 constant /rx   create rx-buf /rx allot
: rx-keep? ( c -- c' true | false )    \ rx-esc: 1 after ESC, 2 in a sequence
  rx-esc @ 1 = if
    dup ascii [ = swap ascii O = or if 2 else 0 then rx-esc !  false exit then
  rx-esc @ 2 = if 40 7f within if 0 rx-esc ! then  false exit then
  dup 1b = if drop 1 rx-esc !  false exit then
  dup 0a = if drop 0d true exit then
  dup 9 = over 20 7f within or if true else drop false then ;
: rx-tidy ( n -- n' )                  \ in place, in rx-buf
  0 swap 0 ?do                         ( kept )
    rx-buf i + c@ rx-keep? if over rx-buf + c! 1+ then
  loop ;
\ The phone's light, as on the Cat: a telephone on the ruler with WAIT
\ beside it while the call is placed, and then TCP where the Cat showed
\ the speed of its modem; or the speed, where the line has one to tell.
\ Such a line (a card of ours on a PC) also has its speed there with no call
\ up, without the telephone, for as long as the card is kept on.
\ vflush: the Cat draws into its own screen memory, and that is copied to
\ the real screen between keys.  PHONE does not come back for a while, so
\ the light has to be copied out at once.
: light ( addr len -- ) cat phonelight  cat rule  vflush ;
: light-wait ( -- ) cat phwait  cat rule  vflush ;
: no-rate ( -- 0 ) 0 ;
defer line-rate ( -- n )   ' no-rate to line-rate   \ megabits, or 0
\ 0: no such line; -1: there is, but it does not say
variable rate-was   variable rate-at
: rate-now ( -- n ) get-msecs rate-at !  line-rate dup rate-was ! ;
: rate$ ( n -- addr len )
  dup 1 = if drop " 1M" exit then  dup 2 = if drop " 2M" exit then
  dup 5 = over 6 = or if drop " 5.5M" exit then
  dup 0b = if drop " 11M" exit then  dup 0a = if drop " 10M" exit then
  dup d# 100 = if drop " 100M" exit then
  dup d# 1000 = if drop " 1G" exit then  if " WiFi" else " " then ;
: light-off ( -- ) rate-now rate$ 0 cat indicate  cat rule  vflush ;
: line-light ( -- )
  rate-now dup 0> if rate$ else drop " TCP" then light ;
: rate-poll ( -- )                     \ once a second: has it changed?
  get-msecs rate-at @ - d# 1000 u< if exit then
  get-msecs rate-at !  line-rate rate-was @ = if exit then
  line-up? @ if line-light else light-off then ;
: line-poll ( -- )
  rate-poll  line-up? @ 0= if exit then
  rx-buf /rx line-read  dup 0< if drop line-up? off light-off exit then
  dup 0= if drop exit then
  rx-tidy ?dup 0= if exit then
  rx-buf swap cat insertblock  cat gap cat prevchar cat& bos !
  cat redisplay cat widecursor ;
: trimmed ( -- addr len )              \ xbuf without blanks at its ends
  xbuf xlen @
  begin dup if 2dup + 1- c@ 21 < else false then while 1- repeat
  begin dup if over c@ 21 < else false then while 1 /str repeat ;
: t-phone ( -- )                       \ PHONE again hangs up
  gopher-phone if exit then
  line-up? @ if line-close line-up? off light-off exit then
  selection>xbuf  trimmed dup 0= if
    2drop " Highlight where to call" cat error exit then
  light-wait
  line-open dup if light-off cat error
  else 2drop line-up? on  line-light then ;
: t-send ( -- )
  gopher-send if exit then
  line-up? @ 0= if " The phone is not connected" cat error exit then
  selection>xbuf  xlen @ 0= if exit then
  0d xc+  xbuf xlen @ line-write ;
' t-phone cprim Phone   ' t-send cprim Send
' line-poll to phone-poll

\ --------------------------------------------- the Cat's interval table
\ The Cat keeps, for every 400h bytes of text, the state of things at the
\ first line to begin there, and fills the table in when it has nothing
\ else to do: badivl finds the first entry not filled in.  It counts on a
\ line beginning in every one, which is not so where much is hidden in a
\ line (picture.fth); it would try such an entry for ever and fill in none
\ beyond.  So entries are taken in turn instead, and round again.
variable ivl-last
: t-badivl ( -- text-addr -1 | 0 )
  hc #itbl hc %wr +
  begin
    dup cat gapivl hc %wr + = if drop cat beotivl hc %wr + hc esize + then
    dup cat endtextivl u<
  while
    dup c@ 80 and if
      dup hc #itbl - hc esize / hc isize * cat text +
      dup ivl-last @ u> if dup ivl-last !  nip true exit then  drop
    then
    hc esize +
  repeat drop  ivl-last off  false ;
' t-badivl cprim badivl

\ ----------------------------------------------------- line up and down
: wline ( i -- addr ) hc esize * hc #wtable + hc %wr + @ ;
: cur-line ( -- i true | false ) cat cpos cat inwindow ;
: column ( start -- n )                \ characters from start to the cursor
  0 swap begin dup cat cpos u< while cat nextchar swap 1+ swap repeat drop ;
: advance ( addr n limit -- addr' )    \ n characters on, but short of limit
  -rot 0 ?do
    dup cat nextchar 2 pick u< if cat nextchar else leave then
  loop nip ;
: go-to ( addr -- ) cat nextchar cat tapmove ;
: below ( i start -- j addr true | false )   \ next line that starts later
  >r begin
    1+ dup cat lastline > if drop r> drop false exit then
    dup wline dup r@ u> swap cat eot 1+ u< and
  until dup wline r> drop true ;
: lineup ( -- )
  cur-line 0= if exit then  dup wline >r
  begin
    1- dup 0< if drop r> drop exit then
    dup wline r@ u<
  until
  wline r@ column r> advance go-to ;
: linedown ( -- )
  cur-line 0= if exit then  dup wline below 0= if exit then
  2dup below if nip else cat eot then
  rot drop  cur-line drop wline column  swap advance go-to ;
' lineup cprim lineup   ' linedown cprim linedown

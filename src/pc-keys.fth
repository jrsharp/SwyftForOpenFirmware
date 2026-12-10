\ Swyft for Open Firmware
\ A PC's keyboard: keys that are held, for LEAP and USE FRONT.
\
\   left Alt            LEAP BACKWARD      right Alt        LEAP FORWARD
\   the Windows keys, the menu key and right Ctrl           USE FRONT
\   Page Up, Page Down  PAGE (with shift, DOCUMENT)
\   left Ctrl           control, as on the console: ctrl-Z is UNDO,
\                       ctrl-C is for the firmware's prompt
\   Backspace, Delete   ERASE              the cursor keys, as on the console
\
\ The firmware's keyboard driver turns keys into characters and tells
\ nothing of a key let go.  But it offers every code the keyboard sends
\ to  scan-handled?  first, and that is where they are taken from: a code
\ for a key going down (set 1: E0 first for the keys added since the
\ first PC), and the same with 80 added when it is let go.  They are taken
\ while the editor has the keyboard: from when it starts until it is
\ left, but not while the firmware carries out what ANSWER gave it, which
\ may read keys of its own.  (And not if the editor has not asked for ten
\ seconds: then something has gone wrong, and the firmware's prompt needs
\ a keyboard.  A shorter wait loses keys, since a slow machine can take
\ more than a second over one redraw.)  The console's characters are
\ still read as well.
\ (US layout; caps lock is ignored.)
hex
create sq 100 allot   variable sq-in   variable sq-out
variable asked-ms                      \ when the editor last asked
variable ours                          \ the editor has the keyboard
: scan-in ( code -- code taken? )
  ours @ 0= if false exit then
  get-msecs asked-ms @ - d# 10000 u< 0= if false exit then
  dup sq sq-in @ 0ff and + c!  1 sq-in +!  true ;

create plain                           \ codes 00 .. 39
  0 c, 1b c, ascii 1 c, ascii 2 c, ascii 3 c, ascii 4 c, ascii 5 c, ascii 6 c,
  ascii 7 c, ascii 8 c, ascii 9 c, ascii 0 c, ascii - c, ascii = c, 08 c, 09 c,
  ascii q c, ascii w c, ascii e c, ascii r c, ascii t c, ascii y c, ascii u c,
  ascii i c, ascii o c, ascii p c, ascii [ c, ascii ] c, 0d c, 0 c,
  ascii a c, ascii s c, ascii d c, ascii f c, ascii g c, ascii h c, ascii j c,
  ascii k c, ascii l c, ascii ; c, 27 c, ascii ` c, 0 c, 5c c,
  ascii z c, ascii x c, ascii c c, ascii v c, ascii b c, ascii n c, ascii m c,
  ascii , c, ascii . c, ascii / c, 0 c, ascii * c, 0 c, 20 c,
create shifted
  0 c, 1b c, ascii ! c, ascii @ c, ascii # c, ascii $ c, ascii % c, ascii ^ c,
  ascii & c, ascii * c, 28 c, 29 c, ascii _ c, ascii + c, 08 c, 09 c,
  ascii Q c, ascii W c, ascii E c, ascii R c, ascii T c, ascii Y c, ascii U c,
  ascii I c, ascii O c, ascii P c, ascii { c, ascii } c, 0d c, 0 c,
  ascii A c, ascii S c, ascii D c, ascii F c, ascii G c, ascii H c, ascii J c,
  ascii K c, ascii L c, ascii : c, 22 c, ascii ~ c, 0 c, ascii | c,
  ascii Z c, ascii X c, ascii C c, ascii V c, ascii B c, ascii N c, ascii M c,
  ascii < c, ascii > c, ascii ? c, 0 c, ascii * c, 0 c, 20 c,

\ which keys are down: a byte for each, the keys after E0 from 80 up
create held 100 allot   held 100 erase
variable e0?
variable c-at                          \ when ctrl-C was pressed here
: held? ( key -- f ) held + c@ 0<> ;
: shift? ( -- f ) 2a held? 36 held? or ;
: ctrl? ( -- f ) 1d held? ;
: uf-held? ( -- f ) 0db held? 0dc held? or 0dd held? or 9d held? or ;
\ the Cat's modifier a key is, or 0: 6 and 7 the LEAP keys, 4 USE FRONT
: key>mod ( key -- n )
  dup 38 = if drop 6 exit then
  dup 0b8 = if drop 7 exit then
  dup 0db = over 0dc = or over 0dd = or swap 9d = or if 4 else 0 then ;
\ With USE FRONT held, shift does not change the character: the Cat's
\ commands are on keys, and shift with one is a different command.
: key>char ( key -- c | 0 )
  dup 0c8 = if drop 1e exit then       \ up
  dup 0d0 = if drop 1f exit then       \ down
  dup 0cb = if drop 1c exit then       \ left
  dup 0cd = if drop 1d exit then       \ right
  dup 0c9 = over 0d1 = or if           \ Page Up, Page Down
    drop shift? uf-held? 0= and if 0b else 0c then exit then
  dup 0d3 = if drop 08 exit then       \ Delete
  dup 9c = if drop 0d exit then        \ the keypad's Enter
  dup 3a < 0= if drop 0 exit then
  shift? uf-held? 0= and if shifted else plain then + c@
  ctrl? if dup 40 80 within if 1f and then then ;
: send-key ( c -- )                    \ shift goes along as a key of its own
  uf-held? shift? and dup >r if 1 mod-down then  typed  r> if 1 mod-up then ;
\ A key held down is sent again and again by the keyboard itself.  That
\ is what makes a character repeat; a key that is held for what it does
\ while held counts once.
: key-down ( key -- )
  dup key>mod ?dup if
    over held? if 2drop exit then  swap held + 1 swap c!  mod-down exit then
  1 over held + c!
  key>char ?dup if
    dup 3 = if get-msecs c-at ! then  dup klog+ send-key then ;
: key-up ( key -- )
  dup held? 0= if drop exit then
  0 over held + c!
  key>mod ?dup if mod-up then ;
: scan ( code -- )
  dup 0e0 = if drop e0? on exit then
  dup 0e1 = if drop exit then          \ Pause: its codes mean nothing here
  dup 7f and  e0? @ if 80 or then  e0? off
  swap 80 and if key-up else key-down then ;

0 value kbd-ih
: pc-poll ( -- )
  get-msecs asked-ms !
  kbd-ih if " get-scan" kbd-ih $call-method then
  begin sq-out @ sq-in @ <>  ev-room? and while
    sq sq-out @ 0ff and + c@  1 sq-out +!  scan
  repeat
  console-poll ;
\ The firmware has the keyboard for a while ( keys-out ), and the editor
\ has it back ( keys-in ).  A LEAP or USE FRONT key held meanwhile is
\ let go of first: the firmware would see it come up, and we would not.
: keys-out ( -- )
  100 0 do i held? if i key-up then loop  e0? off  ours off ;
: keys-in ( -- ) get-msecs asked-ms !  ours on ;
variable were-ours
: pc-own ( -- ) ours @ were-ours !  keys-in ;
: pc-lend ( -- ) were-ours @ 0= if keys-out then ;
' pc-own to own-keys   ' pc-lend to lend-keys
: pc-leap ( -- )
  kbd-ih 0= if
    " keyboard" open-dev dup 0= abort" swyft: cannot open the keyboard" to kbd-ih then
  held 100 erase  e0? off  sq-in @ sq-out !  keys-in
  ['] pc-poll to key-poll ;
dev keyboard   ' scan-in to scan-handled?   device-end
\ the editor, with the keyboard its own for as long as it runs
: swyft ( -- ) pc-leap  ['] swyft catch  keys-out  throw ;

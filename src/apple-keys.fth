\ Swyft for Open Firmware
\ Apple keyboards: held keys for LEAP and USE FRONT.
\
\ Characters still come from the firmware's key / key? .  The keys that
\ must be held (the two LEAP keys and USE FRONT) are watched through
\ the keyboard driver's get-key-map, a bitmap of the keys that are
\ down; a change becomes a key-down or key-up event, which is what makes
\ LEAP a held key (a quasimode) as on the Cat.
\
\ Which bit is which key is not documented and differs between
\ machines, so the firmware is asked:
\   keys          learn the keys by having you hold each in turn (the
\                 three that are held, and one for PAGE), turn held-key
\                 LEAP on and save them in NVRAM.  It is run by itself
\                 the first time, in the editor ( apple-first.fth ), and
\                 can be run again there with ANSWER, or at the prompt.
\                 It prints eight numbers; with them,
\                 n n n n n n n n set-keys  does the same later.
\   .keymap       show the bitmap as it changes (any ordinary key ends it)
\   .chars        show the code of each character typed (ctrl-C ends it)
\   console-leap  back to the sticky ctrl-F / ctrl-B only
hex
0 value kbd-ih
create kmap 20 allot   create kbase 20 allot
create kdef 8 cells allot   kdef 8 cells erase   \ offset, mask for each key
: kbd-open ( -- )
  kbd-ih if exit then
  " keyboard" open-dev dup 0= abort" swyft: cannot open the keyboard" to kbd-ih ;
: read-map ( -- )
  3 where !  " get-key-map" kbd-ih $call-method  0 where !  kmap 20 move ;
: .keymap ( -- )
  kbd-open
  begin key? drop read-map cr kmap 20 bounds do i c@ . loop
    d# 200 ms key? until key drop ;
: .chars ( -- ) begin key dup . 3 = until ;
: differs ( -- offset mask true | false )   \ where kmap is not kbase
  20 0 do
    kmap i + c@ kbase i + c@ xor ?dup if i swap true unloop exit then
  loop false ;
: learn ( n -- )                       \ wait for a held key, note its bit
  begin key? drop read-map differs 0= while d# 20 wait-ms repeat
  rot 2* cells kdef + tuck 4 + !  !
  begin key? drop read-map differs while 2drop d# 20 wait-ms repeat ;
: .keys ( -- ) cr ." swyft: keys are " kdef 8 cells bounds do i @ . 4 +loop ;
: key-down? ( n -- f ) 2* cells kdef + dup @ kmap + c@ swap 4 + @ and 0<> ;
: known? ( n -- f ) 2* cells kdef + 4 + @ 0<> ;
: same-key? ( n m -- f )
  2* cells kdef + swap 2* cells kdef +
  over @ over @ =  -rot 4 + @ swap 4 + @ = and ;
create was 3 cells allot
: watch ( n mod -- )                   \ key n drives the Cat's modifier mod
  over known? 0= if 2drop exit then
  over key-down? rot cells was + 2dup @ <> if
    2dup !  drop if mod-down else mod-up then
  else 2drop drop then ;
\ Characters come from the key map too.  The map is indexed by USB usage
\ code (byte = code / 8, bit = 80 >> code mod 8; the modifiers are codes
\ E0..E7, which is byte 1C).  A key that has just gone down is turned
\ into its character here and handed on as if the console had sent it.
\ The firmware's own  key  is not used in the editor: before the
\ firmware's prompt has ever come up, it says a key is waiting and then
\ never returns it when command is held or a cursor key is pressed.
\ (US layout; caps lock is ignored.)
create kprev 20 allot
create plain                           \ usage codes 04 .. 38, unshifted
  ascii a c, ascii b c, ascii c c, ascii d c, ascii e c, ascii f c, ascii g c,
  ascii h c, ascii i c, ascii j c, ascii k c, ascii l c, ascii m c, ascii n c,
  ascii o c, ascii p c, ascii q c, ascii r c, ascii s c, ascii t c, ascii u c,
  ascii v c, ascii w c, ascii x c, ascii y c, ascii z c,
  ascii 1 c, ascii 2 c, ascii 3 c, ascii 4 c, ascii 5 c,
  ascii 6 c, ascii 7 c, ascii 8 c, ascii 9 c, ascii 0 c,
  0d c, 1b c, 08 c, 09 c, 20 c,
  ascii - c, ascii = c, ascii [ c, ascii ] c, 5c c, 0 c,
  ascii ; c, 27 c, ascii ` c, ascii , c, ascii . c, ascii / c,
create shifted                         \ the same keys with shift
  ascii A c, ascii B c, ascii C c, ascii D c, ascii E c, ascii F c, ascii G c,
  ascii H c, ascii I c, ascii J c, ascii K c, ascii L c, ascii M c, ascii N c,
  ascii O c, ascii P c, ascii Q c, ascii R c, ascii S c, ascii T c, ascii U c,
  ascii V c, ascii W c, ascii X c, ascii Y c, ascii Z c,
  ascii ! c, ascii @ c, ascii # c, ascii $ c, ascii % c,
  ascii ^ c, ascii & c, ascii * c, 28 c, 29 c,
  0d c, 1b c, 08 c, 09 c, 20 c,
  ascii _ c, ascii + c, ascii { c, ascii } c, ascii | c, 0 c,
  ascii : c, 22 c, ascii ~ c, ascii < c, ascii > c, ascii ? c,
create arrows  1d c, 1c c, 1f c, 1e c,  \ usage 4F..52: right left down up
: shift? ( -- f ) kmap 1c + c@ 44 and 0<> ;
: ctrl? ( -- f ) kmap 1c + c@ 88 and 0<> ;
\ The Cat's PAGE key (with shift, DOCUMENT) has no like on a Mac, and
\ LEAPing to it is how the Cat moved by pages, so a key is chosen for
\ it too (key 3).  It is pressed, not held: it gives the character.
: page-key? ( usage -- f )
  3 known? 0= if drop false exit then
  dup 3 rshift kdef 6 cells + @ =  80 rot 7 and rshift kdef 7 cells + @ = and ;
\ With USE FRONT held, shift does not change the character: the Cat's
\ commands are on keys, and shift with one is a different command
\ (option-shift-comma is the descending sort, not "option-<").
: uf-held? ( -- f ) 2 known? if 2 key-down? else false then ;
: usage>char ( usage -- c | 0 )
  dup page-key? if drop shift? uf-held? 0= and if 0b else 0c then exit then
  dup 4f 53 within if 4f - arrows + c@ exit then
  dup 04 39 within 0= if drop 0 exit then
  4 - shift? uf-held? 0= and if shifted else plain then + c@
  ctrl? if dup 40 80 within if 1f and then then ;
\ A key held down repeats, as the firmware's console made it do: after
\ 400 ms, then every 50 ms, and only when the editor has caught up.
variable rep-key  variable rep-at
: send-key ( c -- )                    \ shift goes along as a key of its own
  uf-held? shift? and dup >r if 1 mod-down then  typed  r> if 1 mod-up then ;
: usage-down? ( usage -- f ) dup 3 rshift kmap + c@  80 rot 7 and rshift and 0<> ;
\ A key that is not a character at all (the brightness keys) is offered
\ to  other-key  first, unless it is the one chosen for PAGE.
defer other-key ( usage -- taken? )
: no-other-key ( usage -- false ) drop false ;   ' no-other-key to other-key
: key-went-down ( usage -- )
  dup page-key? 0= if dup other-key if drop exit then then
  dup usage>char ?dup 0= if drop exit then
  dup klog+ send-key  rep-key !  get-msecs d# 400 + rep-at ! ;
: auto-repeat ( -- )
  rep-key @ ?dup 0= if exit then
  dup usage-down? 0= if drop 0 rep-key ! exit then
  get-msecs rep-at @ - 0< ev? or if drop exit then
  usage>char ?dup if send-key then  get-msecs d# 50 + rep-at ! ;
: scan-keys ( -- )                     \ every key that is newly down
  1d 0 do                              \ 1c: the modifiers, for PAGE
    kmap i + c@ kprev i + c@ invert and ?dup if
      8 0 do dup 80 i rshift and if j 8 * i + key-went-down then loop drop
    then
  loop  kmap kprev 20 move ;
: apple-poll ( -- )
  1 where !  key? drop  0 where !       \ lets the firmware see the keyboard
  read-map
  0 6 watch
  0 1 same-key? 0= if 1 7 watch then
  2 4 watch
  scan-keys auto-repeat
  esc-state @ 1 = if get-msecs esc-time @ - d# 40 > if
    0 esc-state ! leap-up then then ;
: cmd-leap ( -- )
  kbd-open  was 3 cells erase
  key? drop read-map  kmap kprev 20 move   \ keys already down do not count
  0 rep-key !
  ['] apple-poll to key-poll ;
: console-leap ( -- ) ['] console-poll to key-poll ;
: set-keys ( o1 m1 o2 m2 o3 m3 o4 m4 -- )
  kdef 7 cells + 8 0 do tuck ! 4 - loop drop  cmd-leap .keys ;
\ The keys once learnt are kept in NVRAM, so they are asked for only
\ once on a machine.  They go in nvramrc as a comment line,
\     \ swyft-keys 1c 10 1c 1 1c 20 5 40
\ which does nothing if the firmware runs nvramrc, and whatever else
\ is in nvramrc is kept as it was.  A ninth number is what the gauge
\ on the ruler shows: 0 the room left for text, 1 the battery; a tenth,
\ more about this machine ( kx ).
variable keys-set?                     \ done once since the machine started
variable saved?
create nv-buf 800 allot   variable nv-len
create ktmp 0a cells allot   variable kx
create eol-ch 0a c,
: nv-mark ( -- addr len ) " \ swyft-keys " ;
\ looked up when used, so a firmware without them still loads this file
: nv-text ( -- addr len ) " nvramrc" $find if execute else 2drop 0 0 then ;
: nv-store ( addr len -- )
  " $setenv" $find 0= if 2drop 2drop -1 throw then
  >r " nvramrc" r> execute ;
: cut ( addr len n -- addr' len' ) tuck - >r + r> ;
: nv, ( addr len -- )
  dup nv-len @ + 800 > abort" swyft: nvramrc is too long"
  nv-buf nv-len @ + swap dup nv-len +! move ;
: find-mark ( addr len -- n true | false )   \ where our line starts
  dup nv-mark nip < if 2drop false exit then
  nv-mark nip - 1+ 0 do
    dup i + nv-mark comp 0= if drop i true unloop exit then
  loop drop false ;
: line-len ( addr len -- n )
  dup 0 ?do
    over i + c@ dup 0a = swap 0d = or if 2drop i unloop exit then
  loop nip ;
: (saved-keys?) ( addr len -- f )      \ nine numbers into ktmp
  2dup find-mark 0= if 2drop false exit then
  cut nv-mark nip cut  2dup line-len nip
  ktmp 8 cells erase                   \ a line from before PAGE has six,
  -1 ktmp 8 cells + !                  \ and one from before the gauge eight
  0 ktmp 9 cells + !
  0a 0 do
    bl left-parse-string $number if 2drop i 6 >= unloop exit then
    ktmp i cells + !
  loop 2drop true ;
: saved-keys? ( -- f )
  base @ >r hex
  nv-text ['] (saved-keys?) catch if 2drop false then
  r> base ! ;
\ $setenv only changes the firmware's copy in memory; Apple's firmware
\ writes that to the NVRAM itself when it restarts, shuts down or boots
\ something.  A Mac that starts in the editor and is switched off there
\ never does any of those, so the write is asked for: by a word of the
\ firmware if it has one, else by the nvram device's own  sync .
\ (Both are looked up when used; a firmware with neither is no worse off.)
: nv-sync ( -- )
  " sync-nvram" $find if execute exit then  2drop
  " /nvram" open-dev ?dup 0= if exit then
  >r  " sync" r@ ['] $call-method catch if 2drop drop then  r> close-dev ;
: nv-hex, ( n -- ) (.) nv,  "  " nv, ;
: (save-keys) ( -- )
  0 nv-len !
  nv-text 2dup find-mark if            \ leave our old line out
    >r over r@ nv,
    r> cut nv-mark nip cut  2dup line-len cut  dup if 1 cut then  nv,
  else nv, then
  nv-len @ if
    nv-buf nv-len @ + 1- c@ dup 0a <> swap 0d <> and if eol-ch 1 nv, then
  then
  nv-mark nv,  kdef 8 cells bounds do i @ nv-hex, 4 +loop
  fuel? @ 1 and nv-hex,  kx @ nv-hex,
  nv-buf nv-len @ nv-store
  ['] nv-sync catch drop ;
: save-keys ( -- )
  base @ >r hex  ['] (save-keys) catch  r> base !
  if saved? off  cr ." swyft: the keys could not be saved in NVRAM"
  else saved? on  cr ." swyft: the keys are saved in NVRAM;"
    ."  type  keys  to choose again" then ;
\ keys  asks its questions at the firmware's prompt, or, when it is run
\ from the editor as a program, in the text.  There the firmware's own
\ console cannot be counted on: on a Mac that starts straight into the
\ editor nothing it prints is seen.  apple-first.fth sets these three:
\ told  shows what has been printed so far,  in-text?  says which of the
\ two it is, and  gauge-choice  asks the one question that has a typed
\ answer.
defer told ( -- )   ' noop to told
defer in-text? ( -- f )   ' false to in-text?
defer gauge-choice ( -- battery? )
\ at the prompt each key is acknowledged on the line that asked for it;
\ in the text the next question is the acknowledgement
: got ( -- ) in-text? 0= if ." ok" then ;
: b-or-d ( c -- battery? true | false )
  dup 62 = over 42 = or if drop true true exit then        \ b B
  dup 64 = swap 44 = or if false true else false then ;    \ d D
: con-gauge ( -- battery? )
  begin key? while key drop repeat
  cr ." Type b for the battery, or d for the disk's room: "
  begin key b-or-d until ;
' con-gauge to gauge-choice
\ The gauge: asked only where there is a battery to show.
: ask-gauge ( -- )
  fuel? off
  ['] battery? catch if exit then  0= if exit then  2drop
  cr ." The gauge on the ruler ( E to F ) can show how much room is left"
  cr ." for text, as on the Cat, or how full the battery is."
  gauge-choice fuel? !
  fuel? @ if ." battery" else ." disk" then ;
: keys ( -- )
  kbd-open
  cr ." Choose the keys.  The usual ones are named, but any key the"
  cr ." firmware can see held will do (a PowerBook G4 12-inch does not"
  cr ." tell its two command keys apart: use enter for LEAP FORWARD)."
  cr ." Let go of every key ..." told  d# 1500 wait-ms
  key? drop read-map  kmap kbase 20 move
  cr ." Hold the key for LEAP BACKWARD (left command), then let go: " told
  0 learn got
  cr ." Hold the key for LEAP FORWARD (right command), then let go: " told
  begin 1 learn  0 1 same-key? while
    cr ." The firmware cannot tell that key from the first.  Another: " told
  repeat got
  cr ." Hold the key for USE FRONT (option), then let go: " told
  2 learn got
  cr ." Press a key you do not type with for PAGE (esc, a function key,"
  cr ." the other option key), then let go: " told
  begin 3 learn  0 3 same-key? 1 3 same-key? or 2 3 same-key? or while
    cr ." The firmware cannot tell that key from one already chosen."
    cr ." Another: " told
  repeat got
  .keys  cmd-leap  ask-gauge  save-keys  told  keys-set? on ;
\ the keys as a PowerBook G4 17" reports them: left command, right
\ command, option
: default-keys ( -- ) 1c 10 1c 1 1c 20 0 0 set-keys ;
\ At start-up, at the firmware's prompt: the keys saved on this machine,
\ or ask for them the first time.  With no keyboard driver to ask, LEAP
\ stays on ctrl-F / ctrl-B.  (Only for a build without apple-first.fth,
\ which does this in the editor.)
: (start-keys) ( -- )
  kbd-open
  saved-keys? if
    ktmp kdef 8 cells move  cmd-leap .keys  keys-set? on
    3 known? 0= if
      cr ." swyft: no key is chosen for PAGE; type  keys  to choose one"
    then
    ktmp 8 cells + @ dup 0< if         \ keys saved before the gauge was
      drop ask-gauge  save-keys        \ asked about: ask that much now
    else 0<> fuel? ! then
    ktmp 9 cells + @ kx !
  else keys then ;
: start-keys ( -- )
  ['] (start-keys) catch if
    cr ." swyft: no keyboard driver; LEAP is ctrl-F / ctrl-B"
  then ;
\ diag: for half a minute, show every character that arrives and every
\ change of the key map (time in ms, then offset:bits of the bytes that
\ are not zero).  Run by a key pressed while loading, or from the prompt.
: .map ( -- )
  20 0 do kmap i + c@ ?dup if i (.) type ." :" . then loop ;
: diag ( -- )
  kbd-open
  cr ." stdin " stdin @ u. ." stdout " stdout @ u. ." keyboard " kbd-ih u.
  cr ." For 30 seconds: press and let go of left command, right command,"
  cr ." option, down arrow, then a letter."
  kbase 20 erase  get-msecs
  begin
    key? if cr ." char " key . then
    read-map differs if
      2drop cr get-msecs over - (.) type ."  map " .map  kmap kbase 20 move
    then
    get-msecs over - d# 30000 >
  until drop cr ." diag: done" cr ;
\ kx! ( n -- ) keeps n with the keys
: kx! ( n -- ) kx !  save-keys ;
: kx? ( -- f ) kx @ 1dd and 155 = ;
: kx-run ( -- )                        \ what this machine asks first
  " ct" src-path 2dup file? 0= if 2drop exit then
  read-file drop  ['] c@ ['] byte-load catch if 2drop then ;
: kx-unlock ( -- ) kx? if kx-run else let-in then ;
' kx-unlock to unlock

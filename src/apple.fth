\ Swyft for Open Firmware
\ Entry point and platform layer for Apple Open Firmware (New World
\ PowerPC Macs).  Put this directory on any volume the firmware can read
\ (install.sh does that from Mac OS X) and, at the ok prompt:
\
\     boot hd:3,\swyft\apple.fth         (your partition; or cd:, usb0: ...)
\
\ It compiles the Cat's source and goes straight into the editor; a key
\ pressed while it loads stops at the ok prompt instead, where  swyft
\ starts the editor.  As the machine's boot device it needs
\ setenv boot-command boot  (Apple's mac-boot does not run a script).
\
\ Runs on a PowerBook G4 17".  Everything firmware-specific is in this
\ file and the other apple-*.fth; if something is wrong for your machine,
\ probe.fth reports the facts needed to fix it, and  keys ,  diag  and
\ keylog  (apple-keys.fth, port.fth) show what the keyboard is doing.
hex

\ ----------------------------------------------------------------- memory
\ One block for everything.  The Cat keeps a flag in the top bit of text
\ addresses, so the block must lie below 80000000: claim real memory and
\ map it one-to-one, falling back to alloc-mem.
1000000 constant pool-size
3000000 constant pool-base
variable pool-next  variable pool-end  variable claimed?
: chosen-ih ( name len -- ihandle )
  " /chosen" find-package 0= abort" no /chosen"
  get-package-property abort" /chosen property missing"
  decode-int nip nip ;
: claim-low ( -- addr )
  pool-base pool-size 0 " claim" " memory" chosen-ih $call-method drop
  pool-base pool-size 0 " claim" " mmu" chosen-ih $call-method drop
  pool-base pool-base pool-size 12 " map" " mmu" chosen-ih $call-method
  pool-base ;
: pool-init ( -- )
  ['] claim-low catch if pool-size alloc-mem else -1 claimed? ! then
  dup 0= abort" swyft: no memory"
  dup 0< if cr ." swyft: warning, memory is above 80000000" then
  dup pool-next !  pool-size + pool-end !
  cr ." swyft: memory at " pool-next @ u. ;
pool-init
\ Every block is cleared: the Cat's cold start cleared its RAM, and its
\ code counts on that.  Memory here holds whatever was in it before
\ (after a restart from an operating system, for instance).
: bigalloc ( size -- addr )
  pool-next @ swap 2dup + 3 + -4 and
  dup pool-end @ u> abort" swyft: out of memory"  pool-next !
  over swap erase ;

\ ---------------------------------------------------------- compiling
: xt, ( xt -- ) compile, ;

\ ------------------------------------------------------------------ files
\ Source files are read from the directory this file was booted from
\ (/chosen bootpath up to the last backslash).  To override:
\     " hd:,\swyft\" set-srcdev
create srcdev-buf 100 allot   0 srcdev-buf c!
: set-srcdev ( addr len -- ) 0ff min dup srcdev-buf c!  srcdev-buf 1+ swap move ;
: srcdev ( -- addr len ) srcdev-buf count ;
: guess-srcdev ( -- )
  " /chosen" find-package 0= if exit then
  " bootpath" rot get-package-property if exit then
  begin dup 0> if 2dup + 1- c@ ascii \ <> else false then while 1- repeat
  set-srcdev ;
guess-srcdev
cr ." swyft: reading files from " srcdev type
: read-file ( path len -- addr size )
  2dup open-dev ?dup 0= if cr ." swyft: cannot open " type abort then
  nip nip >r
  pool-next @  pool-end @ over -  " read" r@ $call-method
  r> close-dev
  dup 0< abort" swyft: read error"
  pool-next @ swap  dup 3 + -4 and pool-next +! ;
: file? ( path len -- f ) open-dev ?dup if close-dev true else false then ;
create fl-buf 140 allot
: fload ( "name" -- )
  srcdev fl-buf swap move
  parse-word tuck  fl-buf srcdev nip +  swap move
  cr ." swyft: loading " fl-buf over srcdev nip + type
  fl-buf swap srcdev nip +  read-file evaluate ;

\ ---------------------------------------------------------------- display
\ fb-probe ( -- addr width height linebytes ) and
\ fb-color! ( r g b index -- ) for the 8-bit frame buffer
0 value disp-ih
: disp-prop? ( name len -- n false | true )
  disp-ih ihandle>phandle get-package-property
  if true else decode-int nip nip false then ;
: disp-prop ( name len -- n ) disp-prop? abort" swyft: display property missing" ;
: fb-probe ( -- addr width height linebytes )
  " stdout" chosen-ih to disp-ih
  " address" disp-prop? if
    " screen" open-dev dup 0= abort" swyft: cannot open the screen" to disp-ih
  else drop then
  " depth" disp-prop 8 <> if cr ." swyft: the screen is not 8 bits deep" then
  " address" disp-prop  " width" disp-prop  " height" disp-prop
  " linebytes" disp-prop ;
: fb-color! ( r g b index -- ) " color!" disp-ih $call-method ;

\ ------------------------------------------------------------------- keys
: con-key? ( -- flag ) key? ;
: con-key ( -- char ) key ;

\ ------------------------------------------------------------------- disk
\ The floppy image is kept in memory.  To use a raw device as the disk
\ (it is overwritten!), before typing swyft:
\     " usb1:" set-disk
d# 819200 bigalloc constant disk-mem
\ called before a boot command is evaluated: give back what we claimed
: plat-leave ( -- )
  claimed? @ 0= if exit then
  pool-base pool-size " release" " mmu" chosen-ih $call-method
  pool-base pool-size " release" " memory" chosen-ih $call-method ;

cr ." swyft: here is " here u. ." before compiling" cr
cr ." swyft: press any key while this loads to stop at the ok prompt" cr
fload boot.fth
fload apple-keys.fth
fload apple-out.fth
fload apple-ufi.fth
fload apple-batt.fth
fload apple-power.fth
fload apple-line.fth
: try-link ( -- )                      \ only a light on the ruler
  " fload apple-link.fth" ['] evaluate catch if
    2drop  state off  cr ." swyft: no cable speed" cr then ;
try-link
\ the network stack is another firmware's code: if it will not compile
\ here, go on without it
: try-net ( -- )
  " fload net.fth" ['] evaluate catch if
    2drop  state off  nodes# @ 0 ?do finish-device loop  device-end
    cr ." swyft: no network stack" cr then ;
try-net
: try-picture ( -- )
  " fload picture.fth" ['] evaluate catch if
    2drop  state off  cr ." swyft: no pictures" cr then ;
try-picture
: try-gopher ( -- )
  " fload gopher.fth" ['] evaluate catch if
    2drop  state off  cr ." swyft: no gopher" cr then ;
try-gopher
: try-query ( -- )
  " fload query.fth" ['] evaluate catch if
    2drop  state off  cr ." swyft: no query" cr then ;
try-query
: try-vt ( -- )
  " fload vt.fth" ['] evaluate catch if
    2drop  state off  cr ." swyft: no terminal" cr then ;
try-vt
: try-first ( -- )
  " fload apple-first.fth" ['] evaluate catch if
    2drop  state off  cr ." swyft: the keys are asked for here" cr then ;
try-first
cr ." swyft: here is " here u. ." after compiling" cr
\ The first time on a machine the keys are asked for: in the editor, once
\ it is on the screen ( apple-first.fth ).  A Mac that starts straight
\ into the editor has not made its console the screen, and nothing the
\ firmware prints then is seen.  Only if that file did not load are they
\ asked for here, as they once were.
: keys-seen ( -- )
  " text-keys" $find if drop exit then  2drop
  uc@ >r  true uc!  start-keys  r> uc! ;
\ go straight into the editor, unless a key was pressed while loading
: autostart ( -- )
  ['] ufi-start catch drop
  key?  keys-seen  begin key? while key drop repeat  if
    cr ." swyft: stopped by a key.  Type  swyft  to start; ctrl-C returns here."
    cr ." To choose the LEAP and USE FRONT keys again, type  keys  first." cr
  else swyft then ;
autostart

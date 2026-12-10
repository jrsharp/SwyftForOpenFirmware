\ Platform layer: FirmWorks' Open Firmware on a PC (qemu, or a machine
\ that starts it from its BIOS or from coreboot).  Loaded before kernel.fth.
\
\ Two things are different here from the PowerPC firmwares.  The firmware
\ is the one the network stack was written for, so nothing has to be
\ supplied for that.  And the processor keeps the low byte of a number
\ first, where the Cat's 68000 and the PowerPC keep the high byte first:
\ see the end of this file.
hex
\ ----------------------------------------------------------------- memory
\ The firmware maps RAM where it is (address = place in RAM) the first
\ time it is touched, and hands out its own from the top.  Ours is one
\ piece from 16 MB up, claimed so that it never does.
1000000 constant pool-base   7000000 constant pool-size
: pool-claim ( -- )
  pool-base pool-size 0 ['] mem-claim catch if 3drop else drop then ;
pool-claim
variable big-next  2000000 big-next !
: bigalloc ( size -- addr )            \ cleared, as the Cat's RAM was
  big-next @ swap 2dup + 3 + -4 and big-next !  over swap erase ;

\ compile an execution token into the definition being built
: xt, ( xt -- ) compile, ;

\ ------------------------------------------------------- started by GRUB
\ On a machine started from a stick, GRUB loads the firmware, and with it
\ two modules: this file with what to load after it, which the firmware
\ runs, and the pack of files.  The firmware keeps GRUB's sign at 4F0 and
\ the address of what GRUB tells us (the "multiboot information") at 4F4.
: grub? ( -- f ) 4f0 @ 2badb002 = ;
: grub-info ( -- addr ) 4f4 @ ;
: grub-modules ( -- n )
  grub? 0= if 0 exit then  grub-info @ 8 and if grub-info 14 + @ else 0 then ;
: grub-module ( n -- addr len )
  grub-info 18 + @ swap 4 lshift +  dup @ swap 4 + @ over - ;
\ GRUB has also put the screen in a graphics mode, if this is set
: grub-fb? ( -- f )
  grub? 0= if false exit then
  grub-info @ 1000 and 0<>  grub-info 6d + c@ 1 = and ;

\ Nothing can be written on that screen until the editor is running, so
\ while it is being compiled each  step  lights a small square, in a row
\ under the firmware's own (a machine that stops shows how far it got).
variable steps
: step ( -- )
  grub-fb? 0= if exit then
  grub-info 6c + c@ 7 + 3 rshift
  0a 0 do
    grub-info 58 + @  grub-info 60 + @ 16 i + * +
    over steps @ 0e * 8 + * +  over 0a * 0ff fill
  loop drop  1 steps +! ;

\ ------------------------------------------------------------------ files
\ Files come from a pack: for each file a line "NAME SIZE" (decimal) and
\ then its bytes; a line "." ends it.  tools/run-pc.sh has qemu put it
\ into memory here; GRUB's is moved here, out of the way of everything.
6000000 constant pack
: pack-home ( -- ) grub-modules 2 < if exit then  1 grub-module pack swap move ;
pack-home
: pk-entry ( p -- data size name len | 0 )
  dup c@ dup ascii . = swap 0= or if drop 0 exit then
  dup >r begin dup c@ 20 <> while 1+ repeat
  r@ over r> - rot 1+                  ( name len q )
  0 swap begin dup c@ 0a <> while dup c@ ascii 0 - rot d# 10 * + swap 1+ repeat 1+
  swap 2swap ;
: same? ( a1 l1 a2 l2 -- f ) rot over <> if drop 2drop false exit then comp 0= ;
: pack-find ( name len -- data size true | false )
  pack begin pk-entry ?dup while
    5 pick 5 pick same? if 2swap 2drop true exit then
    +
  repeat 2drop false ;
: base-name ( path len -- name len )   \ what follows the last backslash
  over + >r  dup r@ swap ?do i c@ 5c = if drop i 1+ then loop  r> over - ;
: file? ( path len -- f ) base-name pack-find if 2drop true else false then ;
: read-file ( path len -- addr size )  \ a copy, that may be written on
  2dup base-name pack-find 0= if type ."  is not in the pack" abort then
  2swap 2drop  dup bigalloc -rot >r over r@ move r> ;
: srcdev ( -- addr len ) " pack:\" ;
create fl-buf 80 allot
: fload ( "name" -- )
  srcdev fl-buf swap move
  parse-word tuck  fl-buf srcdev nip +  swap move
  fl-buf swap srcdev nip +  read-file evaluate ;

\ ---------------------------------------------------------------- display
\ fb-probe ( -- addr width height linebytes ) and
\ fb-color! ( r g b index -- ) for an 8-bit frame buffer
0 value disp-ih
: disp-prop ( name len -- n )
  disp-ih ihandle>phandle get-package-property
  abort" display property missing"  decode-int nip nip ;
: fb-probe ( -- addr width height linebytes )
  grub-fb? if
    grub-info 58 + @  grub-info 64 + @  grub-info 68 + @  grub-info 60 + @  exit then
  " screen" open-dev dup 0= abort" cannot open the display" to disp-ih
  my-self >r  disp-ih to my-self  frame-buffer-adr  r> to my-self
  " width" disp-prop  " height" disp-prop  " linebytes" disp-prop ;
: fb-color! ( r g b index -- ) " color!" disp-ih $call-method ;

\ ------------------------------------------------------------------- keys
\ (the firmware's own, even while pc-ok.fth has put itself in their place)
' key? behavior constant key?-was   ' (key behavior constant (key-was
: con-key? ( -- flag ) key?-was execute ;
: con-key ( -- char ) (key-was execute ;

\ ------------------------------------------------------------------- disk
\ where the floppy image is kept (a fixed address, so that the build can
\ lift a freshly written disk out of the emulator's memory)
3000000 constant disk-mem
\ called before a boot command is evaluated: give back what we claimed
: plat-leave ( -- ) ;

\ ---------------------------------------------------------- starting a disk
\ This firmware can load a Linux kernel from a file ( boot c:\vmlinuz ... ),
\ but not start a disk as a PC's BIOS does, from its first sector, which is
\ how Windows, DOS and another system's own loader begin.  GRUB can, and
\ GRUB is how we got here.  So:
\
\     boot hd          the first hard disk        boot hd2     the second
\     boot hd:2        its second partition       boot hd2:1
\
\ leave a wish and restart the machine, and the GRUB on our stick, finding
\ the wish, starts that disk instead of us.  The wish is left twice over,
\ since nothing promises either place is kept: in memory, which a restart
\ does not have to clear (the word at 472 tells the BIOS not to test it);
\ and in the clock's alarm, minutes and seconds, which nothing here uses
\ (A5 for the minutes, and for the seconds the disk and four times the
\ partition).  GRUB takes whichever it finds and wipes both.
\ Anything else is left to the firmware's own  boot .
\
\     boot linux       the small Linux in the pack ( tools/pc-linux.sh ),
\                      if there is one; more words go to the kernel
\
\ is the firmware's own doing: it copies the kernel to where it runs and
\ jumps into it, and nothing is restarted.
5f00000 constant wish                  \ grub.cfg knows this address too
: clock! ( b register -- ) 70 pc!  71 pc! ;
: grub-boot ( disk part -- )
  grub? 0= abort" That needs GRUB: it works when started from the stick"
  2dup 2 lshift or 1 clock!  0a5 3 clock!
  swap 8 lshift or  wish 4 + l!  53777966 wish l!
  1234 472 w!  reset-all ;
: hd-digit ( addr len -- addr' len' n )   \ a digit, or 1 if there is none
  dup if over c@ ascii 0 - dup 1 0a within if >r 1 /string r> exit then drop then 1 ;
: hd-wish ( addr len -- disk part true | false )
  dup 2 < if 2drop false exit then
  over " hd" comp if 2drop false exit then
  2 /string  hd-digit >r                  ( rest ) ( r: disk )
  dup 0= if 2drop r> 0 true exit then
  over c@ ascii : <> if 2drop r> drop false exit then
  1 /string  dup 0= if 2drop r> drop false exit then
  hd-digit >r  nip if r> r> 2drop false exit then
  r> r> swap true ;
\ The firmware's loader tells Linux of a screen of 80 by 25 characters
\ and of the memory it has not given out itself.  Neither is so here:
\ GRUB left the screen in a graphics mode, and most of the memory is
\ claimed above.  So Linux is told what GRUB told us, in the places its
\ "boot parameters" keep them: the frame buffer and where its colours
\ are, and two pieces of memory, below 640K and from 1 MB up.
: lp-screen ( -- )
  grub-fb? 0= if exit then
  23 0f +lp c!                          \ a VESA frame buffer
  grub-info 64 + @ 12 +lp w!   grub-info 68 + @ 14 +lp w!
  grub-info 6c + c@ 16 +lp w!  grub-info 58 + @ 18 +lp l!
  grub-info 60 + @ grub-info 68 + @ *  0ffff + 10 rshift  1c +lp l!
  grub-info 60 + @ 24 +lp w!
  grub-info 6f + c@ 26 +lp c!  grub-info 6e + c@ 27 +lp c!     \ red
  grub-info 71 + c@ 28 +lp c!  grub-info 70 + c@ 29 +lp c!     \ green
  grub-info 73 + c@ 2a +lp c!  grub-info 72 + c@ 2b +lp c! ;   \ blue
: lp-memory ( -- )
  grub? 0= if exit then
  2 1e8 +lp c!
  0 2d0 +lp l!  9f000 2d8 +lp l!  1 2e0 +lp l!
  100000 2e4 +lp l!  grub-info 8 + @ 0a lshift 2ec +lp l!  1 2f4 +lp l! ;
: lp-hook ( -- ) lp-screen lp-memory ;
create linux-args 300 allot
defer linux-more ( addr len -- addr len' )   ' noop to linux-more   \ what we tell it
defer linux-leave   ' noop to linux-leave   \ what must be stopped first
: linux-go ( args len -- )
  " linux.bz" pack-find 0= abort" There is no Linux in the pack"
  dup !load-size  load-base swap move  ( args len )
  " console=ttyS0,115200 console=tty0 " linux-args swap dup >r move
  1c0 min  tuck linux-args r@ + swap move  r> +   ( len' )
  linux-args swap linux-more nip
  linux-args over args-buf swap move  0 swap args-buf + c!
  ['] lp-hook to linux-hook  ['] noop to load-ramdisk   \ its shell is inside it
  linux-leave  init-program go ;
: boot ( "what" -- )
  >in @  parse-word
  2dup " linux" same? if 2drop drop  0 parse linux-go exit then
  hd-wish if rot drop grub-boot exit then
  >in !  boot ;

\ ------------------------------------------------------------- byte order
\ The Cat's code takes numbers apart and puts them together a byte at a
\ time, and expects the high byte first.  So from here on every number
\ kept in memory by what is loaded after this file is kept that way: the
\ words below take the place of the firmware's.  What the firmware itself
\ keeps (its variables, its tables) is in its own order, and must be read
\ and written with the words it had before, which is why this comes last.
: @ ( addr -- n ) @ lbflip ;
: ! ( n addr -- ) swap lbflip swap ! ;
: +! ( n addr -- ) tuck @ + swap ! ;
: , ( n -- ) here 4 allot ! ;
: w@ ( addr -- w ) w@ wbflip ;
: w! ( w addr -- ) swap wbflip swap w! ;
: w, ( w -- ) here 2 allot w! ;
: l@ ( addr -- n ) @ ;   : l! ( n addr -- ) ! ;   : l, ( n -- ) , ;
: 2@ ( addr -- n1 n2 ) dup cell+ @ swap @ ;
: 2! ( n1 n2 addr -- ) tuck ! cell+ ! ;

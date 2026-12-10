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
: con-key? ( -- flag ) key? ;
: con-key ( -- char ) key ;

\ ------------------------------------------------------------------- disk
\ where the floppy image is kept (a fixed address, so that the build can
\ lift a freshly written disk out of the emulator's memory)
3000000 constant disk-mem
\ called before a boot command is evaluated: give back what we claimed
: plat-leave ( -- ) ;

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

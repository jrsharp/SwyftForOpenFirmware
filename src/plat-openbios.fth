\ Platform layer: OpenBIOS (qemu).  Loaded before kernel.fth.
\
\ qemu's OpenBIOS ships with about 1K of free dictionary.  Find its internal
\ dictionary-limit variable, lift it, and move HERE to free RAM at 16MB.
\ Big buffers are carved from RAM at 32MB (OpenBIOS maps RAM 1:1 on demand
\ and its own heap is far too small).
hex
: lift-dict ( -- )
  fffc0000 fffa0000 do
    i @ 60000 = if 7fffffff i ! then
  4 +loop ;
lift-dict  1000000 here!
\ evaluate takes a line at a time here, and  parse-word  stops at a line's
\ end: ofw-shim.fth loads files differently when it sees this name
create one-line-evaluate

variable big-next  2000000 big-next !
: bigalloc ( size -- addr )            \ cleared, as the Cat's RAM was
  big-next @ swap 2dup + 3 + -4 and big-next !  over swap erase ;

\ compile an execution token into the definition being built
\ (OpenBIOS's own  compile,  is immediate)
: xt, ( xt -- ) , ;


\ Files come from a pack that tools/run.sh has qemu put into memory: for
\ each file a line "NAME SIZE" (decimal) and then its bytes; a line "."
\ ends it.  OpenBIOS has too little heap to read them all from a volume.
6000000 constant pack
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

\ read a whole file into memory; path is e.g. cd:\NAME
create ld-buf 80 allot
: read-file ( path len -- addr size )
  2dup base-name pack-find if
    2swap 2drop  dup bigalloc -rot >r over r@ move r> exit
  then
  " load " ld-buf swap move
  dup >r ld-buf 5 + swap move
  ld-buf r> 5 + evaluate
  load-size bigalloc >r  load-base r@ load-size move  r> load-size ;
: srcdev ( -- addr len ) " cd:\" ;

\ fload NAME : read a Forth source file from the boot volume and evaluate it
create fl-buf 80 allot
: fload ( "name" -- )
  srcdev fl-buf swap move
  parse-word tuck  fl-buf srcdev nip +  swap move
  fl-buf swap srcdev nip +  read-file evaluate ;

\ ---------------------------------------------------------------- display
\ fb-probe ( -- addr width height linebytes ) and
\ fb-color! ( r g b index -- ) for an 8-bit frame buffer
0 value disp-ih
: disp-path ( -- addr len ) " /pci@f2000000/QEMU,VGA@e" ;
: disp-prop ( name len -- n )
  disp-ih ihandle>phandle get-package-property
  abort" display property missing"  decode-int nip nip ;
: fb-probe ( -- addr width height linebytes )
  disp-path open-dev dup 0= abort" cannot open the display" to disp-ih
  my-self >r  disp-ih to my-self  frame-buffer-adr  r> to my-self
  " width" disp-prop  " height" disp-prop  " linebytes" disp-prop ;
: fb-color! ( r g b index -- ) " color!" disp-ih $call-method ;

\ ------------------------------------------------------------------- keys
\ con-key? ( -- flag )  con-key ( -- char )
: con-key? ( -- flag ) key? ;
: con-key ( -- char ) key ;

\ ------------------------------------------------------------------- disk
\ where the floppy image is kept (a fixed address, so that the build can
\ lift a freshly written disk out of the emulator's memory)
3000000 constant disk-mem
\ called before a boot command is evaluated: give back what we claimed
: plat-leave ( -- ) ;

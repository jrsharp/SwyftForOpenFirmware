\ Swyft for Open Firmware
\ The PC's own floppy drive as the Cat's disk, through the ISA floppy
\ controller the firmware already drives (/isa/fdc).  Unlike the USB
\ stick -- which the firmware reaches only at boot, through GRUB -- Open
\ Firmware reads AND writes this at runtime, so the Cat saves to it as it
\ did to its own floppies.  A real 1.44M disk, or qemu's  -fda  image;
\ the Cat's 1600 sectors are simply the first 1600 of it, as with the
\ USB floppy on a PowerBook (apple-ufi.fth, which this mirrors).
\
\ pc-ufi.fth chooses between this drive and a USB one, at start-up and
\ when  floppy  is typed.
\
\ The controller's own node refuses to open without a disk label, which
\ a Cat disk has not; so the parent /isa/fdc is opened and its raw
\ r/w-data used.  Floppy DMA cannot reach the Cat's image in high memory
\ (ISA DMA is below 16M), so a sector is read into a low buffer the
\ firmware gives and copied across, one sector at a time.
\ Needs from port.fth: blk-ready blk-read blk-write blk-dev? , and cat.
hex
0 value fdc-ih
0 value fdc-buf                        \ a DMA-safe one-sector buffer
: fdc-sec ( buf lba read? -- ok? )     \ one 512-byte sector
  >r 200 r>  " r/w-data" fdc-ih $call-method   ( false | fatal? true )
  if drop false else true then ;
: fdc-ready? ( -- f )                  \ is there a disk in the drive?
  fdc-ih 0= if false exit then
  0 " set-address" fdc-ih $call-method
  " diskette-present?" fdc-ih $call-method ;
: fdc-read ( addr lba n -- ok? )       \ n sectors from sector lba
  fdc-ready? 0= if 3drop false exit then
  0 ?do
    dup i +  fdc-buf swap  true fdc-sec 0= if 2drop false unloop exit then
    fdc-buf  2 pick i 200 * +  200 move
  loop 2drop true ;
: fdc-write ( addr lba n -- ok? )
  fdc-ready? 0= if 3drop false exit then
  0 ?do
    over i 200 * +  fdc-buf  200 move     \ over = addr; stack is ( addr lba )
    dup i +  fdc-buf swap  false fdc-sec 0= if 2drop false unloop exit then
  loop 2drop true ;
\ Is there a controller at the usual ports, and a drive on it?  This must
\ be known before the firmware's own driver is opened, for that waits
\ without limit for an answer: on a PC with no controller (a laptop whose
\ floppy drive is really a USB one, say) every port reads FF, and it would
\ never return.  Every wait here has an end.
: fdc-wait ( state -- ok? )            \ 80 takes a byte, C0 has one to give
  false  64 0 do
    3f4 pc@ 0c0 and  2 pick = if drop true leave then  1 ms
  loop nip ;
: >fdc? ( byte -- ok? )
  80 fdc-wait if 3f5 pc! true else drop false then ;
: fdc>? ( -- byte ok? )
  0c0 fdc-wait if 3f5 pc@ true else 0 false then ;
: fdc-st0 ( -- st0 ok? )               \ sense interrupt status
  8 >fdc? 0= if 0 false exit then
  fdc>? 0= if false exit then
  dup 0c0 and 80 = if true exit then   \ nothing to report: one byte only
  fdc>? nip ;
: fdc-recal ( -- ok? )                 \ to track 0, 3 seconds at most
  7 >fdc? 0= if false exit then  0 >fdc? 0= if false exit then
  12c 0 do
    0a ms  fdc-st0 0= if drop false unloop exit then
    dup 0e0 and 20 = if 10 and 0= unloop exit then     \ arrived
    dup 0c0 and 40 = if drop false unloop exit then    \ gave up
    drop
  loop false ;
: fdc-trk0? ( -- f )                   \ does the drive say it is there?
  4 >fdc? 0= if false exit then  0 >fdc? 0= if false exit then
  fdc>? 0= if drop false exit then  10 and 0<> ;
: fdc-probe ( -- f )
  3f4 pc@ 0ff = if false exit then
  0 3f2 pc!  2 ms  1c 3f2 pc!  5 ms    \ reset; drive 0, its motor on
  80 fdc-wait 0= if false exit then
  4 0 do fdc-st0 nip 0= if false unloop exit then loop
  3 >fdc? 0af >fdc? and 2 >fdc? and 0= if false exit then
  fdc-recal dup 0= if drop fdc-recal then   \ (one try may fall short)
  dup if drop fdc-trk0? then ;
: fdc-there? ( -- f )
  fdc-probe  dup 0= if 0c 3f2 pc! then ;    \ motor off again
: fdc-open ( -- ok? )
  fdc-ih if true exit then
  fdc-there? 0= if false exit then
  " /isa/fdc" open-dev dup to fdc-ih 0= if false exit then
  0 " set-address" fdc-ih $call-method
  200 " dma-alloc" fdc-ih $call-method to fdc-buf  true ;
: fdc-arm ( -- ok? )                    \ offer the drive as the Cat's disk
  fdc-open 0= if false exit then
  ['] fdc-ready? to blk-ready  ['] fdc-read to blk-read
  ['] fdc-write to blk-write  blk-dev? on  true ;

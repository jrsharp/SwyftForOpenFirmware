\ Swyft for Open Firmware
\ The Dell Latitude D610's network card: a Broadcom BCM5751, which the
\ firmware has no driver for.  Which registers want what, and in what
\ order, is after Linux's tg3.c and tg3.h; only what this chip needs.
\ (Registers are low byte first, like the PC, hence the firmware's  rl@ .)
hex
\ ------------------------------------------------- finding it, reaching it
0 value bc-cfg                         \ its place in configuration space
0 value bc-up                          \ the bridge it is under, opened
0 value bc-regs
: bc-look ( -- cfg | 0 )               \ bus 1 to 7, device 0
  8 1 do i 10 lshift dup config-l@ 167714e4 = if
    unloop exit then drop loop 0 ;
: bc@ ( reg -- n ) bc-regs + rl@ ;
: bc! ( n reg -- ) bc-regs + rl! ;
: bc!! ( n reg -- ) dup >r bc!  r> bc@ drop ;   \ and be sure it is there
: bc-or ( bits reg -- ) dup bc@ rot or swap bc! ;
: bc-map ( -- found? )
  bc-regs if true exit then
  bc-look dup to bc-cfg 0= if false exit then
  " /pci/pci@1c" open-dev dup to bc-up 0= if false exit then
  bc-cfg 10 + config-l@ -10 and  0 82000010 bc-cfg or  10000
  " map-in" bc-up $call-method to bc-regs  true ;
\ wait until a register has (or has not) a bit: some ms at most
: bc-until ( bit want reg ms -- ok? )
  0 do 2 pick over bc@ and 0<> 2 pick = if
    3drop true unloop exit then 1 ms loop 3drop false ;
\ the memory inside the chip, through a window of one word (a write that
\ the next one follows too closely is lost: hence  bc!! )
: sram@ ( addr -- n ) 7c bc!  84 bc@  0 7c bc! ;
: sram! ( n addr -- ) 7c bc!!  84 bc!!  0 7c bc!! ;

\ --------------------------------------------------------------- the reset
\ It takes the chip's configuration registers with it, so what matters of
\ them is put back.  A program of its own then starts in the chip; it is
\ told by a mark in its memory, and says it has finished by inverting it.
4b657654 constant bc-mark
variable bc-cmd   variable bc-ms       \ how long its program took
: pcie-cap ( -- cfg )                  \ its PCI Express registers
  bc-cfg 34 + config-l@ 0ff and
  begin dup while
    bc-cfg + dup config-l@ dup 0ff and 10 = if drop exit then
    nip 8 rshift 0ff and
  repeat ;
: bc-quiet ( -- ) 9a 68 bc!  1 204 bc! ;     \ no interrupts
: bc-lock ( -- )                       \ not while it reads its flash
  2 7020 bc!  200 true 7020 d# 100 bc-until drop ;
: bc-core ( -- )                       \ the reset, and no register read
  7e2c bc@ 60 = if 20 7e2c bc! then
  20000000 6804 bc!  24000001 6804 bc!  2 ms
  bc-cfg 4 + config-l@ drop  2 ms ;
: bc-restore ( -- )
  pcie-cap ?dup if
    dup 8 + dup config-w@ f70f and swap config-w!
    0f swap 0a + config-w! then
  9a bc-cfg 68 + config-l!  60 bc-cfg 70 + config-l!
  bc-cmd @ bc-cfg 4 + config-w! ;
: bc-woke ( -- ok? )                   \ its own program has finished
  get-msecs begin
    0b50 sram@ bc-mark invert = if get-msecs swap - bc-ms ! true exit then
    1 ms get-msecs over - d# 1500 >
  until drop -1 bc-ms ! false ;
4130034 constant bc-grc                \ byte order for memory; host rings
: bc-reset ( -- ok? )
  bc-map 0= if false exit then
  bc-cfg 4 + config-w@ bc-cmd !
  bc-quiet bc-lock  bc-mark 0b50 sram!
  bc-core bc-restore
  2 4000 bc!  bc-woke
  bc-grc 6800 bc!  0 400 bc!  1 ms
  2000000 7c00 bc-or  bc-quiet ;

\ --------------------------------------------------------------- the rings
\ In memory the card reads and writes by itself: a block where it says how
\ far it has got; a ring of what is to be sent; a ring of empty buffers for
\ it to fill; and a ring in which it gives them back, filled.
0 value bc-mem                         \ all of it: status first, then
: bc-tx ( -- addr ) bc-mem 1000 + ;    \   200 to send, 10 bytes each
: bc-rx ( -- addr ) bc-mem 3000 + ;    \   200 empty buffers, 20 each
: bc-ret ( -- addr ) bc-mem 7000 + ;   \   200 filled ones, 20 each
: bc-out ( -- addr ) bc-mem 0b000 + ;  \   what is being sent
: bc-buf ( n -- addr ) 600 * bc-mem + 0c000 + ;    \ 40 buffers
24000 constant /bc-mem
variable tx-at   variable rx-at        \ our places in the first and third
variable rx-in                         \ and in the second
: bc-bufs ( n -- )                     \ hand buffer n over (again)
  >r  rx-in @ 1ff and 20 * bc-rx +     ( bd )
  dup 20 erase
  r@ bc-buf over 4 + rl!  r@ 10 lshift 600 or over 8 + rl!
  4 over 0c + rl!  r> 10000 or swap 1c + rl!
  1 rx-in +! ;
: bc-given ( -- ) rx-in @ 1ff and 26c bc!! ;
: bc-ring ( addr sram -- )             \ 200 entries, for one in the chip
  0 over sram!  tuck 4 + sram!  2000000 swap 8 + sram! ;
create bc-early                        \ value, register: before the rings
  76180000 ,  6c ,                     \ how it uses the bus
  0 , 4410 ,  10 , 4414 ,  60 , 4418 , \ its buffers: when they run low
  5 , 4434 ,  0a , 4438 ,  6 , 4400 ,
  8 , 2c18 ,                           \ fetch empty buffers by eights
  0 ,  0 ,
create bc-late                         \ and after them
  5f2 , 43c ,  2620 , 464 ,            \ longest frame; the gaps between
  8 , 500 ,  181 , 2010 ,
  1 , 2014 ,  0ffffff , 0c0c ,  3 , 0c08 ,
  14 , 3c08 ,  14 , 3c0c ,  1 , 3c10 ,  1 , 3c14 ,   \ tell at each frame
  1 , 3c20 ,  1 , 3c24 ,
  2 , 3c00 ,  6 , 3000 ,  2 , 2000 ,   \ and its parts, one by one
  0 ,  0 ,
create bc-parts
  3fe , 4c00 ,  303fe , 4800 ,  6 , 2800 ,  2 , 1000 ,  6 , 1c00 ,
  6 , 2c00 ,  12 , 2400 ,  2 , 0c00 ,  6 , 1800 ,  6 , 1400 ,
  2 , 45c ,  402 , 468 ,  1 , 450 ,  2 , 504 ,
  0 , 470 ,  0 , 474 ,  0 , 478 ,  0 , 47c ,         \ no multicast
  42000000 , 480 ,  7fffffff , 484 ,  6000004 , 488 ,  7fffffff , 48c ,
  0 , 4a0 ,  0 , 4a4 ,  0 , 4a8 ,  0 , 4ac ,
  0 , 4b0 ,  0 , 4b4 ,  0 , 4b8 ,  0 , 4bc ,
  0 ,  0 ,
: bc-set ( table -- )
  begin dup cell+ @ ?dup while over @ swap bc!!  2 cells + repeat drop ;
0e04800 constant bc-mac                \ what the MAC is to do, less speed
: bc-memory ( -- )
  bc-mem 0= if /bc-mem " dma-alloc" bc-up $call-method to bc-mem then
  bc-mem /bc-mem erase  0 tx-at !  0 rx-at !  0 rx-in ! ;
: bc-addr ( -- )                       \ its own address, in all four places
  3 0 do 410 bc@ 418 i 3 lshift + bc!  414 bc@ 41c i 3 lshift + bc! loop
  410 bc@ dup 8 rshift +  414 bc@ 4 0 do dup rot + swap 8 rshift loop
  drop 3ff and 438 bc! ;
: bc-init ( -- ok? )
  bc-reset 0= if false exit then
  bc-memory
  6804 bc@ ff invert and 82 or 6804 bc!  \ its clock counts microseconds
  bc-early bc-set
  0 2450 bc!  bc-rx 2454 bc!  6000 245c bc!  2000000 2458 bc!
  40 0 do i bc-bufs loop  bc-given
  1 204 bc!  0 304 bc!  0 284 bc!
  0 3c38 bc!  bc-mem 3c3c bc!          \ where it says how far it is
  bc-tx 100 bc-ring  bc-ret 200 bc-ring
  bc-addr
  2018 bc@ 40000 invert and 2018 bc!
  bc-late bc-set
  bc-mac 9000 or 400 bc!!  1 ms
  bc-parts bc-set  true ;

\ ---------------------------------------------------- frames, out and in
: tx-done ( -- n ) bc-mem 12 + rw@ ;   : rx-done ( -- n ) bc-mem 10 + rw@ ;
: bc-send ( addr len -- ok? )          \ and wait until it has gone
  3c max 5ea min  tuck bc-out swap move           ( len )
  tx-at @ 1ff and 10 * bc-tx +                    ( len bd )
  0 over rl!  bc-out over 4 + rl!
  swap 10 lshift 84 or over 8 + rl!  0 swap 0c + rl!
  1 tx-at +!  tx-at @ 1ff and dup 304 bc!!
  d# 100 0 do dup tx-done = if drop true unloop exit then 1 ms loop
  drop false ;
: bc-recv ( addr max -- len | 0 | -1 ) \ -1: a frame, but a bad one
  rx-at @ 1ff and rx-done = if 2drop 0 exit then
  rx-at @ 1ff and 20 * bc-ret +                   ( addr max bd )
  dup 0c + rl@ 400 and if drop 2drop -1
  else dup 1c + rl@ 0ffff and bc-buf              ( addr max bd buf )
    swap 8 + rl@ 0ffff and 4 -                    ( addr max buf len )
    rot min dup >r  rot swap move  r> then        ( len )
  rx-at @ 1ff and 20 * bc-ret + 1c + rl@ 0ffff and bc-bufs bc-given
  1 rx-at +!  rx-at @ 1ff and 284 bc!! ;

\ -------------------------------------------------------------- the cable
\ The PHY, the part that drives the wire, is asked and told through one
\ register.  It agrees with the far end by itself how fast to go; the MAC
\ has only to be told what came of it.
: bc-mii ( n -- n )
  44c bc!  d# 50 0 do 1 ms 44c bc@ 20000000 and 0= if leave then loop
  44c bc@ 0ffff and ;
: mii@ ( reg -- n ) 10 lshift 28200000 or bc-mii ;
: mii! ( n reg -- ) 10 lshift 24200000 or or bc-mii drop ;
: bc-link? ( -- f ) 1 mii@ drop 1 mii@ 4 and 0<> ;   \ (it says "was", first)
variable bc-speed                      \ 1 to 7, as the PHY puts it; 0 none
: bc-follow ( -- up? )
  bc-link? if 19 mii@ 8 rshift 7 and else 0 then  dup bc-speed !
  dup 0= if exit then
  dup 6 < if 4 else 8 then             \ 10 and 100, or gigabit
  over dup 1 = over 3 = or swap 6 = or if 2 or then   \ half duplex
  bc-mac or 400 bc!!  1 ms  0<> ;
: .link ( -- )
  bc-speed @ dup 0= if drop ." no link " exit then
  dup 6 < 0= if ." 1000 " else dup 3 < if ." 10 " else ." 100 " then then
  dup 1 = over 3 = or swap 6 = or if ." half " else ." full " then ;

\ ------------------------------------------------- as the firmware wants it
\ The firmware has made a node for the card, as for all it finds, but with
\ nothing in it.  Given these, and the name  net , its own network code
\ needs no telling: DHCP, names, TCP.  It is set up when first opened and
\ reset when last closed, so that it writes nothing into memory unasked.
\ (Opened without a cable it still says yes: that code cannot take a no.
\ The cable is looked for again while it is read from.)
variable bc-opens   variable bc-asked
create bc-own 6 allot                  \ its address, as bytes
: bc-own! ( -- )
  410 bc@ dup 8 rshift bc-own c!  bc-own 1+ c!
  4 0 do 414 bc@ 3 i - 3 lshift rshift bc-own 2+ i + c! loop ;
: bc-open ( -- ok? )
  bc-opens @ if 1 bc-opens +! true exit then
  bc-init 0= if false exit then
  1 bc-opens !  d# 50 0 do bc-follow if leave then d# 60 ms loop
  get-msecs bc-asked !  true ;
: bc-close ( -- )
  bc-opens @ 0= if exit then  -1 bc-opens +!
  bc-opens @ 0= if bc-reset drop then ;
: bc-relink ( -- )                     \ no cable yet: four times a second
  bc-speed @ 0= if get-msecs bc-asked @ - d# 250 > if
    bc-follow drop  get-msecs bc-asked ! then then ;
: bc-read ( addr len -- len' | -2 | -1 )
  bc-relink  over swap bc-recv dup 0= if drop -2 then
  ['] bc-send answered ;
\ For the light on the ruler, once a second while it is open; and that is
\ when a cable put into something else is noticed.
: bc-rate ( -- n )                     \ megabits, or 0
  bc-opens @ 0= if 0 exit then
  bc-link? if 19 mii@ 8 rshift 7 and else 0 then
  dup bc-speed @ <> if bc-follow drop then
  dup 0= if exit then
  dup 6 < 0= if drop d# 1000 else 3 < if d# 10 else d# 100 then then ;
: bc-write ( addr len -- len' ) 5ea min tuck bc-send 0= if drop -1 then ;

\ What takes the machine from us (Linux, another disk, a restart) must not
\ find the card still writing into memory, if a call was left open.
: bc-stop ( -- ) bc-opens @ if 0 bc-opens !  bc-reset drop then ;
' linux-leave behavior value bc-leave-was
' reset-all behavior value bc-reset-was
: bc-leave ( -- ) bc-stop  bc-leave-was execute ;
: bc-restart ( -- ) bc-stop  bc-reset-was execute ;

: bc-here? ( -- f )                    \ the card, and where it was expected
  " /pci/pci@1c/ethernet" find-package if drop bc-map else false then ;
\ (On one line: this firmware's  [if]  skips no further, in a file.)
bc-here? [if] fload pc-bcm-node.fth [then]

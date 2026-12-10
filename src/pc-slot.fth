\ Swyft for Open Firmware
\ A laptop's PC Card slot, for 16-bit cards (PCMCIA).
\
\ The slot is behind a bridge on the PCI bus.  Its registers are in two
\ sets on one page: the socket's own (what is in it, what power it gets)
\ and, from 800, those of Intel's old 82365, which open windows from our
\ addresses onto the card's.  docs/WAVELAN.md tells how this was found.
\
\ As it stands this is for the Dell Latitude D610: the place of the bridge
\ and the free addresses below are that machine's.
hex
30800 constant pk-cfg                  \ bus 3, device 1
dfb00000 constant pk-page              \ for the bridge's registers
dfb10000 constant pk-view              \ for the card's attribute memory
3000 constant pk-io                    \ for the card's ports, 40 of them
0 value pk-regs   0 value pk-attr   0 value pk-bus

: pk@ ( reg -- n ) pk-regs + rl@ ;
: pk! ( n reg -- ) pk-regs + rl! ;
: px@ ( reg -- c ) pk-regs 800 + + rb@ ;
: px! ( c reg -- ) pk-regs 800 + + rb! ;
: pxw! ( w reg -- ) 2dup px!  1+ swap 8 rshift swap px! ;

: pk-in ( phys size -- virt )          \ map some of the PCI bus's memory
  >r 0 pk-cfg 82000010 or r> " map-in" pk-bus $call-method ;
: pk-here? ( -- f )                    \ that very bridge?  (only looks)
  pk-cfg config-l@ 8036104c = ;
: pk-map ( -- f )                      \ its registers, where we can reach
  pk-regs if true exit then
  pk-here? 0= if false exit then
  " /pci" open-dev dup to pk-bus 0= if false exit then
  pk-page pk-cfg 10 + config-l!        \ the BIOS gives it no address
  pk-cfg 4 + config-w@ 7 or pk-cfg 4 + config-w!
  pk-page 1000 pk-in to pk-regs
  pk-view 1000 pk-in to pk-attr  true ;

\ What is in it.  Bits 1 and 2 are low when a card is all the way in; 4
\ is a 16-bit card; and the card itself says what it runs on.
: pk-card? ( -- f ) 8 pk@ dup 6 and 0= swap 10 and 0<> and ;
: pk-volts ( -- n )                   \ as the power register wants it; or 0
  8 pk@ dup 800 and if drop 30 exit then  400 and if 20 else 0 then ;

: pk-off ( -- )
  pk-regs 0= if exit then
  0 6 px!  0 3 px!  0 2 px!  0 10 pk! ;
: pk-on ( -- ok? )                     \ power, with the card held in reset
  pk-card? 0= if false exit then  pk-volts 0= if false exit then
  0 6 px!  0 1e px!  0 16 px!  0 3 px!
  pk-volts 10 pk!  d# 300 ms
  8 pk@ 208 and 8 <> if pk-off false exit then   \ good, and not refused
  2 px@ 18 and 80 or 2 px!  d# 20 ms   \ join it to the slot
  40 3 px!  d# 1000 0 do              \ out of reset; ready?
    1 px@ 20 and if unloop true exit then  1 ms loop
  pk-off false ;

\ The card's own description is in its attribute memory, one byte in every
\ two: a chain of (kind, length, bytes), ended by ff.
200 constant /pk-cis   create pk-cis /pk-cis allot
: pk-look ( -- )                       \ window 0, onto attribute memory
  0 6 px!  pk-view d# 24 rshift 40 px!
  pk-view d# 12 rshift fff and dup 10 pxw!  c000 or 12 pxw!
  pk-view d# 12 rshift negate 3fff and 4000 or 14 pxw!
  1 6 px!
  /pk-cis 0 do pk-attr i 2* + rb@ pk-cis i + c! loop ;
: pk-tuple ( kind -- addr len | 0 0 )  \ the first of its kind
  pk-cis begin
    dup pk-cis - /pk-cis 2 - u< if dup c@ ff <> else false then while
    2dup c@ = if nip dup 2 + swap 1+ c@ exit then
    dup c@ 0= if 1+ else dup 1+ c@ + 2 + then
  repeat 2drop 0 0 ;
: .pk ( -- )                           \ who made it, and what it is
  15 pk-tuple 2 /string bounds ?do
    i c@ dup 0= if drop bl then dup 20 7f within if emit else drop then
  loop ;

\ Switched on: the option's number, with 40 for interrupts by level, is
\ written where the card says its option register is.
: pk-opt ( -- offset )                 \ low byte first, in the kind 1a
  1a pk-tuple drop dup 2 + c@  swap 3 + c@ 8 lshift + ;
: pk-use ( n -- )                      \ option n, and window onto its ports
  60 3 px!  d# 10 ms  40 or pk-attr pk-opt + rb!  d# 50 ms
  pk-io 8 pxw!  pk-io 3f + a pxw!  1 7 px!  41 6 px! ;

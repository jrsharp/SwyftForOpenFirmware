\ Swyft for Open Firmware
\ OpenBIOS has no network drivers, so for testing net.fth under qemu
\ this drives qemu's NE2000 card (-device ne2k_pci), a byte at a time
\ through its data port.  The card's receive ring is pages 46 to 7f of
\ its memory, and a frame to send is put at page 40.
hex
0 value nb                             \ where the card's registers are
: nr@ ( reg -- b ) nb + c@ ;
: nr! ( b reg -- ) nb + c! ;
: ne-dma ( addr len cmd -- )
  >r  dup 0a nr!  8 rshift 0b nr!  dup 8 nr!  8 rshift 9 nr!  r> 0 nr! ;
: ne-get ( dst addr len -- )
  tuck 0a ne-dma  0 ?do 10 nr@ over i + c! loop drop ;
: ne-put ( src len -- )
  4000 over 12 ne-dma  0 ?do dup i + c@ 10 nr! loop drop ;
create ne-hd 0c allot
: ne-find ( -- ok? )
  " /pci@f2000000/NE2000@f" find-package 0= if false exit then
  " assigned-addresses" rot get-package-property if false exit then
  drop 8 + l@ f2000000 + to nb  true ;
: ne-open ( -- ok? )
  ne-find 0= if false exit then
  1f nr@ 1f nr!  21 0 nr!  48 0e nr!  0 0a nr!  0 0b nr!
  4 0c nr!  2 0d nr!  46 1 nr!  80 2 nr!  46 3 nr!  40 4 nr!
  0ff 7 nr!  0 0f nr!
  ne-hd 0 0c ne-get  6 0 do ne-hd i 2* + c@ my-mac i + c! loop
  61 0 nr!  6 0 do my-mac i + c@ i 1+ nr! loop
  8 0 do 0ff i 8 + nr! loop  47 7 nr!
  22 0 nr!  0 0d nr!  true ;
: ne-out ( addr len -- )
  tuck ne-put  40 4 nr!  dup 5 nr!  8 rshift 6 nr!  26 0 nr! ;
: ne-in ( addr len -- n )
  62 0 nr!  7 nr@  22 0 nr!            ( addr len current )
  3 nr@ 1+ dup 80 = if drop 46 then    ( addr len current page )
  tuck = if 2drop drop 0 exit then
  >r  ne-hd r@ 8 lshift 4 ne-get
  ne-hd 2+ c@ ne-hd 3 + c@ 8 lshift or 4 - min
  tuck r> 8 lshift 4 + swap ne-get
  ne-hd 1+ c@ 1- dup 46 < if drop 7f then 3 nr! ;
' ne-open to wire-open   ' ne-in to frame-in   ' ne-out to frame-out

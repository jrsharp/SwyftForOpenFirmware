\ Swyft for Open Firmware
\ Apple firmware: the Ethernet card under the phone's line.  The
\ firmware's own TCP can only be called, never call (its telnet console
\ waits on port 23), so the network stack loaded by net.fth is used, and
\ all it needs here is the card: the  enet  device opened with no
\ arguments reads and writes whole Ethernet frames.  A frame to be sent
\ has to lie in memory the device itself gave out (its dma-alloc): the
\ card is handed the address, and from any other memory nothing is sent.
hex
0 value wire-ih   0 value wire-buf   800 constant /wire-buf
: wire-prop ( addr len -- addr len false | true )
  wire-ih ihandle>phandle get-package-property ;
: apple-wire ( -- ok? )
  wire-ih if true exit then
  " enet" ['] open-dev catch if 2drop false exit then
  dup to wire-ih 0= if false exit then
  " local-mac-address" wire-prop if
    " mac-address" wire-prop if false exit then then
  drop my-mac 6 move
  /wire-buf " dma-alloc" wire-ih $call-method to wire-buf  true ;
: apple-in ( addr len -- n ) " read" wire-ih $call-method ;
: apple-out ( addr len -- )
  /wire-buf min  tuck wire-buf swap move
  wire-buf swap " write" wire-ih $call-method drop ;
' apple-wire to wire-open   ' apple-in to frame-in   ' apple-out to frame-out

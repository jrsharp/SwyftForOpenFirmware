\ Swyft for Open Firmware
\ Apple firmware: a USB floppy drive as the Cat's disk.
\
\ Apple's firmware finds a USB floppy drive (a "storage" node) but has
\ no driver for it: such drives speak UFI, twelve-byte commands sent as
\ a control request, data on two bulk endpoints, and two bytes of status
\ on an interrupt endpoint after every command.  This is that driver,
\ on the transfer words of the firmware's USB controller node:
\   do-setup ( dev packet data len -- )   a control request
\   alloc-ed ( -- ed )  enq-bulk-ed ( ed -- )   an endpoint to talk to
\   do-bulk ( data len ed -- )            a transfer on it
\ It gives port.fth what it asks of a sector device: blk-ready blk-read
\ blk-write .  Written for a TEAC FD-05PU on a PowerBook G4 12"; the
\ drive must be plugged into the Mac itself, not into a hub.
\
\ do-bulk never gives up, so a command is only sent when the drive has
\ just said that it is ready: with no disk in it nothing is waited for.
hex
0 value ufi-ih                         \ the controller the drive is on
0 value ufi-dev                        \ the drive's USB address
0 value ed-in   0 value ed-out   0 value ed-st
0 value ufi-buf                        \ a track, and the status after it
create adsc 21 c, 0 c, 0 c, 0 c, 0 c, 0 c, 0c c, 0 c,
create cdb 0c allot
: usb ( ... name len -- ... ) ufi-ih $call-method ;
: cdb0 ( op -- ) cdb 0c erase  cdb c! ;
: send ( -- ) ufi-dev adsc cdb 0c " do-setup" usb ;
: status ( -- n )                      \ 0, or what was wrong
  \ ( filled first, so that a drive that does not answer is not "ready" )
  ufi-buf 1400 + dup 2 ff fill  2 ed-st " do-bulk" usb  ufi-buf 1400 + w@ ;
: sense ( -- )                         \ the drive forgets what was wrong
  3 cdb0  12 cdb 4 + c!  send  ufi-buf 12 ed-in " do-bulk" usb  status drop ;
\ A drive just switched on, or given another disk, says so once or
\ twice before it says it is ready; 3A is "no disk".
: ufi-ready? ( -- f )
  ufi-ih 0= if false exit then
  6 0 do
    0 cdb0 send status
    dup 0= if drop true unloop exit then
    sense  8 rshift 3a = if false unloop exit then
    d# 200 ms
  loop false ;
: rw ( lba n op -- ) cdb0  cdb 8 + c!  cdb 2 + l!  send ;
: ufi-read ( addr lba n -- ok? )
  ufi-ready? 0= if 3drop false exit then
  dup >r 28 rw
  ufi-buf r@ 200 * ed-in " do-bulk" usb
  status if r> 2drop false exit then
  ufi-buf swap r> 200 * move  true ;
: ufi-write ( addr lba n -- ok? )
  ufi-ready? 0= if 3drop false exit then
  rot over 200 * ufi-buf swap move
  dup >r 2a rw
  ufi-buf r> 200 * ed-out " do-bulk" usb
  status 0= ;

\ ---------------------------------------------------- finding the drive
\ The drive's configuration descriptor says whether it is a UFI drive
\ and which endpoints it has.  An endpoint is described to the
\ controller by one word: address, endpoint number, direction, size.
variable is-ufi   variable e-in   variable e-out   variable e-st
variable cfg#
: ep ( desc -- )
  >r  r@ 2 + c@
  dup 0f and 7 lshift  over 80 and if 1000 else 800 then or
  r@ 4 + c@ 10 lshift or  ufi-dev or
  r> 3 + c@ 3 and 3 = if nip e-st ! exit then
  swap 80 and if e-in ! else e-out ! then ;
: descr ( buf len -- )                 \ not  parse , which the firmware has
  over 5 + c@ cfg# !
  bounds begin 2dup u> while
    dup 1+ c@ 4 = if dup 5 + c@ 8 =  over 6 + c@ 4 =  and is-ufi ! then
    dup 1+ c@ 5 = if dup ep then
    dup c@ ?dup 0= if 2drop exit then +
  repeat 2drop ;
: new-ed ( word -- ed ) " alloc-ed" usb  tuck l!le  dup " enq-bulk-ed" usb ;
: try-drive ( bus len dev -- found? )
  to ufi-dev  open-dev dup to ufi-ih 0= if false exit then
  0 is-ufi !  0 e-in !  0 e-out !  0 e-st !
  ufi-dev 0 " get-config-descr" usb  dup if descr else 2drop then
  is-ufi @ 0<>  e-in @ 0<> and  e-out @ 0<> and  e-st @ 0<> and
  0= if ufi-ih close-dev  0 to ufi-ih  false exit then
  ufi-dev cfg# @ " set-configuration" usb
  e-in @ new-ed to ed-in  e-out @ new-ed to ed-out  e-st @ new-ed to ed-st
  true ;
create upath 10 allot
: upath$ ( bus# unit# -- addr len )
  " usb0/storage@1" upath swap move
  ascii 0 + upath 0d + c!  ascii 0 + upath 3 + c!  upath 0e ;
: node? ( path len -- f )
  ['] find-device catch if 2drop false else device-end true then ;
: ufi-probe ( -- found? )
  3 0 do 5 1 do
    j i upath$ node? if
      upath 4 i try-drive if true unloop unloop exit then
    then
  loop loop false ;
: ufi-start ( -- )
  ufi-probe 0= if exit then
  1410 alloc-mem to ufi-buf
  ['] ufi-ready? to blk-ready  ['] ufi-read to blk-read
  ['] ufi-write to blk-write  blk-dev? on
  cr ." swyft: the disk is the USB floppy drive" ;

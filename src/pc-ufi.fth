\ Swyft for Open Firmware
\ A PC's USB floppy drive as the Cat's disk: a laptop's floppy module, in
\ its bay or on its cable, is often one (the Dell Latitude D610's is).
\
\ FirmWorks' firmware finds such a drive and has no driver for it: these
\ drives speak UFI, twelve-byte commands sent as a control request, data
\ on two bulk endpoints, and two bytes of status on an interrupt endpoint
\ after every command.  This is apple-ufi.fth again, on the words of this
\ firmware's USB controllers, which do give up waiting in the end.
\
\ First the BIOS has to let go.  Until it is told to, it serves the USB
\ controllers itself (so that a USB keyboard or floppy works in DOS), by
\ interrupts that stop the whole machine unseen; two masters of one
\ controller do not work.  The firmware's own driver tells it on one Intel
\ chip only.  Here every controller is taken, before anything looks at it.
\ The price is that a USB keyboard stops working, as only the BIOS passed
\ it off as an ordinary one: with shift held as GRUB starts ( "usbbios" )
\ all of this is left out.
\ Needs: plat-pc.fth, port.fth, pc-fdc.fth ( fdc-arm ).
hex
\ ------------------------------------------------- taking the controllers
: usb-class ( cfg -- n )               \ 0 UHCI, 10 OHCI, 20 EHCI, or -1
  8 + config-l@ 8 rshift dup 8 rshift 0c03 = if 0ff and else drop -1 then ;
: each-usb ( xt -- )                   \ xt ( cfg class -- ), on every bus
  80000 0 do                           \ 8 buses, 20 devices, 8 functions
    i config-l@ -1 <> if
      i usb-class dup -1 = if drop else  over i -rot execute then then
  100 +loop drop ;
: uhci-take ( cfg -- )
  dup 8f00 swap 0c0 + config-w!        \ no more interrupts for the BIOS
  20 + config-l@ 0ffe0 and dup if      \ stop it, and its own interrupts
    0 over pw!  0 over 4 + pw!  2 ms  2 over pw!  2 ms then drop ;
0 value eh
: eh@ ( offset -- n ) eh + rl@ ;   : eh! ( n offset -- ) eh + rl! ;
: ehci-let-go ( cfg -- )               \ ask the BIOS, a second at most
  8 eh@ 8 rshift 0ff and dup 40 < if 2drop exit then  +     ( cap )
  dup config-l@ 0ff and 1 <> if drop exit then
  dup config-l@ 1000000 or over config-l!
  64 0 do dup config-l@ 10000 and 0= if leave then  0a ms loop
  dup config-l@ 10000 invert and over config-l!     \ asked long enough
  0e0000000 swap 4 + config-l! ;
: ehci-take ( cfg -- )
  dup 4 + config-w@ 2 or over 4 + config-w!
  dup 10 + config-l@ -10 and ?dup 0= if drop exit then
  to eh                                \ (memory is mapped where it is)
  dup ehci-let-go
  dup config-l@ dup 265c8086 = swap 27cc8086 = or
    if 0ffff0000 over 70 + config-l! then           \ (Intel has more)
  drop
  0 eh@ 0ff and                        ( its registers' offset )
  dup eh@ 1 invert and over eh!  3 ms  \ stop
  dup eh@ 2 or over eh!  0a ms         \ reset
  0 over 8 + eh!
  0 swap 40 + eh!  0a ms ;             \ all ports to the USB 1 controllers
: usb-take1 ( cfg class -- )
  dup 0= if drop uhci-take exit then
  20 = if ehci-take else drop then ;
: usb-take ( -- ) ['] usb-take1 each-usb ;

\ ------------------------------------------------------------- the drive
0 value ufi-ih                         \ what the drive is plugged into
0 value ufi-dev                        \ its USB address
0 value p-in   0 value p-out   0 value p-st   0 value p-cfg
0 value ufi-buf                        \ a track, and the small things after it
create cdb 0c allot
: usb ( ... name len -- ... ) ufi-ih $call-method ;
: aim ( -- ) ufi-dev " set-target" usb ;
: cdb0 ( op -- ) cdb 0c erase  cdb c! ;
variable cfg-err   variable send-err   \ the firmware's word for what failed
: send ( -- ok? )
  aim  cdb ufi-buf 1400 + 0c move
  ufi-buf 1400 + 0c 0 0 21 0 " control-set" usb dup send-err ! 0= ;
: data-to ( addr len -- ok? )
  aim  d# 10000 " set-bulk-in-timeout" usb
  dup >r p-in " bulk-in" usb 0= swap r> = and ;
: data-in ( len -- ok? ) ufi-buf swap data-to ;
\ How a command went: 0, or what was wrong (its high byte says), or -1
\ for no answer.  Most drives say so on the interrupt endpoint.  Some have
\ no such thing, or it is not heard from; they are asked, with a command
\ of its own ( ask? ), into a place of its own, since the buffer may hold
\ what was just read.
variable ask?   variable st-ms
: int-status ( -- n )
  aim  ufi-buf 1410 + 2 p-st 20 " begin-intr-in" usb
  0  get-msecs st-ms @ +               ( actual until )
  begin
    " intr-in?" usb drop dup if rot drop swap true else
      drop dup get-msecs - 0< then
  until drop
  " end-intr-in" usb
  2 = if ufi-buf 1410 + w@ else -1 then ;
: ask-status ( -- n )                  \ this also makes the drive forget it
  3 cdb0  12 cdb 4 + c!  send 0= if -1 exit then
  ufi-buf 1420 + 12 data-to if ufi-buf 142c + w@ else -1 then ;
: status ( -- n ) ask? @ if ask-status else int-status then ;
\ The same in words, for EXPLAIN.  (No disk in the drive is said by
\ port.fth, and is nothing to remark on when starting.)
create why-buf 40 allot
: why-code ( n -- )                    \ one there are no words for
  base @ >r hex  " The floppy drive reports error " why-buf swap move
  0 <# # # # # #> why-buf 1f + swap move  r> base !  why-buf 23 why! ;
: explain-ufi ( n -- )
  dup -1 = if drop " The floppy drive does not answer" why! exit then
  dup 8 rshift
  dup 3a = if 2drop exit then
  dup 27 = if 2drop
    " The disk is write-protected: slide the tab to cover its hole" why! exit then
  dup 30 = over 10 15 within or if 2drop
    " The disk is damaged there, or was never formatted" why! exit then
  drop why-code ;
: data-out ( len -- ok? ) aim ufi-buf swap p-out " bulk-out" usb 0= ;
: ufi-reset ( -- )                     \ after it has lost its way
  cdb 0c 0ff fill  1d cdb c!  4 cdb 1+ c!  send if status drop then
  aim  p-in 80 or 0 2 " clear-feature" usb drop
  p-out 0 2 " clear-feature" usb drop
  p-in p-out " reset-bulk-toggles" usb ;
: sense ( -- )                         \ the drive forgets what was wrong
  ask-status drop  ask? @ 0= if int-status drop then ;
\ A drive just switched on, or given another disk, says so once or twice
\ before it says it is ready; 3A is "no disk".  No answer: ask instead of
\ waiting to be told.  A drive just switched on may be too busy to say
\ anything for a while (a real NEC was), so it is asked for some seconds,
\ and reset only if plain asking has not helped, before giving up.
: ready1 ( -- n ) 0 cdb0  send if status else -1 then ;
variable silent                        \ how often it had to be asked again
: ask-on ( -- n )                      \ what it says when it says something
  ask? on  0 silent !
  ask-status
  begin dup -1 = silent @ 0c < and while
    drop  1 silent +!  d# 250 ms
    silent @ 3 and 0= if ufi-reset then  ready1
  repeat ;
: ufi-ready? ( -- f )
  ufi-ih 0= if false exit then
  d# 1500 st-ms !
  6 0 do
    ready1
    dup -1 = if drop
      ask? @ >r  ask-on
      dup -1 = if explain-ufi r> ask? ! false unloop exit then  r> drop
    then
    dup 0= if drop true unloop exit then
    ask? @ 0= if sense then
    8 rshift 3a = if false unloop exit then
    d# 200 ms
  loop false ;
: rw ( lba n op -- ok? ) cdb0  cdb 8 + c!  cdb 2 + l!  send ;
: rw-end ( ok? -- ok? )
  0= if ask-status ?dup if explain-ufi then
    ufi-reset false exit then
  d# 10000 st-ms !  status dup 0= if drop true exit then
  dup explain-ufi
  -1 = if ufi-reset else ask? @ 0= if sense then then  false ;
: ufi-rd ( addr lba n -- ok? )
  dup >r 28 rw if r@ 200 * data-in else false then
  rw-end if ufi-buf swap r> 200 * move true else r> 2drop false then ;
: ufi-wr ( addr lba n -- ok? )
  rot over 200 * ufi-buf swap move
  dup >r 2a rw if r@ 200 * data-out else false then r> drop  rw-end ;
\ a command that fails is tried once more; ten sectors at a time at most
: ufi-each ( addr lba n xt -- ok? )
  >r begin dup while                   ( addr lba n )
    3dup 0a min r@ execute 0= if
      3dup 0a min r@ execute 0= if r> 2drop 2drop false exit then then
    dup 0a min >r  r@ -  swap r@ + swap  rot r> 200 * + -rot
  repeat r> 2drop 2drop  no-why true ;
: ufi-read ( addr lba n -- ok? )
  ufi-ready? 0= if 3drop false exit then  ['] ufi-rd ufi-each ;
: ufi-write ( addr lba n -- ok? )
  ufi-ready? 0= if 3drop false exit then  ['] ufi-wr ufi-each ;

\ ---------------------------------------------------- finding the drive
: node-int ( phandle name len -- n )
  rot get-package-property if 0 else decode-int nip nip then ;
: ufi-node? ( phandle -- f )
  dup " class" node-int 8 =  over " subclass" node-int 4 = and
  over " intr-in-pipe" node-int 0<> and
  swap " assigned-address" node-int -1 <> and ;
0 value ufi-ph
0 value ufi-up                         \ and the node it is under
: hunt ( parent phandle -- )           \ a node, those after it, all below
  begin dup while
    dup ufi-node? if 2dup to ufi-ph to ufi-up then
    dup dup child recurse  peer
  repeat 2drop ;
: ufi-attach ( -- found? )
  0 to ufi-ph  0 0 peer hunt  ufi-ph 0= if false exit then
  \ opening a controller looks at its ports again, and may give what is
  \ on them new addresses; so that comes first, and the reading after it
  ufi-up phandle>devname open-dev dup to ufi-ih 0= if false exit then
  0 to ufi-ph  0 0 peer hunt  ufi-ph 0= if
    ufi-ih close-dev  0 to ufi-ih  false exit then
  ufi-ph " assigned-address" node-int to ufi-dev
  ufi-ph " bulk-in-pipe" node-int to p-in
  ufi-ph " bulk-out-pipe" node-int to p-out
  ufi-ph " intr-in-pipe" node-int to p-st
  ufi-ph " configuration#" node-int to p-cfg
  ufi-ph " protocol" node-int 1 = ask? !      \ it says it has no status
  ufi-buf 0= if 1440 " dma-alloc" usb to ufi-buf then
  aim  p-cfg " set-config" usb cfg-err !
  p-in p-out " reset-bulk-toggles" usb  true ;
: ufi-arm ( -- )
  ['] ufi-ready? to blk-ready  ['] ufi-read to blk-read
  ['] ufi-write to blk-write  blk-dev? on ;

\ ---------------------------------------------------- which floppy drive
: usb-bios? ( -- f )                   \ GRUB was told to leave USB alone
  " grub-said?" $find if " usbbios" rot execute else 2drop false then ;   \ (or is not there)
variable taken?
: usb-look ( -- )                      \ have the firmware look for devices
  taken? @ 0= if usb-take  taken? on then
  " /" ['] (probe-usb1) scan-subtree ;
: ufi-start ( -- found? )
  ufi-ih ?dup if close-dev  0 to ufi-ih then
  usb-bios? if false exit then
  ['] usb-look catch drop
  ['] ufi-attach catch if 0 to ufi-ih false then
  dup if ufi-arm then ;
\ At boot, before the editor reads its disk: find a drive, so that the
\ editor's own  load-disk  finds a floppy if one is in it, and otherwise
\ opens the start-up disk, as the Cat and the PowerBook do.
: floppy-start ( -- ) fdc-arm 0= if ufi-start drop then ;
\ After a drive has been plugged in, or a disk put in: look again.
: floppy ( -- )
  fdc-arm 0= if ufi-ready? 0= if ufi-start 0= if
    blk-dev? off  " There is no floppy drive here" cat error exit then then then
  no-why  blk-ready 0= if " There is no disk in the drive" or-why cat error exit then
  " The floppy drive is the disk.  Press DISK ( L ) to read or save it." cat error ;
\ What is there, and what it says: for when it does not work.  Typed in the
\ text with ANSWER, what it prints goes into the text.
: .took ( ms -- ) get-msecs swap - ." (" (.d) type ."  ms) " ;
: .st ( -- ) get-msecs status . .took ;
: ufi? ( -- )
  base @ >r hex
  ufi-ih 0= if ." no USB floppy drive " usb-bios? if ." (left to the BIOS) " then
    r> base ! exit then
  ufi-up phandle>devname type
  ."  address " ufi-dev .  ." set up: error " cfg-err @ . cr
  ." id " ufi-ph " vendor-id" node-int .  ufi-ph " device-id" node-int .
  ." protocol " ufi-ph " protocol" node-int .
  ." pipes " p-in . p-out . p-st .
  ." sizes " ufi-ph " bulk-in-size" node-int . ufi-ph " bulk-out-size" node-int .
  ufi-ph " intr-in-size" node-int . cr
  ask? @ dup ." asking " . >r  ." asked again " silent @ .  d# 5000 st-ms !
  ask? off  0 cdb0  ." ready: send " get-msecs send drop ." error " send-err @ . .took ." told " .st cr
  ask? on   0 cdb0  ." ready: send " get-msecs send drop ." error " send-err @ . .took ." asked " .st cr
  12 cdb0  24 cdb 4 + c!  ." who: send " get-msecs send drop ." error " send-err @ . .took
  get-msecs 24 data-in . .took  ufi-buf 8 + 1c bounds do
    i c@ dup 20 7f within 0= if drop ascii . then emit loop  cr
  r> ask? !
  ask? @ 0= if int-status drop then  ." disk ready " get-msecs ufi-ready? . .took
  r> base ! ;
\ Linux must not find a controller still at work in memory it now owns
: usb-stop1 ( cfg class -- )
  if drop exit then
  20 + config-l@ 0ffe0 and ?dup if 0 over pw!  2 ms  2 swap pw! then ;
: usb-stop ( -- ) usb-bios? 0= if ['] usb-stop1 each-usb then ;
' usb-stop to linux-leave

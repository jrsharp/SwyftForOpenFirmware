\ Swyft for Open Firmware
\ Apple firmware: using less of the battery while nothing is typed.
\ The firmware does none of this itself.  A PowerBook G4 12" sitting in
\ the editor drew 17.4 W; resting the processor between ticks of the
\ clock brought that to 13.7 W, and the backlight is 3.8 W of it.
hex
: have ( addr len -- xt | 0 ) $find 0= if 2drop 0 then ;

\ Resting the processor: with NAP set in HID0, setting POW in the MSR
\ stops it until the next interrupt, and the firmware's clock interrupts
\ every millisecond.  Only on the processor this has been tried on (a
\ 7447A), and only while interrupts are on, or nothing would wake it.
\ To try another G4, stop the start-up with a key and type  nap? on .
" hid0@" have value x-hid0@   " hid0!" have value x-hid0!
" msr@" have value x-msr@     " msr!" have value x-msr!
: nap-chip? ( -- f )
  " pvr@" have ?dup if execute 10 rshift 8003 = else false then ;
variable nap?
x-hid0@ 0<> x-hid0! 0<> and  x-msr@ 0<> and  x-msr! 0<> and
nap-chip? and  nap? !
: apple-rest ( -- )
  nap? @ 0= if exit then
  x-msr@ execute  dup 8000 and 0= if drop exit then
  x-hid0@ execute  dup 400000 or x-hid0! execute   ( msr hid0 )
  over 40000 or x-msr! execute                     \ asleep until a tick
  swap x-msr! execute  x-hid0! execute ;
' apple-rest to idle-rest

\ The backlight: the display's own  set-contrast ( level -- )  sets it,
\ and  backlight-on  puts it back as the firmware had it.  On a 12" the
\ level the firmware starts with is about CC, taken here as full.  F1 and
\ F2, the keys marked for it, step it down and up; with no key for two
\ minutes it goes to half, and the next key brings it back.  A display
\ without those words is left alone.
variable bright                        \ 0: as the firmware left it
: disp-call ( ... addr len -- ... ) disp-ih $call-method ;
: level! ( n -- ) " set-contrast" ['] disp-call catch if 2drop drop then ;
: level ( -- n ) bright @ ?dup 0= if 0cc then ;
: apple-dim ( -- ) level 2/ level! ;
: apple-bright ( -- )
  bright @ ?dup if level! exit then
  " backlight-on" ['] disp-call catch if 2drop then ;
' apple-dim to screen-dim   ' apple-bright to screen-bright
: brighter ( n -- )                    \ n steps, of twelve from dark to full
  11 * level +  11 max 0cc min  dup bright !  level! ;
: power-key ( usage -- taken? )        \ usage 3A is F1, 3B is F2
  dup 3a = if drop key-seen -1 brighter true exit then
  3b = if key-seen 1 brighter true else false then ;
' power-key to other-key
